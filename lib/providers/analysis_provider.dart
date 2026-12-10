import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/analysis_result.dart';
import '../services/demo_analyzer.dart';
import 'fight_provider.dart';
import 'repository_providers.dart';

/// Analiz motoru. Testlerde kısa adım süresiyle değiştirilir.
final demoAnalyzerProvider = Provider<DemoAnalyzer>((ref) => const DemoAnalyzer());

/// Kaydedilmiş tüm demo/video analizleri (en yeni en üstte).
class AnalysesNotifier extends AsyncNotifier<List<AnalysisResult>> {
  @override
  Future<List<AnalysisResult>> build() => ref.read(analysisRepositoryProvider).getAll();

  /// Analiz motorunun ürettiği raporu kaydeder ve id'li halini döndürür.
  Future<AnalysisResult> saveDraft(AnalysisDraft draft) async {
    final saved = await ref.read(analysisRepositoryProvider).insert(draft);
    await _reload();
    ref.invalidate(fightsProvider);
    return saved;
  }

  Future<void> deleteAnalysis(int id) async {
    await ref.read(analysisRepositoryProvider).delete(id);
    await _reload();
    ref.invalidate(fightsProvider);
  }

  Future<void> _reload() async {
    state = await AsyncValue.guard(ref.read(analysisRepositoryProvider).getAll);
  }
}

final analysesProvider =
    AsyncNotifierProvider<AnalysesNotifier, List<AnalysisResult>>(AnalysesNotifier.new);

final analysisByIdProvider = Provider.family<AsyncValue<AnalysisResult?>, int>((ref, id) {
  return ref.watch(analysesProvider).whenData((l) => l.where((a) => a.id == id).firstOrNull);
});

/// Bir FACEIT maçına bağlı analizler.
final analysesForMatchProvider = Provider.family<List<AnalysisResult>, String>((ref, matchId) {
  final all = ref.watch(analysesProvider).valueOrNull ?? const [];
  return all.where((a) => a.faceitMatchId == matchId).toList();
});
