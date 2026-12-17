import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/workshop_map.dart';
import '../../providers/faceit_provider.dart';
import '../../providers/map_provider.dart';
import '../../services/map_insights.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/faceit_error_view.dart';
import '../../widgets/map_performance_tile.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/section_card.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/state_views.dart';
import '../../widgets/workshop_map_tile.dart';
import 'map_detail_screen.dart';

void openMapDetail(BuildContext context, String map) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapDetailScreen(map: map)));
}

void openMaps(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapsScreen()));
}

/// Harita Analizi: her haritada kazanma oranı, K/D, HS ve aim ölçümleri;
/// en güçlü/zayıf harita ve zayıf harita için çalışma önerisi.
class MapsScreen extends ConsumerWidget {
  const MapsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(faceitOverviewProvider)
      ..invalidate(faceitMatchesProvider);
    await Future.wait([
      ref.read(faceitOverviewProvider.future),
      ref.read(faceitMatchesProvider.future),
    ]).catchError((_) => <Object>[]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(mapReportProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Harita Analizi')),
      body: report.when(
        skipLoadingOnRefresh: false,
        loading: () => const SkeletonList(count: 6),
        error: (e, _) => FaceitErrorView(error: e, onRetry: () => _refresh(ref)),
        data: (r) {
          if (r.isEmpty) {
            return const EmptyState(
              icon: Icons.map_outlined,
              title: 'Henüz harita verisi yok',
              message: 'FACEIT\'te CS2 maçı oynadıkça ya da haritası belli bir video '
                  'yükledikçe harita performansın burada çıkar.',
            );
          }
          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () => _refresh(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                _Summary(report: r),
                if (r.worst != null) ...[
                  const SizedBox(height: 12),
                  WeakMapCard(perf: r.worst!),
                ],
                const SizedBox(height: 8),
                const SectionHeader(title: 'Tüm Haritalar'),
                for (final p in r.maps)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MapPerformanceTile(perf: p, onTap: () => openMapDetail(context, p.map)),
                  ),
                const SizedBox(height: 4),
                const Text(
                  'Kazanma oranı, K/D ve HS FACEIT tüm zamanlar verisinden; son form son '
                  '30 maçtan gelir. Çubuktaki beyaz çizgi genel kazanma oranın. Bir haritanın '
                  'güçlü/zayıf sayılması için en az ${MapInsights.minMatches} maç gerekir.',
                  style: AppText.caption,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report});
  final MapReport report;

  @override
  Widget build(BuildContext context) {
    final best = report.best;
    final worst = report.worst;
    final base = report.baselineWinRate;
    return SectionCard(
      title: 'Özet',
      subtitle: base == null ? null : 'Genel kazanma oranın ${Fmt.percent(base, digits: 0)}',
      child: (best == null && worst == null)
          ? const Text(
              'Haritalar arasında belirgin bir fark yok ya da karşılaştırma için yeterli maç yok.',
              style: AppText.caption,
            )
          : Row(
              children: [
                Expanded(child: _Extreme(label: 'En iyi harita', perf: best)),
                const SizedBox(width: 10),
                Expanded(child: _Extreme(label: 'En zayıf harita', perf: worst)),
              ],
            ),
    );
  }
}

class _Extreme extends StatelessWidget {
  const _Extreme({required this.label, required this.perf});
  final String label;
  final MapPerformance? perf;

  @override
  Widget build(BuildContext context) {
    final p = perf;
    return Material(
      color: AppColors.cardHigh,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: p == null ? null : () => openMapDetail(context, p.map),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppText.label),
              const SizedBox(height: 8),
              if (p == null)
                const Text('—', style: AppText.caption)
              else
                Row(
                  children: [
                    MapBadge(map: p.map, size: 30, width: 46),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.map,
                              style: AppText.display(16),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          Text(
                            Fmt.percent(p.winRate!, digits: 0),
                            style: TextStyle(
                              color: mapStrengthColor(p.strength),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zayıf harita için çalışma önerisi (Haritalar ve harita detayı).
class WeakMapCard extends StatelessWidget {
  const WeakMapCard({super.key, required this.perf, this.showTitle = true});
  final MapPerformance perf;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final diff = perf.winRateDiff;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.loss.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTitle) ...[
            Row(
              children: [
                const Icon(Icons.trending_down, color: AppColors.loss, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Odaklan: ${perf.map}', style: AppText.display(18)),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          Text(
            mapDrillText(perf.map, diff),
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 10),
          const WorkshopMapTile(map: WorkshopMap.yprac),
        ],
      ),
    );
  }
}

/// Bir harita için prefire çalışması metni.
String mapDrillText(String map, double? winRateDiff) {
  final gap = (winRateDiff != null && winRateDiff < 0)
      ? 'Burada genel ortalamanın ${winRateDiff.abs().round()} puan altındasın. '
      : '';
  return '$gap'
      'Maçtan önce Yprac Hub\'da $map\'i seç ve prefire rotasını nişanı kafa hizasında '
      'tutarak temizle (10-15 dk). Böylece bu haritanın açılarında nişanın rakibin '
      'çıkacağı noktada bekler.';
}
