import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/analysis_result.dart';
import '../../models/fight_analysis.dart';
import '../../providers/analysis_provider.dart';
import '../../providers/fight_provider.dart';
import '../../services/analysis_insights.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/charts.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/faceit_widgets.dart';
import '../../widgets/duel_card.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/offset_visualizer.dart';
import '../../widgets/section_card.dart';
import '../../widgets/state_views.dart';
import 'fight_analysis_screen.dart';

/// Demo/video analiz raporu: 4 madde (açıklama + metrik + görsel) ve
/// tespit edilen çatışmaların listesi.
class AnalysisResultScreen extends ConsumerWidget {
  const AnalysisResultScreen({super.key, required this.analysisId});
  final int analysisId;

  Future<void> _delete(BuildContext context, WidgetRef ref, AnalysisResult a) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Analizi sil',
      message: '"${a.fileName}" raporu ve tüm çatışmaları kalıcı olarak silinecek.',
      confirmLabel: 'Sil',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(analysesProvider.notifier);
    Navigator.of(context).pop();
    try {
      await notifier.deleteAnalysis(a.id!);
      showMessengerSnack(messenger, 'Analiz silindi');
    } catch (e) {
      showMessengerSnack(messenger, 'Silinemedi: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analysis = ref.watch(analysisByIdProvider(analysisId));
    final duelsAsync = ref.watch(fightsByAnalysisProvider(analysisId));

    return analysis.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorView(message: 'Rapor açılamadı', details: '$e')),
      data: (a) {
        if (a == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.search_off,
              title: 'Rapor bulunamadı',
              message: 'Bu analiz silinmiş olabilir.',
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('Analiz Raporu'),
            actions: [
              IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(context, ref, a),
              ),
            ],
          ),
          body: duelsAsync.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: 'Çatışmalar yüklenemedi',
              details: '$e',
              onRetry: () => ref.invalidate(fightsProvider),
            ),
            data: (duels) => _Report(analysis: a, duels: duels),
          ),
        );
      },
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.analysis, required this.duels});
  final AnalysisResult analysis;
  final List<FightAnalysis> duels;

  @override
  Widget build(BuildContext context) {
    final ins = AnalysisInsights(duels);
    final s = ins.stats;
    final best = duels.isEmpty ? 0.0 : duels.map((d) => d.offsetDistance).reduce((a, b) => a < b ? a : b);
    final fastest = duels.isEmpty ? 0 : duels.map((d) => d.timeToTargetMs).reduce((a, b) => a < b ? a : b);

    void openDuel(int? id) => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => FightAnalysisScreen(analysisId: analysis.id!, fightId: id),
        ));

    /// Her madde için "örnek an": o adımda en çok gelişim gerektiren,
    /// karesi olan çatışma.
    _Example? example(int stepIndex, double Function(FightAnalysis d) badness) {
      FightAnalysis? pick;
      for (final d in duels) {
        if (DuelStep.of(d)[stepIndex].image == null) continue;
        if (pick == null || badness(d) > badness(pick)) pick = d;
      }
      return pick == null ? null : _Example(pick, DuelStep.of(pick)[stepIndex]);
    }

    final hasFrames = duels.any((d) => DuelStep.of(d).any((s) => s.image != null));

    return LayoutBuilder(builder: (context, c) {
      // Geniş ekranlarda (web/tablet) içerik okunabilir genişlikte ortalanır.
      final side = c.maxWidth > 860 ? (c.maxWidth - 820) / 2 : 16.0;
      return ListView(
        padding: EdgeInsets.fromLTRB(side, 4, side, 32),
        children: [
          _Header(analysis: analysis, duelCount: duels.length),
          if (!hasFrames && duels.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NoFramesNote(source: analysis.source),
          ],
          const SizedBox(height: 16),
          _ReportStep(
            number: 1,
            title: 'Başlangıç Nişanı',
            icon: Icons.center_focus_weak,
            description: ins.preAim,
            metrics: [
              _M('Ort. sapma', '${s.avgOffset.round()} px', Rating.offset(s.avgOffset).color),
              _M('En iyi', '${best.round()} px', AppColors.win),
              _M('Çatışma', '${s.total}', null),
            ],
            visual: OffsetVisualizer(
              height: 220,
              points: [
                for (final d in duels) OffsetPoint(d.preAimOffsetX, d.preAimOffsetY, hit: d.isHit),
              ],
            ),
            visualCaption: 'Merkez = nişangah · nokta = hedefin konumu · yeşil isabet, kırmızı ıska',
            example: example(0, (d) => d.offsetDistance),
          ),
          _ReportStep(
            number: 2,
            title: 'Hedefe Giriş Süresi',
            icon: Icons.timer_outlined,
            description: ins.timing,
            metrics: [
              _M('Ortalama', '${s.avgTimeMs.round()} ms', Rating.timing(s.avgTimeMs).color),
              _M('En hızlı', '$fastest ms', AppColors.win),
              const _M('Hedef', '≤ 250 ms', null),
            ],
            visual: SizedBox(height: 170, child: TimeToTargetChart(fights: duels)),
            visualCaption: 'Raund bazında süre · kesikli çizgi = 250 ms',
            example: example(1, (d) => d.timeToTargetMs.toDouble()),
          ),
          _ReportStep(
            number: 3,
            title: 'Düzeltme',
            icon: Icons.tune,
            description: ins.correction,
            metrics: [
              _M(
                  'Ort. düzeltme',
                  '${s.avgCorrectionPx.round()} px',
                  s.avgCorrectionPx < 10
                      ? AppColors.win
                      : (s.avgCorrectionPx < 20 ? AppColors.warning : AppColors.loss)),
              _M('Temiz flick', '${s.cleanFlicks}/${s.total}', AppColors.win),
            ],
            visual: _CorrectionBars(duels: duels),
            visualCaption: 'Her çubuk bir çatışmadaki düzeltme miktarı',
            example: example(2, (d) => d.correctionPx),
          ),
          _ReportStep(
            number: 4,
            title: 'Atış Anı',
            icon: Icons.ads_click,
            description: ins.shot,
            metrics: [
              _M('İlk atış isabeti', Fmt.percent(s.hitRate, digits: 0),
                  s.hitRate >= 50 ? AppColors.win : AppColors.loss),
              _M('İsabet', '${s.hits}', AppColors.win),
              _M('Iska', '${s.total - s.hits}', AppColors.loss),
            ],
            visual: _ShotStrip(duels: duels),
            visualCaption: 'Raund sırasıyla ilk atış sonucu',
            example: example(3, (d) => d.isHit ? 0 : 1),
          ),
          const SizedBox(height: 4),
          SectionHeader(
            title: 'Çatışmalar (${duels.length})',
            actionLabel: 'Manuel ekle',
            onAction: () => openDuel(null),
          ),
          if (hasFrames)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Her çatışma videodan alınan 4 kareyle anlatılıyor. Kareye dokunarak büyütebilirsin.',
                style: AppText.caption,
              ),
            ),
          for (final d in duels)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: DuelCard(fight: d, onEdit: () => openDuel(d.id)),
            ),
        ],
      );
    });
  }
}

