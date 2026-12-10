import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Yüklenirken içeriğin yerini tutan, yavaşça "nefes alan" gri kutu.
/// Boş bir spinner yerine sayfanın şeklini göstermek daha profesyonel durur.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 16, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: AppColors.cardHigh,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Kart şeklinde iskelet (liste öğeleri için).
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.height = 84});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
        children: [
          Skeleton(width: 44, height: 44, radius: 10),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(width: 120, height: 14),
                SizedBox(height: 8),
                Skeleton(width: 180, height: 11),
              ],
            ),
          ),
          Skeleton(width: 48, height: 20),
        ],
      ),
    );
  }
}

/// Liste ekranları için hazır iskelet.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6, this.header});
  final int count;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (header != null) ...[header!, const SizedBox(height: 16)],
        for (var i = 0; i < count; i++)
          const Padding(padding: EdgeInsets.only(bottom: 10), child: SkeletonCard()),
      ],
    );
  }
}
