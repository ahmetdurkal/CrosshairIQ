import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/stats.dart';
import '../models/training_item.dart';
import 'fight_provider.dart';
import 'repository_providers.dart';

class TrainingNotifier extends AsyncNotifier<List<TrainingItem>> {
  @override
  Future<List<TrainingItem>> build() =>
      ref.read(trainingRepositoryProvider).getAll();

  Future<void> save(TrainingItem item) async {
    final repo = ref.read(trainingRepositoryProvider);
    if (item.id == null) {
      await repo.insert(item);
    } else {
      await repo.update(item);
    }
    await _reload();
  }

  Future<void> toggleCompleted(TrainingItem item) =>
      save(item.copyWith(isCompleted: !item.isCompleted));

  /// "Bu hatayı yine yaptım" -> tekrar sayısını artırır.
  Future<void> incrementOccurrence(TrainingItem item) =>
      save(item.copyWith(occurrences: item.occurrences + 1));

  Future<void> delete(int id) async {
    await ref.read(trainingRepositoryProvider).delete(id);
    await _reload();
  }

  Future<void> _reload() async {
    state = await AsyncValue.guard(ref.read(trainingRepositoryProvider).getAll);
  }
}

final trainingProvider =
    AsyncNotifierProvider<TrainingNotifier, List<TrainingItem>>(
  TrainingNotifier.new,
);

/// Kullanıcının gerçek verilerinden (aim analizleri + tekrarlayan hatalar)
/// egzersiz önerileri üretir. Sabit eşik değerleri bilinçli olarak basit tutuldu.
final recommendationsProvider = Provider<List<Recommendation>>((ref) {
  final fights = ref.watch(fightsProvider).valueOrNull ?? const [];
  final items = ref.watch(trainingProvider).valueOrNull ?? const [];
  final aim = AimStats.from(fights);
  final recs = <Recommendation>[];

  if (fights.isEmpty) {
    recs.add(Recommendation(
      title: 'Temel ısınma rutini',
      reason: 'Henüz çatışma analizi yok. Analiz ekledikçe öneriler kişiselleşir.',
      exercise: TrainingCategory.reaction.suggestions.first,
      category: TrainingCategory.reaction,
    ));
  } else {
    if (aim.avgOffset > 40) {
      recs.add(Recommendation(
        title: 'Nişan yerleşimini iyileştir',
        reason:
            'Ortalama başlangıç sapman ${aim.avgOffset.toStringAsFixed(0)} px. Hedef: 40 px altı.',
        exercise: TrainingCategory.crosshairPlacement.suggestions.first,
        category: TrainingCategory.crosshairPlacement,
      ));
    }
    if (aim.avgTimeMs > 350) {
      recs.add(Recommendation(
        title: 'Hedefe daha hızlı gir',
        reason:
            'Ortalama hedefe giriş süren ${aim.avgTimeMs.toStringAsFixed(0)} ms. Hedef: 350 ms altı.',
        exercise: TrainingCategory.reaction.suggestions.first,
        category: TrainingCategory.reaction,
      ));
    }
    if (aim.hitRate < 50) {
      recs.add(Recommendation(
        title: 'Atış disiplini',
        reason:
            'İlk atış isabet oranın %${aim.hitRate.toStringAsFixed(0)}. Atmadan önce tamamen durmaya odaklan.',
        exercise: TrainingCategory.movement.suggestions.first,
        category: TrainingCategory.movement,
      ));
    }
    if (recs.isEmpty) {
      recs.add(Recommendation(
        title: 'Formu koru',
        reason: 'Metriklerin hedef aralıkta. Kısa bir bakım rutiniyle devam et.',
        exercise: TrainingCategory.correction.suggestions.first,
        category: TrainingCategory.correction,
      ));
    }
  }

  // 3+ kez tekrarlanan ve henüz çözülmemiş hatalar için özel öneri.
  for (final item in items) {
    if (!item.isCompleted && item.occurrences >= 3) {
      recs.add(Recommendation(
        title: 'Tekrarlayan hata: ${item.title}',
        reason: 'Bu hatayı ${item.occurrences} kez kaydettin.',
        exercise: item.category.suggestions[1],
        category: item.category,
      ));
    }
  }
  return recs;
});
