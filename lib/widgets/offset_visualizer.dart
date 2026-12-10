import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Görselleştirilecek tek bir sapma noktası.
class OffsetPoint {
  const OffsetPoint(this.dx, this.dy, {this.hit});

  /// Yatay sapma (px). + sağ.
  final double dx;

  /// Dikey sapma (px). + yukarı.
  final double dy;

  /// null => sonuç bilinmiyor (turuncu), true => isabet, false => ıska.
  final bool? hit;
}

/// Başlangıç nişanını görselleştirir: merkezde nişangah, halkalar ve
/// hedefin (kafanın) nişangaha göre konumu. Tek nokta (form önizlemesi)
/// veya çok nokta (tüm analizlerin dağılımı) çizebilir.
class OffsetVisualizer extends StatelessWidget {
  const OffsetVisualizer({
    super.key,
    required this.points,
    this.height = 200,
    this.showGuideLine = false,
  });

  final List<OffsetPoint> points;
  final double height;

  /// Tek nokta modunda nişangahtan hedefe kesikli çizgi çizer.
  final bool showGuideLine;

  @override
  Widget build(BuildContext context) {
    // Ölçek: en uzak noktaya göre otomatik, en az 100 px.
    final maxAbs = points.fold<double>(
      0,
      (m, p) => math.max(m, math.max(p.dx.abs(), p.dy.abs())),
    );
    final range = math.max(100.0, maxAbs * 1.15);

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _OffsetPainter(
                points: points,
                range: range,
                showGuideLine: showGuideLine,
              ),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 0,
            child: Text('Halka = ${(range / 3).round()} px', style: AppText.caption),
          ),
        ],
      ),
    );
  }
}

class _OffsetPainter extends CustomPainter {
  _OffsetPainter({
    required this.points,
    required this.range,
    required this.showGuideLine,
  });

  final List<OffsetPoint> points;
  final double range;
  final bool showGuideLine;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 6;
    final scale = radius / range;

    // Arka plan halkaları
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(center, radius * i / 3, ringPaint);
    }
    // Eksenler
    final axisPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      axisPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      axisPaint,
    );

    // Noktalar (ekranda y aşağı doğru arttığı için dy ters çevrilir)
    for (final p in points) {
      var pos = Offset(p.dx * scale, -p.dy * scale);
      if (pos.distance > radius) pos = pos / pos.distance * radius;
      final target = center + pos;
      final color = p.hit == null
          ? AppColors.accent
          : (p.hit! ? AppColors.win : AppColors.loss);

      if (showGuideLine) {
        _drawDashedLine(canvas, center, target, color.withValues(alpha: 0.7));
      }
      canvas.drawCircle(target, 9, Paint()..color = color.withValues(alpha: 0.18));
      canvas.drawCircle(target, 4.5, Paint()..color = color);
    }

    // Nişangah (CS2 tarzı, ortası boş 4 çizgi)
    final crossPaint = Paint()
      ..color = AppColors.textPrimary
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square;
    const gap = 4.0, len = 9.0;
    canvas.drawLine(center.translate(gap, 0), center.translate(gap + len, 0), crossPaint);
    canvas.drawLine(center.translate(-gap, 0), center.translate(-gap - len, 0), crossPaint);
    canvas.drawLine(center.translate(0, gap), center.translate(0, gap + len), crossPaint);
    canvas.drawLine(center.translate(0, -gap), center.translate(0, -gap - len), crossPaint);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final total = (b - a).distance;
    if (total == 0) return;
    final dir = (b - a) / total;
    const dash = 5.0, space = 4.0;
    for (double d = 0; d < total; d += dash + space) {
      final end = math.min(d + dash, total);
      canvas.drawLine(a + dir * d, a + dir * end, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OffsetPainter old) =>
      old.points != points || old.range != range;
}
