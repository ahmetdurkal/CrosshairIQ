import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/repositories.dart';

/// Veritabanı ve repository'ler provider olarak sunulur. Böylece testlerde
/// `ProviderScope(overrides: [...])` ile sahte (fake) sürümleri verilebilir.
final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase.instance);

final userRepositoryProvider =
    Provider((ref) => UserRepository(ref.watch(appDatabaseProvider)));

final analysisRepositoryProvider =
    Provider((ref) => AnalysisRepository(ref.watch(appDatabaseProvider)));

final fightRepositoryProvider =
    Provider((ref) => FightRepository(ref.watch(appDatabaseProvider)));

final trainingRepositoryProvider =
    Provider((ref) => TrainingRepository(ref.watch(appDatabaseProvider)));