class _Example {
  const _Example(this.duel, this.step);
  final FightAnalysis duel;
  final DuelStep step;
}

/// Kare yoksa nedenini söyleyen bilgi kutusu.
class _NoFramesNote extends StatelessWidget {
  const _NoFramesNote({required this.source});
  final AnalysisSource source;

  @override
  Widget build(BuildContext context) {
    final text = source == AnalysisSource.demo
        ? 'Demo dosyasında görüntü yok. Çatışmaları gerçek karelerle görmek için maçın '
            'video kaydını (.mp4 / .webm / .mov) yükle.'
        : 'Bu videodan kare alınamadı; bu format desteklenmiyor olabilir. '
            '.mp4 (H.264) veya .webm ile tekrar dene.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.photo_library_outlined, size: 18, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.4))),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.analysis, required this.duelCount});
  final AnalysisResult analysis;
  final int duelCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ScoreRing.colorFor(analysis.overallScore).withValues(alpha: 0.12),
            AppColors.card,
          ],
        ),
      ),
      child: Row(
        children: [
          ScoreRing(score: analysis.overallScore, size: 92),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  analysis.fileName,
                  style: AppText.display(20),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${analysis.mapName} · ${analysis.source.label} · ${Fmt.fileSize(analysis.fileSizeBytes)}',
                  style: AppText.caption,
                ),
                Text('${Fmt.relative(analysis.createdAt)} · $duelCount çatışma', style: AppText.caption),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (analysis.simulated)
                      const MetricChip(
                          label: 'Simülasyon', icon: Icons.science_outlined, color: AppColors.warning)
                    else
                      const MetricChip(
                          label: 'Gerçek ölçüm', icon: Icons.verified_outlined, color: AppColors.win),
                    if (analysis.faceitMatchId != null)
                      const MetricChip(
                          label: 'FACEIT maçına bağlı', icon: Icons.link, color: AppColors.accent),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _M {
  const _M(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color? color;
}

/// Raporun tek maddesi: numara + başlık, açıklama, metrikler, görsel.
class _ReportStep extends StatelessWidget {
  const _ReportStep({
    required this.number,
    required this.title,
    required this.icon,
    required this.description,
    required this.metrics,
    required this.visual,
    required this.visualCaption,
    this.example,
  });

  /// Videodan bu maddeyi gösteren örnek an (kare + açıklama).
  final _Example? example;

  final int number;
  final String title;
  final IconData icon;
  final String description;
  final List<_M> metrics;
  final Widget visual;
  final String visualCaption;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(number.toString().padLeft(2, '0'), style: AppText.display(17)),
                ),
                const SizedBox(width: 12),
                Icon(icon, size: 18, color: AppColors.accent),
                const SizedBox(width: 6),
                Expanded(child: Text(title, style: AppText.display(20))),
              ],
            ),
            const SizedBox(height: 12),
            Text(description, style: const TextStyle(height: 1.45, fontSize: 13.5)),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < metrics.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.cardHigh,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(metrics[i].label,
                              style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              metrics[i].value,
                              style: AppText.display(20, color: metrics[i].color ?? AppColors.textPrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (example != null) ...[
              const SizedBox(height: 14),
              StepFrameRow(
                step: example!.step,
                label: 'Örnek an · ${example!.duel.title}'
                    '${example!.duel.videoTimeMs == null ? '' : ' · ▶ ${videoTime(example!.duel.videoTimeMs!)}'}',
                fullscreenTitle: '${example!.duel.title} · $title',
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  visual,
                  const SizedBox(height: 8),
                  Text(visualCaption, style: AppText.caption, textAlign: TextAlign.center),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Düzeltme miktarı çubukları (raund bazında).
class _CorrectionBars extends StatelessWidget {
  const _CorrectionBars({required this.duels});
  final List<FightAnalysis> duels;

  @override
  Widget build(BuildContext context) {
    if (duels.isEmpty) return const SizedBox(height: 40);
    final maxPx = duels.map((d) => d.correctionPx).fold<double>(30, (m, v) => v > m ? v : m);
    return Column(
      children: [
        for (final d in duels)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(width: 36, child: Text('R${d.round}', style: AppText.caption)),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, c) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 10,
                        width: (c.maxWidth * d.correctionPx / maxPx).clamp(4.0, c.maxWidth),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          color: d.correctionPx < 8
                              ? AppColors.win
                              : (d.correctionPx < 20 ? AppColors.warning : AppColors.loss),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text('${d.correctionPx.round()} px',
                      style: AppText.caption, textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Raund raund ilk atış sonucu.
class _ShotStrip extends StatelessWidget {
  const _ShotStrip({required this.duels});
  final List<FightAnalysis> duels;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (final d in duels)
          Container(
            width: 52,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: (d.isHit ? AppColors.win : AppColors.loss).withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: (d.isHit ? AppColors.win : AppColors.loss).withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                Icon(d.isHit ? Icons.check : Icons.close,
                    size: 18, color: d.isHit ? AppColors.win : AppColors.loss),
                const SizedBox(height: 2),
                Text('R${d.round}', style: AppText.caption),
              ],
            ),
          ),
      ],
    );
  }
}
