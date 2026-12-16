import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/fight_analysis.dart';
import '../../providers/fight_provider.dart';
import '../../providers/analysis_provider.dart';
import '../../services/image_storage.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/image_picker_slot.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/offset_visualizer.dart';
import '../../widgets/section_card.dart';
import '../../widgets/state_views.dart';

/// Detaylı aim analizi ekranı.
///
/// [fightId] null ise yeni analiz oluşturulur, değilse kayıtlı analiz
/// veritabanından yüklenip düzenlenir.
class FightAnalysisScreen extends ConsumerWidget {
  const FightAnalysisScreen({super.key, required this.analysisId, this.fightId});

  /// Çatışmanın ait olduğu demo/video analizi.
  final int analysisId;
  final int? fightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (fightId == null) return _FightEditor(analysisId: analysisId);

    final fightsAsync = ref.watch(fightsProvider);
    return fightsAsync.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          message: 'Analiz yüklenemedi',
          details: '$e',
          onRetry: () => ref.invalidate(fightsProvider),
        ),
      ),
      data: (fights) {
        final fight = fights.where((f) => f.id == fightId).firstOrNull;
        if (fight == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.search_off,
              title: 'Analiz bulunamadı',
              message: 'Bu analiz silinmiş olabilir.',
            ),
          );
        }
        return _FightEditor(analysisId: analysisId, initial: fight);
      },
    );
  }
}

/// Analizdeki görsel alanları.
enum _Slot { main, preAim, timing, correction, shot }

class _FightEditor extends ConsumerStatefulWidget {
  const _FightEditor({required this.analysisId, this.initial});

  final int analysisId;
  final FightAnalysis? initial;

  @override
  ConsumerState<_FightEditor> createState() => _FightEditorState();
}

