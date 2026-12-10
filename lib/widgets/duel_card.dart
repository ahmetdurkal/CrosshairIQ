import 'package:flutter/material.dart';

import '../models/fight_analysis.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'app_image.dart';
import 'match_tile.dart';

/// Bir çatışmanın 4 adımından biri: kare + başlık + metrik + kısa açıklama.
class DuelStep {
  const DuelStep({
    required this.number,
    required this.title,
    required this.icon,
    required this.image,
    required this.metric,
    required this.color,
    required this.note,
  });

  final int number;
  final String title;
  final IconData icon;

  /// Videodan alınan kare (görsel referansı) ya da elle eklenen fotoğraf.
  final String? image;
  final String metric;
  final Color color;
  final String note;

  /// Bir çatışmanın 4 adımını sırayla üretir.
  static List<DuelStep> of(FightAnalysis d) => [
        DuelStep(
          number: 1,
          title: 'Başlangıç Nişanı',
          icon: Icons.center_focus_weak,
          image: d.preAimImage ?? d.mainImage,
          metric: '${d.offsetDistance.round()} px',
          color: Rating.offset(d.offsetDistance).color,
          note: d.preAimNote,
        ),
        DuelStep(
          number: 2,
          title: 'Hedefe Giriş',
          icon: Icons.timer_outlined,
          image: d.timingImage,
          metric: '${d.timeToTargetMs} ms',
          color: Rating.timing(d.timeToTargetMs).color,
          note: d.timingNote,
        ),
        DuelStep(
          number: 3,
          title: 'Düzeltme',
          icon: Icons.tune,
          image: d.correctionImage,
          metric: '${d.correctionPx.round()} px',
          color:
              d.correctionPx < 8 ? AppColors.win : (d.correctionPx < 20 ? AppColors.warning : AppColors.loss),
          note: d.correctionNote,
        ),
        DuelStep(
          number: 4,
          title: 'Atış Anı',
          icon: Icons.ads_click,
          image: d.shotImage,
          metric: d.shotResult.label,
          color: d.isHit ? AppColors.win : AppColors.loss,
          note: d.shotNote,
        ),
      ];
}

/// "1:23" biçiminde video zamanı.
String videoTime(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Çatışma kartı: başlık + 4 adımın her biri için solda kare, sağda açıklama.
class DuelCard extends StatelessWidget {
  const DuelCard({super.key, required this.fight, this.onEdit});

  final FightAnalysis fight;

  /// Çatışma detay / düzenleme ekranını açar.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final d = fight;
    final steps = DuelStep.of(d);
    final caption = [
      if (d.videoTimeMs != null) '▶ ${videoTime(d.videoTimeMs!)}',
      d.description,
    ].join(' · ');

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---- Başlık ----
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('R${d.round}', style: AppText.display(18, color: AppColors.accent)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Raund ${d.round}', style: AppText.display(18)),
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                MetricChip(
                  label: d.shotResult.label,
                  color: d.isHit ? AppColors.win : AppColors.loss,
                  icon: d.isHit ? Icons.check : Icons.close,
                ),
                IconButton(
                  tooltip: 'Detay / düzenle',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          // ---- 4 adım ----
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                for (final s in steps)
                  Padding(
                    padding: EdgeInsets.only(bottom: s.number == 4 ? 0 : 12),
                    child: StepFrameRow(
                      step: s,
                      fullscreenTitle: 'Raund ${d.round} · ${s.title}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Solda kare (16:9), sağda adım başlığı, metrik ve kısa açıklama.
class StepFrameRow extends StatelessWidget {
  const StepFrameRow({
    super.key,
    required this.step,
    this.fullscreenTitle,
    this.label,
  });

  final DuelStep step;
  final String? fullscreenTitle;

  /// Başlığın üstündeki küçük etiket (ör. "Örnek an · Raund 7").
  final String? label;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth * 0.42).clamp(116.0, 300.0);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FrameThumb(
            image: step.image,
            width: w,
            badge: step.number.toString().padLeft(2, '0'),
            icon: step.icon,
            onTap: step.image == null
                ? null
                : () => showImageFullscreen(
                      context,
                      step.image!,
                      title: fullscreenTitle ?? step.title,
                      caption: step.note,
                    ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null) Text(label!, style: AppText.caption),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        step.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(step.metric, style: AppText.display(17, color: step.color)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  step.note.isEmpty ? '—' : step.note,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }
}

/// 16:9 kare küçük resmi; kare yoksa adımın simgesiyle yer tutucu.
class FrameThumb extends StatelessWidget {
  const FrameThumb({
    super.key,
    required this.image,
    required this.width,
    required this.badge,
    required this.icon,
    this.onTap,
  });

  final String? image;
  final double width;
  final String badge;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Material(
            color: AppColors.cardHigh,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image != null)
                    AppImage(image!)
                  else
                    Center(
                      child: Icon(icon, size: 28, color: AppColors.accent.withValues(alpha: 0.55)),
                    ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(badge, style: AppText.display(13)),
                    ),
                  ),
                  if (image != null)
                    Positioned(
                      right: 5,
                      bottom: 5,
                      child: Icon(
                        Icons.fullscreen,
                        size: 18,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
