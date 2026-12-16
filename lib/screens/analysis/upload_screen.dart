import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/analysis_result.dart';
import '../../models/faceit_match.dart';
import '../../providers/analysis_provider.dart';
import '../../providers/faceit_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../services/demo_analyzer.dart';
import '../../services/media/frame_session.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/section_card.dart';
import 'analysis_result_screen.dart';

/// Yükleme ekranını açar. [match] verilirse analiz o FACEIT maçına bağlanır.
Future<void> openUpload(BuildContext context, {FaceitMatch? match}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => UploadScreen(match: match)),
  );
}

/// Platformun dosya seçicisi (mobilde file_picker, web'de tarayıcı seçicisi).
/// Kullanıcı vazgeçerse null döner. Provider olarak tanımlandı ki testlerde
/// sahte bir seçiciyle değiştirilebilsin.
final filePickerProvider = Provider<Future<UploadedFile?> Function()>((ref) => pickMediaFile);

/// Demo (.dem) / video yükleme ve analiz akışı:
/// dosya seç -> (opsiyonel) maç bağla -> "Analiz ediliyor..." -> rapor.
class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key, this.match});
  final FaceitMatch? match;

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  UploadedFile? _file;
  late FaceitMatch? _match = widget.match;
  bool _picking = false;
  bool _analyzing = false;
  AnalysisProgress? _progress;
  String? _error;

  static final _supported = [...DemoAnalyzer.demoExtensions, ...DemoAnalyzer.videoExtensions];

  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await ref.read(filePickerProvider)();
      if (file == null) return; // Kullanıcı vazgeçti.
      if (DemoAnalyzer.sourceFor(file) == null) {
        setState(() => _error = 'Desteklenmeyen dosya türü (.${file.extension.isEmpty ? '?' : file.extension}). '
            'Desteklenenler: ${_supported.map((e) => '.$e').join(', ')}');
        return;
      }
      if (file.sizeBytes == 0) {
        setState(() => _error = 'Seçilen dosya boş görünüyor.');
        return;
      }
      setState(() => _file = file);
    } catch (e) {
      if (mounted) setState(() => _error = 'Dosya seçilemedi: $e');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickMatch() async {
    final matches = ref.read(faceitMatchesProvider).valueOrNull ?? const <FaceitMatch>[];
    if (matches.isEmpty) return;
    final selected = await showModalBottomSheet<FaceitMatch>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('Hangi maçın kaydı?', style: AppText.display(22)),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: matches.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) => MatchTile(
                  match: matches[i],
                  onTap: () => Navigator.pop(ctx, matches[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null) setState(() => _match = selected);
  }

  Future<void> _start() async {
    final file = _file;
    if (file == null) return;
    setState(() {
      _analyzing = true;
      _error = null;
      _progress = null;
    });
    final navigator = Navigator.of(context);
    try {
      final draft = await ref.read(demoAnalyzerProvider).analyze(
            file,
            mapHint: (_match == null || _match!.map == 'Bilinmiyor') ? null : _match!.map,
            faceitMatchId: _match?.matchId,
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          );
      final saved = await ref.read(analysesProvider.notifier).saveDraft(draft);
      if (!mounted) return;

      // Aim Analizi sekmesine geç ve raporu onun üstünde aç.
      ref.read(homeTabProvider.notifier).select(HomeTab.analysis);
      navigator.popUntil((r) => r.isFirst);
      navigator.push(MaterialPageRoute<void>(
        builder: (_) => AnalysisResultScreen(analysisId: saved.id!),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _error = 'Analiz başarısız: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Analiz sürerken geri tuşu devre dışı.
      canPop: !_analyzing,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Demo / Video Yükle'),
          automaticallyImplyLeading: !_analyzing,
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _analyzing ? _AnalyzingView(file: _file!, progress: _progress) : _buildForm(),
        ),
      ),
    );
  }

  Widget _buildForm() {
    final source = _file == null ? null : DemoAnalyzer.sourceFor(_file!);
    final hasMatches = (ref.watch(faceitMatchesProvider).valueOrNull ?? const []).isNotEmpty;

    return ListView(
      key: const ValueKey('form'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        // ---- Dosya alanı ----
        _DropZone(
          busy: _picking,
          file: _file,
          source: source,
          onTap: _picking ? null : _pick,
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _Banner(message: _error!, color: AppColors.loss, icon: Icons.error_outline),
        ],
        const SizedBox(height: 16),

        // ---- Maç bağlama (opsiyonel) ----
        SectionCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          onTap: hasMatches ? _pickMatch : null,
          child: Row(
            children: [
              const Icon(Icons.link, color: AppColors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('FACEIT maçına bağla', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      _match == null
                          ? (hasMatches ? 'Opsiyonel · harita bilgisi maçtan alınır' : 'Maç listesi yüklenmedi')
                          : '${_match!.map} · ${_match!.scoreText} · ${Fmt.date(_match!.date)}',
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
              if (_match != null)
                IconButton(
                  tooltip: 'Bağlantıyı kaldır',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => setState(() => _match = null),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.chevron_right, color: AppColors.textSecondary),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _Banner(
          icon: Icons.videocam_outlined,
          color: AppColors.accent,
          message: 'Video: gerçek analiz. Kendi atışların sesten, nişan hareketin görüntüden, '
              "kill'lerin kill feed'den ölçülür; her çatışma o anın kareleriyle anlatılır. "
              'Sesli, kendi bakış açından (POV) bir kayıt yükle. Uzaklıklar 1080p ekranda px.',
        ),
        const SizedBox(height: 10),
        const _Banner(
          icon: Icons.science_outlined,
          color: AppColors.warning,
          message: 'Demo (.dem) analizi şimdilik simülasyondur.',
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _file == null ? null : _start,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Analizi Başlat'),
        ),
      ],
    );
  }
}

class _DropZone extends StatelessWidget {
  const _DropZone({required this.busy, required this.file, required this.source, this.onTap});
  final bool busy;
  final UploadedFile? file;
  final AnalysisSource? source;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final selected = file != null;
    return Material(
      color: selected ? AppColors.accent.withValues(alpha: 0.08) : AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border,
          width: 1.5,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
          child: busy
              ? const SizedBox(
                  height: 110,
                  child: Center(child: CircularProgressIndicator(color: AppColors.accent)),
                )
              : Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        !selected
                            ? Icons.cloud_upload_outlined
                            : (source == AnalysisSource.video ? Icons.movie_outlined : Icons.description_outlined),
                        color: AppColors.accent,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      selected ? file!.name : 'Dosya seç',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.display(20),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      selected
                          ? '${source?.label ?? ''} · ${Fmt.fileSize(file!.sizeBytes)} · değiştirmek için dokun'
                          : '.dem demo dosyası veya .mp4 / .mov / .mkv / .webm video',
                      textAlign: TextAlign.center,
                      style: AppText.caption,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.color, required this.icon});
  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5, height: 1.4))),
        ],
      ),
    );
  }
}

