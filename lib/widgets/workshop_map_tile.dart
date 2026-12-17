import 'package:flutter/material.dart';

import '../models/workshop_map.dart';
import '../services/link_opener.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';

/// Atölye haritası satırı: önizleme görseli, ad, önerilen çalışma ve
/// "Steam'de aç" düğmesi.
class WorkshopMapTile extends StatelessWidget {
  const WorkshopMapTile(
      {super.key, required this.map, this.showSummary = false});
  final WorkshopMap map;
  final bool showSummary;

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await openExternal(map.url);
    if (!ok)
      showMessengerSnack(messenger, 'Steam sayfası açılamadı: ${map.url}',
          isError: true);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardHigh,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, box) {
        // Dar alanlarda (ör. plan maddesinin içi) küçük görsel + ikon düğme.
        final compact = box.maxWidth < 300;
        return InkWell(
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: compact ? 64 : 96,
                    height: compact ? 36 : 54,
                    child: Image.network(
                      map.previewUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 288,
                      semanticLabel: map.name,
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.card,
                        alignment: Alignment.center,
                        child: const Icon(Icons.map_outlined,
                            color: AppColors.textSecondary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(map.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13.5)),
                      const SizedBox(height: 2),
                      Text(
                        showSummary ? '${map.summary} ${map.drill}' : map.drill,
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                if (compact)
                  IconButton(
                    tooltip: "Steam Atölyesi'nde aç",
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _open(context),
                    icon: const Icon(Icons.open_in_new,
                        size: 18, color: AppColors.accent),
                  )
                else
                  Tooltip(
                    message: "Steam Atölyesi'nde aç",
                    child: TextButton.icon(
                      onPressed: () => _open(context),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: AppColors.accent,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Steam'),
                    ),
                  ),
              ],
            ),
          ),
        );
      }),
    );
  }
}
