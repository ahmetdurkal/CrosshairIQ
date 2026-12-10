import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/analysis_result.dart';
import '../../models/stats.dart';
import '../../providers/analysis_provider.dart';
import '../../providers/fight_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/faceit_widgets.dart';
import '../../widgets/section_card.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/state_views.dart';
import 'analysis_result_screen.dart';
import 'upload_screen.dart';

/// "Aim Analizi" sekmesi: yüklenen demo/videoların raporları + genel özet.
class AnalysisHubScreen extends ConsumerWidget {
  const AnalysisHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analyses = ref.watch(analysesProvider);
    final fights = ref.watch(fightsProvider).valueOrNull ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Aim Analizi')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openUpload(context),
        icon: const Icon(Icons.upload_file),
        label: const Text('Demo Yükle'),
      ),
      body: analyses.when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorView(
          message: 'Analizler yüklenemedi',
          details: '$e',
          onRetry: () => ref.invalidate(analysesProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.gps_fixed,
              title: 'İlk analizini başlat',
              message: 'Bir .dem demo dosyası ya da oyun kaydı yükle. Çatışmaların '
                  'başlangıç nişanı, hedefe giriş, düzeltme ve atış anı olarak 4 adımda raporlanır.',
              actionLabel: 'Demo / Video Yükle',
              onAction: () => openUpload(context),
            );
          }
          final s = AimStats.from(fights);
          final counts = <int, int>{};
          for (final f in fights) {
            counts[f.analysisId] = (counts[f.analysisId] ?? 0) + 1;
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              StatGrid(children: [
                StatCard(
                  label: 'Toplam Çatışma',
                  value: '${s.total}',
                  icon: Icons.bolt,
                  caption: '${list.length} analizde',
                ),
                StatCard(
                  label: 'İlk Atış İsabeti',
                  value: Fmt.percent(s.hitRate, digits: 0),
                  icon: Icons.ads_click,
                  valueColor: s.hitRate >= 50 ? AppColors.win : AppColors.loss,
                  caption: '${s.hits} isabet · ${s.total - s.hits} ıska',
                ),
                StatCard(
                  label: 'Ort. Başlangıç Sapması',
                  value: '${s.avgOffset.round()} px',
                  icon: Icons.center_focus_weak,
                  valueColor: Rating.offset(s.avgOffset).color,
                  caption: Rating.offset(s.avgOffset).label,
                ),
                StatCard(
                  label: 'Ort. Hedefe Giriş',
                  value: '${s.avgTimeMs.round()} ms',
                  icon: Icons.timer_outlined,
                  valueColor: Rating.timing(s.avgTimeMs).color,
                  caption: Rating.timing(s.avgTimeMs).label,
                ),
              ]),
              const SizedBox(height: 8),
              const SectionHeader(title: 'Raporlar'),
              for (final a in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _AnalysisCard(
                    analysis: a,
                    duelCount: counts[a.id] ?? 0,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => AnalysisResultScreen(analysisId: a.id!),
                    )),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard({required this.analysis, required this.duelCount, required this.onTap});
  final AnalysisResult analysis;
  final int duelCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          ScoreRing(score: analysis.overallScore, size: 54, label: 'skor'),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      analysis.source == AnalysisSource.video
                          ? Icons.movie_outlined
                          : Icons.description_outlined,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        analysis.fileName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${analysis.mapName} · $duelCount çatışma · ${Fmt.relative(analysis.createdAt)}',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}