/// "Analiz ediliyor..." görünümü: yüzde halkası + adım listesi.
class _AnalyzingView extends StatelessWidget {
  const _AnalyzingView({required this.file, required this.progress});
  final UploadedFile file;
  final AnalysisProgress? progress;

  @override
  Widget build(BuildContext context) {
    final source = DemoAnalyzer.sourceFor(file) ?? AnalysisSource.demo;
    final steps = DemoAnalyzer.stepsFor(source);
    final current = progress?.step ?? 0;
    final fraction = progress?.fraction ?? 0;

    return Center(
      key: const ValueKey('analyzing'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 132,
                height: 132,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: fraction),
                      duration: const Duration(milliseconds: 600),
                      builder: (_, v, __) => CircularProgressIndicator(
                        value: v == 0 ? null : v,
                        strokeWidth: 8,
                        color: AppColors.accent,
                        backgroundColor: AppColors.cardHigh,
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Center(
                      child: Text('${(fraction * 100).round()}%', style: AppText.display(30)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Analiz ediliyor...', style: AppText.display(26)),
              const SizedBox(height: 6),
              Text(
                file.name,
                style: AppText.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 24),
              SectionCard(
                child: Column(
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Padding(
                        padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: i < current
                                  ? const Icon(Icons.check_circle, color: AppColors.win, size: 22)
                                  : i == current
                                      ? const Padding(
                                          padding: EdgeInsets.all(3),
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2.2, color: AppColors.accent),
                                        )
                                      : const Icon(Icons.radio_button_unchecked,
                                          color: AppColors.border, size: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                // Aktif adımda alt ilerleme de yazılır, ör. "Kareler çıkarılıyor (12/32)".
                                i == current && progress != null ? progress!.label : steps[i],
                                style: TextStyle(
                                  color: i <= current ? AppColors.textPrimary : AppColors.textSecondary,
                                  fontWeight: i == current ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
