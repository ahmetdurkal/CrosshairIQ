import 'package:flutter/material.dart';

import '../services/map_insights.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'match_tile.dart';

Color mapStrengthColor(MapStrength s) => switch (s) {
      MapStrength.strong => AppColors.win,
      MapStrength.weak => AppColors.loss,
      MapStrength.average => AppColors.warning,
      MapStrength.unknown => AppColors.textSecondary,
    };

/// "Güçlü" / "Zayıf" etiketi.
class MapStrengthChip extends StatelessWidget {
  const MapStrengthChip({super.key, required this.strength});
  final MapStrength strength;

  @override
  Widget build(BuildContext context) {
    final c = mapStrengthColor(strength);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        strength.label,
        style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Kazanma oranı çubuğu; genel ortalama ince bir çizgiyle işaretlenir.
class WinRateBar extends StatelessWidget {
  const WinRateBar({super.key, required this.value, this.baseline, required this.color});
  final double value;
  final double? baseline;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 6,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                color: AppColors.cardHigh,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Container(
              width: w * (value.clamp(0, 100) / 100),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
            if (baseline != null)
              Positioned(
                left: (w * (baseline!.clamp(0, 100) / 100) - 1).clamp(0, w - 2),
                top: -3,
                bottom: -3,
                child: Container(width: 2, color: AppColors.textPrimary.withValues(alpha: 0.7)),
              ),
          ],
        );
      }),
    );
  }
}

/// Harita listesi satırı: görsel, ad, durum, maç sayısı, K/D ve kazanma oranı.
class MapPerformanceTile extends StatelessWidget {
  const MapPerformanceTile({super.key, required this.perf, this.onTap});
  final MapPerformance perf;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = mapStrengthColor(perf.strength);
    final wr = perf.winRate;
    final parts = <String>[
      '${perf.totalMatches} maç',
      if (perf.kd != null) 'K/D ${Fmt.decimal(perf.kd!)}',
      if (perf.hs != null) 'HS ${Fmt.percent(perf.hs!, digits: 0)}',
      if (perf.analyses.isNotEmpty) '${perf.analyses.length} analiz',
    ];

    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          child: Row(
            children: [
              MapBadge(map: perf.map, size: 48, width: 76),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            perf.map,
                            style: AppText.display(18),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        MapStrengthChip(strength: perf.strength),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      parts.join('  ·  '),
                      style: AppText.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (wr != null) ...[
                      const SizedBox(height: 8),
                      WinRateBar(value: wr, baseline: perf.baselineWinRate, color: color),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    wr == null ? '—' : Fmt.percent(wr, digits: 0),
                    style: AppText.display(22, color: color),
                  ),
                  const Text('kazanma', style: AppText.caption),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
