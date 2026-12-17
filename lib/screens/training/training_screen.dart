import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/stats.dart';
import '../../models/training_item.dart';
import '../../models/workshop_map.dart';
import '../../providers/training_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/match_tile.dart';
import '../../widgets/section_card.dart';
import '../../widgets/state_views.dart';
import '../../widgets/workshop_map_tile.dart';
import '../analysis/upload_screen.dart';
import 'training_form_sheet.dart';

/// Çalışma Planı: tekrarlayan hatalar + verilere göre önerilen egzersizler.
class TrainingScreen extends ConsumerWidget {
  const TrainingScreen({super.key});

  Future<void> _openForm(BuildContext context, {TrainingItem? item}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TrainingFormSheet(item: item),
    );
  }

  /// Ortak hata yakalama: işlem başarısız olursa kullanıcıya göster.
  Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    String? success,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      if (success != null) showMessengerSnack(messenger, success);
    } catch (e) {
      showMessengerSnack(messenger, 'İşlem başarısız: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(trainingProvider);
    final recs = ref.watch(recommendationsProvider);
    final notifier = ref.read(trainingProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Çalışma Planı'),
        actions: [
          IconButton(
            tooltip: 'Hata ekle',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => _openForm(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: itemsAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Çalışma planı yüklenemedi',
          details: '$e',
          onRetry: () => ref.invalidate(trainingProvider),
        ),
        data: (items) {
          final done = items.where((i) => i.isCompleted).length;
          // Planda zaten aynı egzersizle eklenmiş öneriyi tekrar ekletmeyelim.
          bool inPlan(Recommendation r) =>
              items.any((i) => i.title == r.title && i.exercise == r.exercise);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (items.isNotEmpty) ...[
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('İlerleme', style: AppText.sectionTitle)),
                          Text(
                            '$done / ${items.length}',
                            style: AppText.display(20, color: AppColors.accent),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: items.isEmpty ? 0 : done / items.length,
                          minHeight: 8,
                          color: AppColors.accent,
                          backgroundColor: AppColors.cardHigh,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Bir hatayı çözdüğünü düşündüğünde kutucuğu işaretle.',
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // ---- Önerilen egzersizler ----
              const SectionHeader(title: 'Önerilen Egzersizler'),
              for (final r in recs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _RecommendationCard(
                    rec: r,
                    added: inPlan(r),
                    onUpload: () => openUpload(context),
                    onAdd: () => _run(
                      context,
                      () => notifier.save(TrainingItem(
                        title: r.title,
                        description: r.reason,
                        category: r.category,
                        exercise: r.exercise,
                        createdAt: DateTime.now(),
                      )),
                      success: 'Plana eklendi',
                    ),
                  ),
                ),

              // ---- Tekrarlayan hatalar ----
              const SizedBox(height: 4),
              SectionHeader(
                title: 'Tekrarlayan Hatalarım',
                actionLabel: 'Ekle',
                onAction: () => _openForm(context),
              ),
              if (items.isEmpty)
                const SectionCard(
                  child: Text(
                    'Henüz hata eklemedin. Analizlerinde sık gördüğün hataları '
                    '(ör. "Köşelerde nişan yerde") ekleyip tekrarlarını takip et.',
                    style: AppText.caption,
                  ),
                ),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TrainingItemCard(
                    item: item,
                    onToggle: () => _run(context, () => notifier.toggleCompleted(item)),
                    onIncrement: () => _run(context, () => notifier.incrementOccurrence(item)),
                    onEdit: () => _openForm(context, item: item),
                    onDelete: () async {
                      final ok = await showConfirmDialog(
                        context,
                        title: 'Maddeyi sil',
                        message: '"${item.title}" çalışma planından silinecek.',
                        confirmLabel: 'Sil',
                        destructive: true,
                      );
                      if (ok && context.mounted) {
                        await _run(context, () => notifier.delete(item.id!), success: 'Silindi');
                      }
                    },
                  ),
                ),

              // ---- Atölye haritaları ----
              const SizedBox(height: 4),
              const SectionHeader(title: 'Atölye Haritaları'),
              const SectionCard(
                padding: EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 18, color: AppColors.textSecondary),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Haritayı Steam'de açıp \"Abone ol\"a bas. CS2'de Oyna → Atölye "
                        'Haritaları menüsünden haritayı seçip başlat.',
                        style: AppText.caption,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              for (final m in WorkshopMap.catalog)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: WorkshopMapTile(map: m, showSummary: true),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.rec,
    required this.added,
    required this.onAdd,
    required this.onUpload,
  });
  final Recommendation rec;
  final bool added;
  final VoidCallback onAdd;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.accent.withValues(alpha: 0.12), AppColors.card],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_outline, color: AppColors.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(rec.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              MetricChip(label: rec.category.label, color: AppColors.accent),
              if (rec.evidence != null)
                MetricChip(label: rec.evidence!, icon: Icons.insights_outlined),
            ],
          ),
          const SizedBox(height: 8),
          Text(rec.reason, style: AppText.caption),
          if (rec.maps.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Önerilen atölye haritaları',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            for (final m in rec.maps)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: WorkshopMapTile(map: m),
              ),
          ] else ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.fitness_center, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 8),
                Expanded(child: Text(rec.exercise, style: const TextStyle(fontSize: 13))),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (rec.needsData)
                FilledButton.icon(
                  onPressed: onUpload,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('Video yükle'),
                ),
              added
                  ? const MetricChip(label: 'Planda', color: AppColors.win, icon: Icons.check)
                  : OutlinedButton.icon(
                      onPressed: onAdd,
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Plana ekle'),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrainingItemCard extends StatelessWidget {
  const _TrainingItemCard({
    required this.item,
    required this.onToggle,
    required this.onIncrement,
    required this.onEdit,
    required this.onDelete,
  });

  final TrainingItem item;
  final VoidCallback onToggle;
  final VoidCallback onIncrement;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final muted = item.isCompleted;
    return Opacity(
      opacity: muted ? 0.6 : 1,
      child: SectionCard(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: item.isCompleted,
              activeColor: AppColors.win,
              onChanged: (_) => onToggle(),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: muted ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        MetricChip(label: item.category.label, color: AppColors.accent),
                        MetricChip(
                          label: '${item.occurrences}x tekrar',
                          icon: Icons.repeat,
                          color: item.occurrences >= 3 ? AppColors.loss : AppColors.textSecondary,
                        ),
                      ],
                    ),
                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(item.description, style: AppText.caption),
                    ],
                    if (item.exercise.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.cardHigh,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.fitness_center, size: 16, color: AppColors.accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(item.exercise, style: const TextStyle(fontSize: 13)),
                            ),
                          ],
                        ),
                      ),
                      if (WorkshopMap.findIn(item.exercise) case final map?) ...[
                        const SizedBox(height: 6),
                        WorkshopMapTile(map: map),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            Column(
              children: [
                PopupMenuButton<String>(
                  color: AppColors.cardHigh,
                  icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
                  onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Sil', style: TextStyle(color: AppColors.loss)),
                    ),
                  ],
                ),
                if (!item.isCompleted)
                  IconButton(
                    tooltip: 'Bu hatayı yine yaptım (+1)',
                    icon: const Icon(Icons.exposure_plus_1, color: AppColors.textSecondary),
                    onPressed: onIncrement,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
