import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/map_insights.dart';
import 'analysis_provider.dart';
import 'faceit_provider.dart';
import 'fight_provider.dart';

/// Harita bazlı performans: FACEIT tüm zamanlar + son maçlar + analizler.
///
/// FACEIT verisi yüklenirken yükleniyor, ikisi de alınamazsa hata döner.
/// Biri alınamazsa diğeriyle (ve yüklenen analizlerle) devam edilir.
final mapReportProvider = Provider<AsyncValue<MapReport>>((ref) {
  final overview = ref.watch(faceitOverviewProvider);
  final matches = ref.watch(faceitMatchesProvider);
  final analyses = ref.watch(analysesProvider).valueOrNull ?? const [];
  final fights = ref.watch(fightsProvider).valueOrNull ?? const [];

  if ((overview.isLoading && !overview.hasValue) || (matches.isLoading && !matches.hasValue)) {
    return const AsyncLoading();
  }
  if (overview.hasError && matches.hasError && analyses.isEmpty) {
    return AsyncError(overview.error!, overview.stackTrace ?? StackTrace.current);
  }
  return AsyncData(MapInsights.build(
    lifetime: overview.valueOrNull?.stats,
    matches: matches.valueOrNull ?? const [],
    analyses: analyses,
    fights: fights,
  ));
});
