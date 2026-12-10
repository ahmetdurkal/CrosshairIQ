import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/faceit_match.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// FACEIT maç listesi satırı: solda sonuç şeridi, harita rozeti, skor, K/D/A.
class MatchTile extends StatelessWidget {
  const MatchTile({super.key, required this.match, this.onTap, this.trailing});

  final FaceitMatch match;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = match.won == null
        ? AppColors.textSecondary
        : (match.won! ? AppColors.win : AppColors.loss);
    final statsLine = match.hasPlayerStats
        ? '${match.kills}/${match.deaths}/${match.assists}'
            '${match.kd != null ? '  ·  K/D ${Fmt.decimal(match.kd!)}' : ''}'
            '${match.hsPercent != null ? '  ·  HS ${Fmt.percent(match.hsPercent!, digits: 0)}' : ''}'
        : 'Kişisel istatistik yok';

    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                  child: Row(
                    children: [
                      MapBadge(map: match.map),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    match.map,
                                    style: AppText.display(18),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (match.won != null) ...[
                                  const SizedBox(width: 8),
                                  ResultBadge(won: match.won!),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              Fmt.relative(match.date),
                              style: AppText.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              statsLine,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: match.hasPlayerStats
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(match.scoreText, style: AppText.display(22, color: color)),
                      if (trailing != null) trailing!,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Harita adının ilk iki harfinden oluşan kare rozet.
class MapBadge extends StatelessWidget {
  const MapBadge({super.key, required this.map, this.size = 44});
  final String map;
  final double size;

  @override
  Widget build(BuildContext context) {
    final compact = map.replaceAll(' ', '');
    final initials = map == 'Bilinmiyor'
        ? '?'
        : compact.substring(0, math.min(2, compact.length)).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.23),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.accent.withValues(alpha: 0.32),
            AppColors.accent.withValues(alpha: 0.06),
          ],
        ),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Text(initials, style: AppText.display(size * 0.4)),
    );
  }
}

/// "G" / "M" (veya tam metin) sonuç etiketi.
class ResultBadge extends StatelessWidget {
  const ResultBadge({super.key, required this.won, this.compact = true});
  final bool won;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = won ? AppColors.win : AppColors.loss;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        compact ? (won ? 'G' : 'M') : (won ? 'Galibiyet' : 'Mağlubiyet'),
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Küçük renkli etiket (metrikler için).
class MetricChip extends StatelessWidget {
  const MetricChip({super.key, required this.label, this.color, this.icon});
  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: c),
            const SizedBox(width: 4),
          ],
          Text(label, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
