import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/fight_analysis.dart';
import '../models/faceit_match.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

const _axisStyle = TextStyle(color: AppColors.textSecondary, fontSize: 11);

/// FACEIT maçlarından HS% trend çizgi grafiği (son 15 maç, eskiden yeniye).
/// HS verisi olmayan maçlar atlanır; en az 2 veri noktası gerekir.
class HsTrendChart extends StatelessWidget {
  const HsTrendChart({super.key, required this.matches});
  final List<FaceitMatch> matches;

  @override
  Widget build(BuildContext context) {
    final withHs = matches.where((m) => m.hsPercent != null).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final data = withHs.length > 15 ? withHs.sublist(withHs.length - 15) : withHs;

    if (data.length < 2) {
      return const Center(
        child: Text(
          'Trend için HS verisi olan en az 2 maç gerekli.',
          style: AppText.caption,
          textAlign: TextAlign.center,
        ),
      );
    }

    final avg = data.fold<double>(0, (s, m) => s + m.hsPercent!) / data.length;
    final labelStep = (data.length / 5).ceil();

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (data.length - 1).toDouble(),
        minY: 0,
        maxY: 100,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: 25,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.border, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: 25,
              getTitlesWidget: (value, meta) =>
                  Text('${value.toInt()}', style: _axisStyle),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (value != i.toDouble() || i < 0 || i >= data.length) {
                  return const SizedBox.shrink();
                }
                final isLast = i == data.length - 1;
                if (i % labelStep != 0 && !isLast) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(Fmt.dayMonth(data[i].date), style: _axisStyle),
                );
              },
            ),
          ),
        ),
        // Ortalama HS çizgisi
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: avg,
              color: Colors.white38,
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
          ],
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.cardHigh,
            getTooltipItems: (spots) => spots.map((s) {
              final m = data[s.x.toInt()];
              return LineTooltipItem(
                '${m.map}\n${Fmt.percent(s.y)}',
                const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (var i = 0; i < data.length; i++)
                FlSpot(i.toDouble(), data[i].hsPercent!),
            ],
            isCurved: true,
            preventCurveOverShooting: true,
            color: AppColors.accent,
            barWidth: 3,
            dotData: FlDotData(
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: 3.5,
                color: AppColors.accent,
                strokeWidth: 2,
                strokeColor: AppColors.card,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.accent.withValues(alpha: 0.3),
                  AppColors.accent.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Çatışmalardaki hedefe giriş sürelerini çubuk grafikle gösterir.
/// Çubuk rengi değerlendirmeye göre (yeşil/sarı/kırmızı).
class TimeToTargetChart extends StatelessWidget {
  const TimeToTargetChart({super.key, required this.fights});

  /// Kronolojik sırada (eskiden yeniye) çatışmalar.
  final List<FightAnalysis> fights;

  @override
  Widget build(BuildContext context) {
    if (fights.isEmpty) {
      return const Center(child: Text('Veri yok', style: AppText.caption));
    }
    final maxMs = fights.fold<int>(0, (m, f) => f.timeToTargetMs > m ? f.timeToTargetMs : m);
    final maxY = ((maxMs < 450 ? 450 : maxMs) * 1.15 / 100).ceil() * 100.0;

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.border, strokeWidth: 1),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: 250,
              color: AppColors.win.withValues(alpha: 0.6),
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
          ],
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: maxY / 4,
              getTitlesWidget: (value, meta) =>
                  Text('${value.toInt()}', style: _axisStyle),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= fights.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('R${fights[i].round}', style: _axisStyle),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.cardHigh,
            getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
              '${rod.toY.toInt()} ms',
              const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < fights.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: fights[i].timeToTargetMs.toDouble(),
                  color: Rating.timing(fights[i].timeToTargetMs).color,
                  width: 14,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
