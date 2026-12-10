import 'package:sqflite/sqflite.dart';

import '../models/fight_analysis.dart';
import '../models/analysis_result.dart';
import '../models/training_item.dart';
import '../models/user_profile.dart';
import '../services/image_storage.dart';
import 'app_database.dart';

/// Repository katmanı: SQL ayrıntılarını ekranlardan ve provider'lardan gizler.
/// Her repository yalnızca kendi tablosuyla ilgilenir.

class UserRepository {
  UserRepository(this._db);
  final AppDatabase _db;

  Future<UserProfile?> getProfile() async {
    final db = await _db.database;
    final rows = await db.query(Tables.userProfile, limit: 1);
    return rows.isEmpty ? null : UserProfile.fromMap(rows.first);
  }

  Future<void> save(UserProfile profile) async {
    final db = await _db.database;
    await db.insert(
      Tables.userProfile,
      profile.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clear() async {
    final db = await _db.database;
    await db.delete(Tables.userProfile);
  }
}

/// Demo/video analiz raporları. Bir rapor ve onun çatışmaları tek bir
/// transaction içinde yazılır: ya hepsi kaydedilir ya hiçbiri.
class AnalysisRepository {
  AnalysisRepository(this._db);
  final AppDatabase _db;

  Future<List<AnalysisResult>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(Tables.analyses, orderBy: 'created_at DESC, id DESC');
    return rows.map(AnalysisResult.fromMap).toList();
  }

  /// Raporu ve çatışmalarını kaydeder, id'si atanmış raporu döndürür.
  Future<AnalysisResult> insert(AnalysisDraft draft) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final id = await txn.insert(Tables.analyses, draft.result.toMap()..remove('id'));
      for (final duel in draft.duels) {
        await txn.insert(
          Tables.fightAnalyses,
          duel.copyWith(analysisId: id).toMap()..remove('id'),
        );
      }
      return draft.result.copyWith(id: id);
    });
  }

  /// Raporu siler; çatışmalar CASCADE ile silinir, görselleri de temizlenir.
  Future<void> delete(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      Tables.fightAnalyses,
      columns: FightAnalysis.imageColumns,
      where: 'analysis_id = ?',
      whereArgs: [id],
    );
    await db.delete(Tables.analyses, where: 'id = ?', whereArgs: [id]);
    await ImageStorage.deleteAll([
      for (final row in rows)
        for (final col in FightAnalysis.imageColumns)
          if (row[col] is String) row[col] as String,
    ]);
  }
}

class FightRepository {
  FightRepository(this._db);
  final AppDatabase _db;

  Future<List<FightAnalysis>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(
      Tables.fightAnalyses,
      orderBy: 'analysis_id DESC, round ASC',
    );
    return rows.map(FightAnalysis.fromMap).toList();
  }

  Future<FightAnalysis> insert(FightAnalysis fight) async {
    final db = await _db.database;
    final id = await db.insert(Tables.fightAnalyses, fight.toMap()..remove('id'));
    return fight.copyWith(id: id);
  }

  Future<FightAnalysis> update(FightAnalysis fight) async {
    if (fight.id == null) throw ArgumentError('Güncellenecek analizin id\'si yok.');
    final db = await _db.database;
    final count = await db.update(
      Tables.fightAnalyses,
      fight.toMap(),
      where: 'id = ?',
      whereArgs: [fight.id],
    );
    if (count == 0) throw StateError('Analiz bulunamadı (silinmiş olabilir).');
    return fight;
  }

  Future<void> delete(FightAnalysis fight) async {
    final db = await _db.database;
    await db.delete(
      Tables.fightAnalyses,
      where: 'id = ?',
      whereArgs: [fight.id],
    );
    await ImageStorage.deleteAll(fight.allImages);
  }
}

class TrainingRepository {
  TrainingRepository(this._db);
  final AppDatabase _db;

  /// Önce tamamlanmamışlar, sonra en çok tekrarlananlar.
  Future<List<TrainingItem>> getAll() async {
    final db = await _db.database;
    final rows = await db.query(
      Tables.trainingItems,
      orderBy: 'is_completed ASC, occurrences DESC, created_at DESC',
    );
    return rows.map(TrainingItem.fromMap).toList();
  }

  Future<int> insert(TrainingItem item) async {
    final db = await _db.database;
    return db.insert(Tables.trainingItems, item.toMap()..remove('id'));
  }

  Future<void> update(TrainingItem item) async {
    final db = await _db.database;
    await db.update(
      Tables.trainingItems,
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.delete(Tables.trainingItems, where: 'id = ?', whereArgs: [id]);
  }
}
