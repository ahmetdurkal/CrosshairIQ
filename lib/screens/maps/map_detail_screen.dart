import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/workshop_map.dart';
import '../../providers/map_provider.dart';
import '../../services/map_insights.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/faceit_widgets.dart';
import '../../widgets/map_performance_tile.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/section_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/state_views.dart';
import '../../widgets/workshop_map_tile.dart';
import '../analysis/analysis_result_screen.dart';
import '../analysis/upload_screen.dart';
import '../matches/match_detail_screen.dart';
import 'maps_screen.dart';

/// Tek haritanın ayrıntısı: istatistikler, tespitler, son form, aim
/// ölçümleri, çalışma önerisi ve o haritadaki maçlar.
class MapDetailScreen extends ConsumerWidget {
  const MapDetailScreen({super.key, required this.map});
  final String map;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(mapReportProvider);
    return Scaffold(
      appBar: AppBar(title: Text(map)),
      body: report.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: '$e'),
        data: (r) {
          final p = r.byName(map);
          if (p == null) {
            return const EmptyState(
              icon: Icons.map_outlined,
              title: 'Bu harita için veri yok',
              message: 'Bu haritada oynadıkça istatistiklerin burada görünür.',
            );
          }
          return _Body(perf: p, baselineHs: r.baselineHs);
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.perf, required this.baselineHs});
  final MapPerformance perf;
  final double? baselineHs;

  @override
  Widget build(BuildContext context) {
    final p = perf;
    final notes = MapInsights.notes(p, baselineHs: baselineHs);
    final diff = p.winRateDiff;
    final base = p.baselineWinRate;
    final source = p.lifetime != null ? 'Tüm zamanlar' : 'Son maçlar';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _Hero(perf: p),
        const SizedBox(height: 16),
        StatGrid(children: [
          StatCard(
            label: 'Maç',
            value: '${p.totalMatches}',
            icon: Icons.sports_esports,
            caption: p.lifetime != null
                ? 'Son listede ${p.recent.length}'
                : 'Son maç listesinden',
          ),
          StatCard(
            label: 'Kazanma Oranı',
            value: p.winRate == null ? '—' : Fmt.percent(p.winRate!, digits: 0),
            icon: Icons.emoji_events_outlined,
            valueColor: mapStrengthColor(p.strength),
            caption: (diff == null || base == null)
                ? source
                : 'Genel ${Fmt.percent(base, digits: 0)} · ${diff >= 0 ? '+' : '−'}${diff.abs().round()} puan',
          ),
          StatCard(
            label: 'K/D',
            value: p.kd == null ? '—' : Fmt.decimal(p.kd!),
            icon: Icons.track_changes,
            valueColor: p.kd == null
                ? null
                : (p.kd! >= 1 ? AppColors.win : AppColors.loss),
            caption: source,
          ),
          StatCard(
            label: 'HS%',
            value: p.hs == null ? '—' : Fmt.percent(p.hs!, digits: 0),
            icon: Icons.person_pin_circle_outlined,
            caption: baselineHs == null ? source : 'Genel ${Fmt.percent(baselineHs!, digits: 0)}',
          ),
        ]),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'Tespitler',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final n in notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6, right: 8),
                          child: Icon(Icons.circle, size: 6, color: AppColors.accent),
                        ),
                        Expanded(
                          child: Text(n, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (p.recentForm.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'Son Form',
            subtitle: 'Son ${p.recentForm.length} maç',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RecentForm(results: p.recentForm),
                const SizedBox(height: 10),
                Text(
                  [
                    if (p.recentWinRate != null)
                      '${Fmt.percent(p.recentWinRate!, digits: 0)} kazanma',
                    if (p.recentKd != null) 'K/D ${Fmt.decimal(p.recentKd!)}',
                    if (p.recentHs != null) 'HS ${Fmt.percent(p.recentHs!, digits: 0)}',
                  ].join('  ·  '),
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        _AimSection(perf: p),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Bu Haritaya Çalış',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.strength == MapStrength.weak)
                WeakMapCard(perf: p, showTitle: false)
              else ...[
                Text(mapDrillText(p.map, null),
                    style: const TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 10),
                const WorkshopMapTile(map: WorkshopMap.yprac),
              ],
              const SizedBox(height: 8),
              const WorkshopMapTile(map: WorkshopMap.aimHub5e),
            ],
          ),
        ),
        if (p.recent.isNotEmpty) ...[
          const SizedBox(height: 8),
          const SectionHeader(title: 'Bu Haritadaki Maçlar'),
          for (final m in p.recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MatchTile(
                match: m,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => MatchDetailScreen(matchId: m.matchId),
                )),
              ),
            ),
        ],
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.perf});
  final MapPerformance perf;

  @override
  Widget build(BuildContext context) {
    final asset = mapAssetPath(perf.map);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 16 / 7,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (asset != null)
              Image.asset(asset, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: AppColors.card))
            else
              const ColoredBox(color: AppColors.card),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x22000000), Color(0xDD000000)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(perf.map,
                        style: AppText.display(30), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  MapStrengthChip(strength: perf.strength),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AimSection extends StatelessWidget {
  const _AimSection({required this.perf});
  final MapPerformance perf;

  @override
  Widget build(BuildContext context) {
    final aim = perf.aim;
    if (aim == null || aim.total == 0) {
      return SectionCard(
        title: 'Aim Ölçümleri',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${perf.map} haritasında henüz video analizin yok. Bu haritadan bir oyun '
              'videosu yükle (dosya adında harita adı geçerse otomatik eşleşir); nişan '
              'sapması ve flick süren harita bazında çıksın.',
              style: AppText.caption,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => openUpload(context),
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('Video yükle'),
              ),
            ),
          ],
        ),
      );
    }
    return SectionCard(
      title: 'Aim Ölçümleri',
      subtitle: '${perf.analyses.length} analiz · ${aim.total} çatışma'
          '${perf.aimSimulated ? ' · simülasyon verisi' : ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              MetricChip(
                icon: Icons.center_focus_weak,
                label: 'Sapma ${aim.avgOffset.round()} px',
                color: aim.avgOffset <= 40
                    ? AppColors.win
                    : (aim.avgOffset <= 120 ? AppColors.warning : AppColors.loss),
              ),
              MetricChip(
                icon: Icons.timer_outlined,
                label: 'Hedefe ${aim.avgTimeMs.round()} ms',
              ),
              MetricChip(
                icon: Icons.tune,
                label: 'Düzeltme ${aim.avgCorrectionPx.round()} px',
              ),
              MetricChip(
                icon: Icons.gps_fixed,
                label: 'Kill %${aim.hitRate.round()}',
                color: aim.hitRate >= 50 ? AppColors.win : AppColors.loss,
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final a in perf.analyses.take(5))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                a.simulated ? Icons.science_outlined : Icons.videocam_outlined,
                color: AppColors.textSecondary,
              ),
              title: Text(a.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${Fmt.relative(a.createdAt)} · skor ${a.overallScore}',
                  style: AppText.caption),
              trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AnalysisResultScreen(analysisId: a.id!),
              )),
            ),
        ],
      ),
    );
  }
}
