import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Tablo adları tek yerde tutulur.
abstract final class Tables {
  static const userProfile = 'user_profile';
  static const analyses = 'analyses';
  static const fightAnalyses = 'fight_analyses';
  static const trainingItems = 'training_items';

  /// Sürüm 1'de kullanılan, artık olmayan tablo (elle girilen maçlar).
  static const legacyMatches = 'matches';
}

/// SQLite veritabanı bağlantısını yöneten tekil (singleton) sınıf.
///
/// Veritabanı ilk erişimde açılır ve uygulama boyunca aynı bağlantı kullanılır.
/// Veriler cihazda kalıcıdır; uygulama kapatılıp açılsa da kaybolmaz.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _dbName = 'crosshair_iq.db';
  /// Sürüm geçmişi:
  ///  1: elle girilen maçlar + çatışma analizleri
  ///  2: FACEIT entegrasyonu; maçlar API'den gelir, çatışmalar demo analizlerine bağlıdır
  ///  3: çatışmalara videodaki zaman damgası (video_time_ms)
  static const _dbVersion = 3;

  Database? _db;
  Future<Database>? _opening;

  /// Açık veritabanını döndürür; gerekirse açar. Aynı anda gelen çağrılar
  /// tek bir açma işlemini paylaşır.
  Future<Database> get database async {
    if (_db != null) return _db!;
    _opening ??= _open();
    _db = await _opening;
    return _db!;
  }

  Future<Database> _open() async {
    // Web'de dosya sistemi yok; veritabanı adı yeterli (IndexedDB'de saklanır).
    final path = kIsWeb ? _dbName : p.join(await getDatabasesPath(), _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      // SQLite'ta foreign key kısıtları varsayılan olarak kapalıdır.
      // Maç silinince çatışmalarının da silinmesi (CASCADE) için açıyoruz.
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    _createCoreTables(batch);
    _createTrainingTable(batch);
    await batch.commit(noResult: true);
  }

  /// v1 -> v2: Elle girilen maç verisi FACEIT'e taşındığı için eski maç ve
  /// çatışma tabloları kaldırılır. Çalışma planı (training_items) korunur.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      final batch = db.batch();
      batch.execute('DROP TABLE IF EXISTS ${Tables.fightAnalyses}');
      batch.execute('DROP TABLE IF EXISTS ${Tables.legacyMatches}');
      batch.execute('DROP TABLE IF EXISTS ${Tables.userProfile}');
      _createCoreTables(batch);
      await batch.commit(noResult: true);
    }
    // v2 -> v3: yeni kolon. (v1'den gelenlerde tablo zaten yeni şemayla kuruldu.)
    if (oldVersion == 2) {
      await db.execute(
        'ALTER TABLE ${Tables.fightAnalyses} ADD COLUMN video_time_ms INTEGER',
      );
    }
  }

  void _createCoreTables(Batch batch) {
    batch.execute('''
      CREATE TABLE ${Tables.userProfile} (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        nickname TEXT NOT NULL,
        player_id TEXT NOT NULL,
        avatar TEXT,
        country TEXT,
        skill_level INTEGER,
        elo INTEGER,
        created_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE ${Tables.analyses} (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        file_name TEXT NOT NULL,
        source TEXT NOT NULL,
        file_size INTEGER NOT NULL DEFAULT 0,
        map_name TEXT NOT NULL,
        faceit_match_id TEXT,
        overall_score INTEGER NOT NULL DEFAULT 0,
        simulated INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE ${Tables.fightAnalyses} (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        analysis_id INTEGER NOT NULL,
        round INTEGER NOT NULL,
        description TEXT NOT NULL,
        main_image TEXT,
        pre_aim_note TEXT NOT NULL DEFAULT '',
        pre_aim_offset_x REAL NOT NULL DEFAULT 0,
        pre_aim_offset_y REAL NOT NULL DEFAULT 0,
        pre_aim_image TEXT,
        timing_note TEXT NOT NULL DEFAULT '',
        time_to_target_ms INTEGER NOT NULL DEFAULT 0,
        timing_image TEXT,
        correction_note TEXT NOT NULL DEFAULT '',
        correction_px REAL NOT NULL DEFAULT 0,
        correction_image TEXT,
        shot_note TEXT NOT NULL DEFAULT '',
        shot_result TEXT NOT NULL,
        shot_image TEXT,
        video_time_ms INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (analysis_id) REFERENCES ${Tables.analyses}(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_fight_analysis ON ${Tables.fightAnalyses}(analysis_id)',
    );
  }

  void _createTrainingTable(Batch batch) {
    batch.execute('''
      CREATE TABLE ${Tables.trainingItems} (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL,
        occurrences INTEGER NOT NULL DEFAULT 1,
        exercise TEXT NOT NULL DEFAULT '',
        is_completed INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
  }
}
