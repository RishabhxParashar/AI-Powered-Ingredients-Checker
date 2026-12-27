import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/accuracy_flag.dart';
import '../models/ingredient_record.dart';
import '../models/product_mode.dart';
import '../models/scan_analysis_result.dart';
import '../services/pipeline_interfaces.dart';
import 'ingredient_seed_data.dart';

/// Singleton SQLite manager backing PureCheck's offline dictionary, scan
/// history, and silent continuous-learning tables.
class DatabaseHelper
    implements
        IngredientLookupSource,
        LocalHistoryRepository,
        AdaptiveLearningStore {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const String _dbName = 'purecheck.db';
  static const int _dbVersion = 4;

  static const String tableIngredients = 'ingredients';
  static const String tableScanHistory = 'scan_history';
  static const String tableAccuracyFlags = 'accuracy_flags';
  static const String tableLearnedQueue = 'learned_ingredients';
  static const String tableAdaptiveMemory = 'adaptive_model_memory';

  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _openDatabase();
    return _database!;
  }

  Future<Database> _openDatabase() async {
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, _dbName);

    return openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _ensureSeeded,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableIngredients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        aliases TEXT NOT NULL DEFAULT '',
        type TEXT NOT NULL,
        rating TEXT NOT NULL,
        score_impact REAL NOT NULL,
        short_reason TEXT NOT NULL,
        concerns TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_ingredients_type ON $tableIngredients (type)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX idx_ingredients_name_type ON $tableIngredients (name, type)',
    );

    await db.execute('''
      CREATE TABLE $tableScanHistory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_name TEXT,
        mode TEXT NOT NULL,
        category TEXT NOT NULL,
        safety_score INTEGER NOT NULL,
        grade TEXT NOT NULL,
        raw_text TEXT NOT NULL,
        results_json TEXT NOT NULL,
        timestamp INTEGER NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_history_timestamp ON $tableScanHistory (timestamp DESC)',
    );

    await _createAccuracyFlagsTable(db);
    await _createContinuousLearningTables(db);
    await _seedIngredients(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createAccuracyFlagsTable(db);
    }
    if (oldVersion < 3) {
      // Refresh ingredient dictionary with expanded E/INS codes & acronyms.
      await _seedIngredients(db, replaceExisting: true);
    }
    if (oldVersion < 4) {
      await _createContinuousLearningTables(db);
    }
  }

  Future<void> _createContinuousLearningTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableLearnedQueue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        raw_name TEXT NOT NULL,
        normalized_name TEXT NOT NULL,
        mode TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'queued',
        seen_count INTEGER NOT NULL DEFAULT 1,
        last_seen INTEGER NOT NULL,
        UNIQUE(normalized_name, mode)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableAdaptiveMemory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        normalized_name TEXT NOT NULL,
        mode TEXT NOT NULL,
        rating TEXT NOT NULL,
        score_impact REAL NOT NULL,
        confidence REAL NOT NULL,
        feature_vector TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        UNIQUE(normalized_name, mode)
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_adaptive_mode ON $tableAdaptiveMemory (mode)',
    );
  }

  Future<void> _createAccuracyFlagsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableAccuracyFlags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        scan_id INTEGER,
        ingredient_name TEXT NOT NULL,
        reported_issue TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        timestamp INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _ensureSeeded(Database db) async {
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM $tableIngredients'),
    );
    if ((count ?? 0) == 0) {
      await _seedIngredients(db);
    }
  }

  Future<void> _seedIngredients(
    Database db, {
    bool replaceExisting = false,
  }) async {
    final batch = db.batch();
    for (final record in IngredientSeedData.all) {
      batch.insert(
        tableIngredients,
        record.toMap(),
        conflictAlgorithm:
            replaceExisting ? ConflictAlgorithm.replace : ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<IngredientRecord>> getIngredientsByType(ProductMode type) async {
    final db = await database;
    final rows = await db.query(
      tableIngredients,
      where: 'type = ?',
      whereArgs: [type.storageKey],
    );
    return rows.map(IngredientRecord.fromMap).toList(growable: false);
  }

  @override
  Future<int> saveScan(ScanAnalysisResult result) async {
    final db = await database;
    return db.insert(
      tableScanHistory,
      result.toHistoryMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> updateProductName(int scanId, String productName) async {
    final db = await database;
    await db.update(
      tableScanHistory,
      {'product_name': productName.trim()},
      where: 'id = ?',
      whereArgs: [scanId],
    );
  }

  @override
  Future<int> saveAccuracyFlag(AccuracyFlag flag) async {
    final db = await database;
    return db.insert(tableAccuracyFlags, flag.toMap());
  }

  @override
  Future<List<ScanAnalysisResult>> fetchAllScans() async {
    final db = await database;
    final rows = await db.query(
      tableScanHistory,
      orderBy: 'timestamp DESC',
    );
    return rows
        .map(ScanAnalysisResult.fromHistoryMap)
        .toList(growable: false);
  }

  @override
  Future<void> deleteScan(int scanId) async {
    final db = await database;
    await db.delete(
      tableScanHistory,
      where: 'id = ?',
      whereArgs: [scanId],
    );
  }

  @override
  Future<void> clearAllScans() async {
    final db = await database;
    await db.delete(tableScanHistory);
  }

  @override
  Future<int> getIngredientCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM $tableIngredients'),
        ) ??
        0;
  }

  @override
  Future<void> recordUnseenOccurrence({
    required String rawName,
    required String normalizedName,
    required ProductMode mode,
    required String status,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = await db.query(
      tableLearnedQueue,
      columns: ['id', 'seen_count'],
      where: 'normalized_name = ? AND mode = ?',
      whereArgs: [normalizedName, mode.storageKey],
      limit: 1,
    );

    if (existing.isEmpty) {
      await db.insert(
        tableLearnedQueue,
        {
          'raw_name': rawName,
          'normalized_name': normalizedName,
          'mode': mode.storageKey,
          'status': status,
          'seen_count': 1,
          'last_seen': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    } else {
      final id = existing.first['id'] as int;
      final count = (existing.first['seen_count'] as int? ?? 1) + 1;
      await db.update(
        tableLearnedQueue,
        {
          'raw_name': rawName,
          'status': status,
          'seen_count': count,
          'last_seen': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  @override
  Future<bool> upsertLearnedIngredient(IngredientRecord record) async {
    final db = await database;
    // Never overwrite curated seed records — only add genuinely new items.
    final insertedId = await db.insert(
      tableIngredients,
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return insertedId > 0;
  }

  @override
  Future<void> saveAdaptivePrototype({
    required String normalizedName,
    required ProductMode mode,
    required IngredientRating rating,
    required double scoreImpact,
    required double confidence,
    required List<double> featureVector,
  }) async {
    final db = await database;
    // Store sparse non-zero feature indices/values to keep SQLite compact.
    final sparse = <String, double>{};
    for (int i = 0; i < featureVector.length; i++) {
      final v = featureVector[i];
      if (v.abs() > 1e-6) {
        sparse['$i'] = double.parse(v.toStringAsFixed(4));
      }
    }

    await db.insert(
      tableAdaptiveMemory,
      {
        'normalized_name': normalizedName,
        'mode': mode.storageKey,
        'rating': rating.dbValue,
        'score_impact': scoreImpact,
        'confidence': confidence,
        'feature_vector': jsonEncode(sparse),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<AdaptivePrototype>> loadAdaptivePrototypes(ProductMode mode) async {
    final db = await database;
    final rows = await db.query(
      tableAdaptiveMemory,
      where: 'mode = ?',
      whereArgs: [mode.storageKey],
      orderBy: 'updated_at DESC',
      limit: 250,
    );

    final prototypes = <AdaptivePrototype>[];
    for (final row in rows) {
      final rawVec = (row['feature_vector'] as String?) ?? '{}';
      final decoded = jsonDecode(rawVec) as Map<String, dynamic>;
      final vec = List<double>.filled(2048, 0.0);
      for (final entry in decoded.entries) {
        final idx = int.tryParse(entry.key);
        if (idx != null && idx >= 0 && idx < vec.length) {
          vec[idx] = (entry.value as num).toDouble();
        }
      }
      prototypes.add(
        AdaptivePrototype(
          normalizedName: (row['normalized_name'] as String?) ?? '',
          mode: ProductMode.fromStorageKey(row['mode'] as String?),
          rating: IngredientRating.fromDbValue(row['rating'] as String?),
          scoreImpact: (row['score_impact'] as num?)?.toDouble() ?? 0.0,
          confidence: (row['confidence'] as num?)?.toDouble() ?? 0.0,
          featureVector: vec,
        ),
      );
    }
    return prototypes;
  }

  /// Internal helper exporting learned ingredients for offline `.tflite`
  /// retraining via `ml_training/train_and_export_tflite.py`.
  Future<List<Map<String, Object?>>> exportLearnedQueue() async {
    final db = await database;
    return db.query(tableLearnedQueue, orderBy: 'seen_count DESC, last_seen DESC');
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
