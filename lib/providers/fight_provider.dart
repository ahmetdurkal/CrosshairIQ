import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/fight_analysis.dart';
import 'repository_providers.dart';

/// Tüm çatışma analizleri. Maç bazlı listeler aşağıdaki türetilmiş
/// provider'larla filtrelenir; böylece tek bir yerden yönetilir.
class FightsNotifier extends AsyncNotifier<List<FightAnalysis>> {
  @override
  Future<List<FightAnalysis>> build() =>
      ref.read(fightRepositoryProvider).getAll();

  /// id yoksa ekler, varsa günceller. Kaydedilen analizi döndürür.
  Future<FightAnalysis> saveFight(FightAnalysis fight) async {
    final repo = ref.read(fightRepositoryProvider);
    final saved =
        fight.id == null ? await repo.insert(fight) : await repo.update(fight);
    await _reload();
    return saved;
  }

  Future<void> deleteFight(FightAnalysis fight) async {
    await ref.read(fightRepositoryProvider).delete(fight);
    await _reload();
  }

  Future<void> _reload() async {
    state = await AsyncValue.guard(ref.read(fightRepositoryProvider).getAll);
  }
}

final fightsProvider =
    AsyncNotifierProvider<FightsNotifier, List<FightAnalysis>>(FightsNotifier.new);

/// Bir analize ait çatışmalar (raund sırasına göre).
final fightsByAnalysisProvider =
    Provider.family<AsyncValue<List<FightAnalysis>>, int>((ref, analysisId) {
  return ref.watch(fightsProvider).whenData(
        (all) => all.where((f) => f.analysisId == analysisId).toList()
          ..sort((a, b) => a.round.compareTo(b.round)),
      );
});
