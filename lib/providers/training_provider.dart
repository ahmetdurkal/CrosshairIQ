import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/stats.dart';
import '../models/training_item.dart';
import '../services/training_coach.dart';
import 'analysis_provider.dart';
import 'fight_provider.dart';
import 'map_provider.dart';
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

/// Yüklenen analizlerden (gerçek ölçümler öncelikli) ve tekrarlayan
/// hatalardan antrenman önerileri üretir (bkz. [TrainingCoach]).
final recommendationsProvider = Provider<List<Recommendation>>((ref) {
  return TrainingCoach.recommend(
    fights: ref.watch(fightsProvider).valueOrNull ?? const [],
    analyses: ref.watch(analysesProvider).valueOrNull ?? const [],
    items: ref.watch(trainingProvider).valueOrNull ?? const [],
    maps: ref.watch(mapReportProvider).valueOrNull,
  );
});
