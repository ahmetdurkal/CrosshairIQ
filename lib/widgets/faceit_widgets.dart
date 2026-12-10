import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// FACEIT seviye renkleri (1: gri, 2-3: yeşil, 4-7: sarı, 8-9: turuncu, 10: kırmızı).
Color faceitLevelColor(int? level) {
  if (level == null) return AppColors.textSecondary;
  if (level <= 1) return const Color(0xFFEEEEEE);
  if (level <= 3) return const Color(0xFF1CE400);
  if (level <= 7) return const Color(0xFFFFC800);
  if (level <= 9) return const Color(0xFFFF6309);
  return const Color(0xFFFE1F00);
}

/// Seviyeye göre dolan halka içinde seviye numarası.
class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.level, this.size = 40});
  final int? level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = faceitLevelColor(level);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          fraction: (level ?? 0) / 10,
          color: color,
          stroke: size * 0.09,
        ),
        child: Center(
          child: Text(
            level?.toString() ?? '–',
            style: AppText.display(size * 0.42, color: color),
          ),
        ),
      ),
    );
  }
}

/// 0-100 arası skor halkası (analiz raporu başlığında).
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 84, this.label = 'Aim Skoru'});
  final int score;
  final double size;
  final String label;

  static Color colorFor(int score) =>
      score >= 70 ? AppColors.win : (score >= 45 ? AppColors.warning : AppColors.loss);

  @override
  Widget build(BuildContext context) {
    final color = colorFor(score);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(fraction: score / 100, color: color, stroke: size * 0.08),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$score', style: AppText.display(size * 0.34, color: color)),
              Text(label, style: AppText.caption.copyWith(fontSize: size * 0.11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.color, required this.stroke});
  final double fraction;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color.withValues(alpha: 0.15),
    );
    canvas.drawArc(
      r,
      -math.pi / 2,
      math.pi * 2 * fraction.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.fraction != fraction || old.color != color;
}

/// FACEIT avatarı; yüklenemezse baş harf gösterilir.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.nickname, this.url, this.size = 56});
  final String nickname;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: AppColors.accent,
      alignment: Alignment.center,
      child: Text(
        nickname.isEmpty ? '?' : nickname[0].toUpperCase(),
        style: AppText.display(size * 0.45),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null
            ? fallback
            : Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
      ),
    );
  }
}

/// İki harfli ülke kodundan bayrak emojisi ("tr" -> 🇹🇷).
String countryFlag(String? code) {
  if (code == null || code.length != 2) return '';
  const base = 0x1F1E6;
  final up = code.toUpperCase();
  return String.fromCharCodes([base + up.codeUnitAt(0) - 65, base + up.codeUnitAt(1) - 65]);
}

/// Son maç sonuçları: küçük G/M kareleri.
class RecentForm extends StatelessWidget {
  const RecentForm({super.key, required this.results});
  final List<bool> results;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final win in results.take(5))
          Container(
            margin: const EdgeInsets.only(right: 4),
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (win ? AppColors.win : AppColors.loss).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              win ? 'G' : 'M',
              style: TextStyle(
                color: win ? AppColors.win : AppColors.loss,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    );
  }
}