class _FightEditorState extends ConsumerState<_FightEditor> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _round;
  late final TextEditingController _description;
  late final TextEditingController _preAimNote;
  late final TextEditingController _offsetX;
  late final TextEditingController _offsetY;
  late final TextEditingController _timingNote;
  late final TextEditingController _timeMs;
  late final TextEditingController _correctionNote;
  late final TextEditingController _correctionPx;
  late final TextEditingController _shotNote;

  final Map<_Slot, String?> _images = {};
  ShotResult? _shotResult;

  bool _saving = false;
  bool _dirty = false;
  bool _saved = false;

  /// Kayıtlı analizde zaten bulunan görseller (sadece kaydedilince silinir).
  final Set<String> _originalImages = {};

  /// Bu ekranda yeni eklenen görseller (kaydedilmeden çıkılırsa silinir).
  final Set<String> _sessionImages = {};

  bool get _isEdit => widget.initial != null;

  List<TextEditingController> get _controllers => [
        _round,
        _description,
        _preAimNote,
        _offsetX,
        _offsetY,
        _timingNote,
        _timeMs,
        _correctionNote,
        _correctionPx,
        _shotNote,
      ];

  @override
  void initState() {
    super.initState();
    final f = widget.initial;

    // Yeni analizde raund numarasını bu maçtaki son raund + 1 olarak öner.
    var suggestedRound = '';
    if (f == null) {
      final existing = ref.read(fightsByAnalysisProvider(widget.analysisId)).valueOrNull;
      if (existing != null && existing.isNotEmpty) {
        suggestedRound = '${existing.last.round + 1}';
      }
    }

    String fmtNum(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

    _round = TextEditingController(text: f?.round.toString() ?? suggestedRound);
    _description = TextEditingController(text: f?.description ?? '');
    _preAimNote = TextEditingController(text: f?.preAimNote ?? '');
    _offsetX = TextEditingController(text: f == null ? '' : fmtNum(f.preAimOffsetX));
    _offsetY = TextEditingController(text: f == null ? '' : fmtNum(f.preAimOffsetY));
    _timingNote = TextEditingController(text: f?.timingNote ?? '');
    _timeMs = TextEditingController(text: f?.timeToTargetMs.toString() ?? '');
    _correctionNote = TextEditingController(text: f?.correctionNote ?? '');
    _correctionPx = TextEditingController(text: f == null ? '0' : fmtNum(f.correctionPx));
    _shotNote = TextEditingController(text: f?.shotNote ?? '');

    _images
      ..[_Slot.main] = f?.mainImage
      ..[_Slot.preAim] = f?.preAimImage
      ..[_Slot.timing] = f?.timingImage
      ..[_Slot.correction] = f?.correctionImage
      ..[_Slot.shot] = f?.shotImage;
    _originalImages.addAll(f?.allImages ?? const []);
    _shotResult = f?.shotResult;

    for (final c in _controllers) {
      c.addListener(_markDirty);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    // Kaydedilmeden çıkıldıysa bu oturumda eklenen görselleri temizle.
    if (!_saved) ImageStorage.deleteAll(_sessionImages);
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  /// Görsel alanını günceller. Bu oturumda eklenmiş bir görsel değiştirilir
  /// ya da kaldırılırsa dosyası hemen silinir; kayıtlı (eski) görseller ise
  /// kullanıcı "Kaydet"e basana kadar korunur.
  void _setImage(_Slot slot, String? name) {
    final old = _images[slot];
    if (old != null && old != name && _sessionImages.remove(old)) {
      ImageStorage.delete(old);
    }
    if (name != null) _sessionImages.add(name);
    setState(() {
      _images[slot] = name;
      _dirty = true;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      showSnack(context, 'Lütfen işaretli alanları kontrol edin', isError: true);
      return;
    }

    final now = DateTime.now();
    final fight = FightAnalysis(
      id: widget.initial?.id,
      analysisId: widget.analysisId,
      round: int.parse(_round.text.trim()),
      description: _description.text.trim(),
      mainImage: _images[_Slot.main],
      preAimNote: _preAimNote.text.trim(),
      preAimOffsetX: Validators.parseDouble(_offsetX.text)!,
      preAimOffsetY: Validators.parseDouble(_offsetY.text)!,
      preAimImage: _images[_Slot.preAim],
      timingNote: _timingNote.text.trim(),
      timeToTargetMs: int.parse(_timeMs.text.trim()),
      timingImage: _images[_Slot.timing],
      correctionNote: _correctionNote.text.trim(),
      correctionPx: Validators.parseDouble(_correctionPx.text)!,
      correctionImage: _images[_Slot.correction],
      shotNote: _shotNote.text.trim(),
      shotResult: _shotResult!,
      shotImage: _images[_Slot.shot],
      createdAt: widget.initial?.createdAt ?? now,
      updatedAt: now,
    );

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(fightsProvider.notifier).saveFight(fight);

      // Artık kullanılmayan eski görselleri diskten sil.
      final used = fight.allImages.toSet();
      await ImageStorage.deleteAll(_originalImages.where((i) => !used.contains(i)));

      _saved = true;
      navigator.pop();
      showMessengerSnack(messenger, _isEdit ? 'Çatışma güncellendi' : 'Çatışma eklendi');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessengerSnack(messenger, 'Kaydedilemedi: $e', isError: true);
    }
  }

  Future<void> _delete() async {
    final fight = widget.initial;
    if (fight == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Çatışmayı sil',
      message: 'Raund ${fight.round} çatışması ve görselleri kalıcı olarak silinecek.',
      confirmLabel: 'Sil',
      destructive: true,
    );
    if (!ok || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(fightsProvider.notifier);
    Navigator.of(context).pop();
    try {
      await notifier.deleteFight(fight);
      showMessengerSnack(messenger, 'Çatışma silindi');
    } catch (e) {
      showMessengerSnack(messenger, 'Silinemedi: $e', isError: true);
    }
  }

  /// Kaydedilmemiş değişiklik varken geri tuşuna basılırsa onay iste.
  Future<void> _confirmLeave() async {
    final leave = await showConfirmDialog(
      context,
      title: 'Kaydedilmemiş değişiklikler',
      message: 'Kaydetmeden çıkarsan bu analizdeki değişiklikler kaybolacak.',
      confirmLabel: 'Çık',
      destructive: true,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final analysis = ref.watch(analysisByIdProvider(widget.analysisId)).valueOrNull;
    final signedNumber = [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*[.,]?\d*'))];

    return PopScope(
      canPop: !_dirty || _saved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEdit ? 'Çatışma Detayı' : 'Manuel Çatışma'),
          actions: [
            if (_isEdit)
              IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: _saving ? null : _delete,
              ),
            IconButton(
              tooltip: 'Kaydet',
              icon: const Icon(Icons.check),
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (analysis != null) ...[
                Row(
                  children: [
                    MapBadge(map: analysis.mapName, size: 32, width: 52),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${analysis.mapName} · ${analysis.fileName} · ${Fmt.date(analysis.createdAt)}',
                        style: AppText.caption,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // ---- Büyük görsel alanı ----
              ImagePickerSlot(
                imageName: _images[_Slot.main],
                onChanged: (n) => _setImage(_Slot.main, n),
                height: 220,
                label: 'Çatışma görseli ekle',
              ),
              const SizedBox(height: 12),

              // ---- Genel bilgiler ----
              SectionCard(
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 96,
                          child: TextFormField(
                            controller: _round,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: const InputDecoration(labelText: 'Raund'),
                            validator: (v) =>
                                Validators.intInRange(v, min: 1, max: 60, field: 'Raund'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _description,
                            maxLines: 2,
                            minLines: 1,
                            decoration: const InputDecoration(
                              labelText: 'Durum',
                              hintText: 'ör. A uzun, AWP ile kafa kafaya',
                            ),
                            validator: (v) =>
                                Validators.textLength(v, field: 'Durum', min: 3, max: 200),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ---- 1. Başlangıç Nişanı ----
              _StepCard(
                number: 1,
                title: 'Başlangıç Nişanı',
                subtitle: 'Düşman göründüğü anda nişangah hedeften ne kadar uzaktaydı?',
                icon: Icons.center_focus_weak,
                children: [
                  _noteField(_preAimNote, 'ör. Nişan göğüs hizasındaydı, köşeye çok yakın tutuyordum'),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _offsetX,
                          keyboardType: const TextInputType.numberWithOptions(
                            signed: true,
                            decimal: true,
                          ),
                          inputFormatters: signedNumber,
                          decoration: const InputDecoration(
                            labelText: 'Yatay',
                            suffixText: 'px',
                            helperText: '+ sağ / − sol',
                          ),
                          validator: (v) => Validators.doubleInRange(
                            v,
                            min: -2000,
                            max: 2000,
                            field: 'Yatay',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _offsetY,
                          keyboardType: const TextInputType.numberWithOptions(
                            signed: true,
                            decimal: true,
                          ),
                          inputFormatters: signedNumber,
                          decoration: const InputDecoration(
                            labelText: 'Dikey',
                            suffixText: 'px',
                            helperText: '+ yukarı / − aşağı',
                          ),
                          validator: (v) => Validators.doubleInRange(
                            v,
                            min: -2000,
                            max: 2000,
                            field: 'Dikey',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Değerler yazıldıkça canlı güncellenen sapma görseli.
                  ListenableBuilder(
                    listenable: Listenable.merge([_offsetX, _offsetY]),
                    builder: (context, _) {
                      final x = Validators.parseDouble(_offsetX.text) ?? 0;
                      final y = Validators.parseDouble(_offsetY.text) ?? 0;
                      final point = OffsetPoint(x, y);
                      final dist = math.sqrt(x * x + y * y);
                      final rating = Rating.offset(dist);
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            OffsetVisualizer(points: [point], height: 170, showGuideLine: true),
                            const SizedBox(height: 8),
                            _RatingRow(
                              label: 'Toplam sapma: ${dist.toStringAsFixed(0)} px',
                              rating: rating,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ImagePickerSlot(
                    imageName: _images[_Slot.preAim],
                    onChanged: (n) => _setImage(_Slot.preAim, n),
                    label: 'Başlangıç nişanı görseli',
                  ),
                ],
              ),

              // ---- 2. Hedefe Giriş Süresi ----
              _StepCard(
                number: 2,
                title: 'Hedefe Giriş Süresi',
                subtitle: 'Düşmanı gördükten sonra nişangahın hedefe ulaşma süresi.',
                icon: Icons.timer_outlined,
                children: [
                  _noteField(_timingNote, 'ör. Tepki geç geldi, önce yanlış yöne baktım'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _timeMs,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Süre',
                      suffixText: 'ms',
                      prefixIcon: Icon(Icons.speed),
                      helperText: 'İyi: ≤250 ms · Orta: ≤400 ms',
                    ),
                    validator: (v) =>
                        Validators.intInRange(v, min: 0, max: 5000, field: 'Süre'),
                  ),
                  const SizedBox(height: 12),
                  ListenableBuilder(
                    listenable: _timeMs,
                    builder: (context, _) {
                      final ms = Validators.parseInt(_timeMs.text);
                      if (ms == null) return const SizedBox.shrink();
                      final rating = Rating.timing(ms);
                      return Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (ms / 600).clamp(0.0, 1.0),
                              minHeight: 8,
                              color: rating.color,
                              backgroundColor: AppColors.cardHigh,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _RatingRow(label: '$ms ms', rating: rating),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ImagePickerSlot(
                    imageName: _images[_Slot.timing],
                    onChanged: (n) => _setImage(_Slot.timing, n),
                    label: 'Hedefe giriş görseli',
                  ),
                ],
              ),

              // ---- 3. Düzeltme ----
              _StepCard(
                number: 3,
                title: 'Düzeltme',
                subtitle: 'Hedefe vardıktan sonra yaptığın mikro düzeltmeler.',
                icon: Icons.tune,
                children: [
                  _noteField(
                    _correctionNote,
                    'ör. Hedefi geçtim (overflick), sola geri çekmem gerekti',
                    maxLines: 4,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _correctionPx,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: const InputDecoration(
                      labelText: 'Düzeltme miktarı',
                      suffixText: 'px',
                      prefixIcon: Icon(Icons.straighten),
                      helperText: '8 px altı = temiz flick',
                    ),
                    validator: (v) =>
                        Validators.doubleInRange(v, min: 0, max: 2000, field: 'Düzeltme'),
                  ),
                  const SizedBox(height: 12),
                  ImagePickerSlot(
                    imageName: _images[_Slot.correction],
                    onChanged: (n) => _setImage(_Slot.correction, n),
                    label: 'Düzeltme görseli',
                  ),
                ],
              ),

              // ---- 4. Atış Anı ----
              _StepCard(
                number: 4,
                title: 'Atış Anı',
                subtitle: 'İlk mermiyi attığın an ve sonucu.',
                icon: Icons.ads_click,
                children: [
                  _noteField(_shotNote, 'ör. Hareket halindeyken attım, ilk mermi kafanın üstünden geçti'),
                  const SizedBox(height: 12),
                  FormField<ShotResult>(
                    validator: (_) => _shotResult == null ? 'Atış sonucunu seçin' : null,
                    builder: (field) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<ShotResult>(
                          emptySelectionAllowed: true,
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: ShotResult.hit,
                              label: Text('İsabet (Hit)'),
                              icon: Icon(Icons.check_circle_outline),
                            ),
                            ButtonSegment(
                              value: ShotResult.miss,
                              label: Text('Iska (Miss)'),
                              icon: Icon(Icons.cancel_outlined),
                            ),
                          ],
                          selected: {if (_shotResult != null) _shotResult!},
                          onSelectionChanged: (s) {
                            setState(() {
                              _shotResult = s.isEmpty ? null : s.first;
                              _dirty = true;
                            });
                            field.didChange(_shotResult);
                          },
                          style: ButtonStyle(
                            backgroundColor: WidgetStateProperty.resolveWith((states) {
                              if (!states.contains(WidgetState.selected)) return null;
                              return (_shotResult == ShotResult.hit
                                      ? AppColors.win
                                      : AppColors.loss)
                                  .withValues(alpha: 0.2);
                            }),
                          ),
                        ),
                        if (field.hasError)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 12),
                            child: Text(
                              field.errorText!,
                              style: const TextStyle(color: AppColors.loss, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ImagePickerSlot(
                    imageName: _images[_Slot.shot],
                    onChanged: (n) => _setImage(_Slot.shot, n),
                    label: 'Atış anı görseli',
                  ),
                ],
              ),

              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_isEdit ? 'Değişiklikleri Kaydet' : 'Çatışmayı Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _noteField(TextEditingController c, String hint, {int maxLines = 3}) {
    return TextFormField(
      controller: c,
      minLines: 2,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: 'Açıklama', hintText: hint, alignLabelWithHint: true),
      validator: (v) => Validators.textLength(v, field: 'Açıklama', max: 1000),
    );
  }
}

/// Numaralı analiz adımı kartı ("01  Başlangıç Nişanı").
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.children,
  });

  final int number;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    number.toString().padLeft(2, '0'),
                    style: AppText.display(20),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 18, color: AppColors.accent),
                          const SizedBox(width: 6),
                          Flexible(child: Text(title, style: AppText.display(20))),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: AppText.caption),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.label, required this.rating});
  final String label;
  final Rating rating;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        MetricChip(label: rating.label, color: rating.color),
      ],
    );
  }
}
