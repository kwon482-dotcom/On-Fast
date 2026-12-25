import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/challenge_log_model.dart';
import '../models/challenge_model.dart';
import 'challenge_calculator.dart';
import 'locale_service.dart';

class RelapseResetResult {
  final ChallengeModel updatedChallenge;
  final ChallengeLogModel relapseLog;
  final bool isNewBestRecord;

  const RelapseResetResult({
    required this.updatedChallenge,
    required this.relapseLog,
    required this.isNewBestRecord,
  });
}

class DatabaseService {
  static Database? _database;
  static Future<Database>? _initFuture;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _initFuture ??= _initDatabase();
    try {
      _database = await _initFuture!;
      return _database!;
    } catch (e) {
      _initFuture = null;
      rethrow;
    }
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'on_fast.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE challenges (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            tracking_mode TEXT NOT NULL DEFAULT 'timer',
            started_at TEXT NOT NULL,
            best_duration_seconds INTEGER NOT NULL DEFAULT 0,
            unit_cost REAL NOT NULL DEFAULT 0.0,
            alarm_hour INTEGER,
            alarm_minute INTEGER,
            color_value INTEGER NOT NULL,
            icon_code_point INTEGER NOT NULL,
            is_active INTEGER NOT NULL DEFAULT 1,
            order_index INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE challenge_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            challenge_id INTEGER NOT NULL,
            date_str TEXT NOT NULL,
            event_type TEXT NOT NULL,
            saved_amount REAL NOT NULL DEFAULT 0.0,
            duration_seconds INTEGER NOT NULL DEFAULT 0,
            memo TEXT,
            created_at TEXT NOT NULL
          )
        ''');

        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_challenge_logs_date ON challenge_logs(date_str);',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_challenge_logs_challenge ON challenge_logs(challenge_id);',
        );

        await _insertDefaultChallenges(db);
      },
      onOpen: (db) async {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_challenge_logs_date ON challenge_logs(date_str);',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_challenge_logs_challenge ON challenge_logs(challenge_id);',
        );
      },
    );
  }

  static final Map<String, List<Map<String, dynamic>>> _defaultSpecs = {
    'ko': [
      {
        'title': '야식 참기',
        'mode': ChallengeModel.modeCounter,
        'cost': 20000.0,
        'color': 0xFF10B981,
        'icon': 0xe43d, // fallback overridden in map via ChallengeIcons index
        'iconIdx': 3,
      },
      {
        'title': '금연',
        'mode': ChallengeModel.modeTimer,
        'cost': 4500.0,
        'color': 0xFF06B6D4,
        'iconIdx': 1,
      },
      {
        'title': '충동소비 참기',
        'mode': ChallengeModel.modeCounter,
        'cost': 15000.0,
        'color': 0xFF4F46E5,
        'iconIdx': 5,
      },
    ],
    'en': [
      {
        'title': 'Skip Late-Night Snack',
        'mode': ChallengeModel.modeCounter,
        'cost': 15.0,
        'color': 0xFF10B981,
        'iconIdx': 3,
      },
      {
        'title': 'Quit Smoking',
        'mode': ChallengeModel.modeTimer,
        'cost': 10.0,
        'color': 0xFF06B6D4,
        'iconIdx': 1,
      },
      {
        'title': 'Resist Impulse Buying',
        'mode': ChallengeModel.modeCounter,
        'cost': 20.0,
        'color': 0xFF4F46E5,
        'iconIdx': 5,
      },
    ],
    'ja': [
      {
        'title': '夜食を我慢',
        'mode': ChallengeModel.modeCounter,
        'cost': 1500.0,
        'color': 0xFF10B981,
        'iconIdx': 3,
      },
      {
        'title': '禁煙',
        'mode': ChallengeModel.modeTimer,
        'cost': 600.0,
        'color': 0xFF06B6D4,
        'iconIdx': 1,
      },
      {
        'title': '衝動買いを我慢',
        'mode': ChallengeModel.modeCounter,
        'cost': 2000.0,
        'color': 0xFF4F46E5,
        'iconIdx': 5,
      },
    ],
  };

  static Future<void> _insertDefaultChallenges(Database db) async {
    final lang = LocaleService.currentLocale.value.languageCode;
    final specs = _defaultSpecs[lang] ?? _defaultSpecs['ko']!;
    final now = DateTime.now();

    for (int i = 0; i < specs.length; i++) {
      final s = specs[i];
      final iconIdx = (s['iconIdx'] as int).clamp(0, ChallengeIcons.available.length - 1);
      final model = ChallengeModel(
        title: s['title'] as String,
        trackingMode: s['mode'] as String,
        startedAt: now,
        unitCost: (s['cost'] as num).toDouble(),
        colorValue: s['color'] as int,
        iconCodePoint: ChallengeIcons.available[iconIdx].codePoint,
        orderIndex: i,
        createdAt: now,
      );
      await db.insert('challenges', model.toMap());
    }
  }

  /// 기본 제공 챌린지 제목을 변경된 언어에 맞게 동기화
  static Future<void> syncDefaultChallengesLanguage(String targetLang) async {
    try {
      final db = await database;
      final challenges = await getAllChallenges();
      final knownTitles = [
        ['야식 참기', 'Skip Late-Night Snack', '夜食を我慢'],
        ['금연', 'Quit Smoking', '禁煙'],
        ['충동소비 참기', 'Resist Impulse Buying', '衝動買いを我慢'],
      ];
      final targetSpecs = _defaultSpecs[targetLang] ?? _defaultSpecs['ko']!;

      for (final c in challenges) {
        if (c.id == null) continue;
        for (int i = 0; i < knownTitles.length; i++) {
          if (knownTitles[i].contains(c.title)) {
            final newTitle = targetSpecs[i]['title'] as String;
            if (c.title != newTitle) {
              await db.update(
                'challenges',
                {'title': newTitle},
                where: 'id = ?',
                whereArgs: [c.id],
              );
            }
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('[DatabaseService] syncDefaultChallengesLanguage error: $e');
    }
  }

  // --- Challenges CRUD ---
  static Future<List<ChallengeModel>> getAllChallenges() async {
    final db = await database;
    final rows = await db.query(
      'challenges',
      where: 'is_active = ?',
      whereArgs: [1],
      orderBy: 'order_index ASC, id ASC',
    );
    return rows.map(ChallengeModel.fromMap).toList();
  }

  static Future<int> insertChallenge(ChallengeModel challenge) async {
    final db = await database;
    return await db.insert('challenges', challenge.toMap());
  }

  static Future<int> updateChallenge(ChallengeModel challenge) async {
    final db = await database;
    return await db.update(
      'challenges',
      challenge.toMap(),
      where: 'id = ?',
      whereArgs: [challenge.id],
    );
  }

  static Future<int> deleteChallenge(int id) async {
    final db = await database;
    return await db.transaction((txn) async {
      await txn.delete(
        'challenge_logs',
        where: 'challenge_id = ?',
        whereArgs: [id],
      );
      return await txn.delete(
        'challenges',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  static Future<void> updateChallengeOrders(List<ChallengeModel> list) async {
    final db = await database;
    final batch = db.batch();
    for (int i = 0; i < list.length; i++) {
      final c = list[i];
      if (c.id != null) {
        batch.update(
          'challenges',
          {'order_index': i},
          where: 'id = ?',
          whereArgs: [c.id],
        );
      }
    }
    await batch.commit(noResult: true);
  }

  // --- Domain Actions ---
  /// 유혹 방어 성공 기록 추가
  /// - counter형: saved_amount = unit_cost (1회 방어 절약액)
  /// - timer형: saved_amount = 0.0 (실시간 진행 금액과 이중 합산 방지)
  static Future<ChallengeLogModel> recordResisted(
    ChallengeModel challenge, {
    String? memo,
    DateTime? now,
  }) async {
    final db = await database;
    final ts = now ?? DateTime.now();
    final trimmedMemo = memo?.trim();
    final normalizedMemo =
        (trimmedMemo == null || trimmedMemo.isEmpty) ? null : trimmedMemo;
    final elapsed = challenge.isTimer
        ? ChallengeCalculator.elapsedSeconds(challenge, ts)
        : 0;
    final saved = challenge.isCounter ? challenge.unitCost : 0.0;

    final log = ChallengeLogModel(
      challengeId: challenge.id!,
      dateStr: ChallengeCalculator.formatDate(ts),
      eventType: ChallengeLogModel.typeResisted,
      savedAmount: saved,
      durationSeconds: elapsed,
      memo: normalizedMemo,
      createdAt: ts,
    );
    final id = await db.insert('challenge_logs', log.toMap());
    return log.copyWith(id: id);
  }

  /// 실패/리셋 트랜잭션:
  /// 1) timer형 직전 버틴 시간과 동결 절약액을 challenge_logs('relapsed')에 보존
  /// 2) best_duration_seconds는 최댓값으로 영구 보존/갱신
  /// 3) started_at을 현재 시각으로 재시작
  static Future<RelapseResetResult> recordRelapseAndReset(
    ChallengeModel challenge, {
    String? memo,
    DateTime? now,
  }) async {
    final db = await database;
    final ts = now ?? DateTime.now();
    final trimmedMemo = memo?.trim();
    final normalizedMemo =
        (trimmedMemo == null || trimmedMemo.isEmpty) ? null : trimmedMemo;

    final prevSeconds = challenge.isTimer
        ? ChallengeCalculator.elapsedSeconds(challenge, ts)
        : 0;
    final frozenSaved = challenge.isTimer
        ? ChallengeCalculator.currentTimerRunSaved(challenge, ts)
        : 0.0;
    final isNewBest =
        challenge.isTimer && prevSeconds > challenge.bestDurationSeconds;
    final newBest = challenge.isTimer
        ? math.max(challenge.bestDurationSeconds, prevSeconds)
        : challenge.bestDurationSeconds;

    return await db.transaction((txn) async {
      final log = ChallengeLogModel(
        challengeId: challenge.id!,
        dateStr: ChallengeCalculator.formatDate(ts),
        eventType: ChallengeLogModel.typeRelapsed,
        savedAmount: frozenSaved,
        durationSeconds: prevSeconds,
        memo: normalizedMemo,
        createdAt: ts,
      );
      final logId = await txn.insert('challenge_logs', log.toMap());

      final updated = challenge.copyWith(
        startedAt: challenge.isTimer ? ts : challenge.startedAt,
        bestDurationSeconds: newBest,
      );
      await txn.update(
        'challenges',
        {
          'started_at': updated.startedAt.toIso8601String(),
          'best_duration_seconds': updated.bestDurationSeconds,
        },
        where: 'id = ?',
        whereArgs: [challenge.id],
      );

      return RelapseResetResult(
        updatedChallenge: updated,
        relapseLog: log.copyWith(id: logId),
        isNewBestRecord: isNewBest,
      );
    });
  }

  // --- Logs Query ---
  static Future<List<ChallengeLogModel>> getAllLogs() async {
    final db = await database;
    final rows = await db.query(
      'challenge_logs',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(ChallengeLogModel.fromMap).toList();
  }

  static Future<List<ChallengeLogModel>> getLogsForChallenge(
    int challengeId,
  ) async {
    final db = await database;
    final rows = await db.query(
      'challenge_logs',
      where: 'challenge_id = ?',
      whereArgs: [challengeId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(ChallengeLogModel.fromMap).toList();
  }

  static Future<List<ChallengeLogModel>> getLogsForDate(String dateStr) async {
    final db = await database;
    final rows = await db.query(
      'challenge_logs',
      where: 'date_str = ?',
      whereArgs: [dateStr],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(ChallengeLogModel.fromMap).toList();
  }

  static Future<int> deleteLog(int logId) async {
    final db = await database;
    return await db.delete(
      'challenge_logs',
      where: 'id = ?',
      whereArgs: [logId],
    );
  }

  // --- 백업 & 복원 (스키마 엄격 검증으로 기존 DB 손상 원천 방지) ---
  static Future<String> exportBackupJson() async {
    final db = await database;
    final challenges = await db.query('challenges');
    final logs = await db.query('challenge_logs');
    return jsonEncode({
      'version': 1,
      'app': 'on_fast',
      'exported_at': DateTime.now().toIso8601String(),
      'challenges': challenges,
      'challenge_logs': logs,
    });
  }

  @visibleForTesting
  static Map<String, List<Map<String, dynamic>>>? parseAndValidateBackupJson(
    String jsonStr,
  ) {
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, dynamic>) return null;
      if (!decoded.containsKey('challenges') ||
          !decoded.containsKey('challenge_logs')) {
        return null;
      }

      final rawChallenges = decoded['challenges'];
      final rawLogs = decoded['challenge_logs'];
      if (rawChallenges is! List || rawLogs is! List) return null;

      final challenges = <Map<String, dynamic>>[];
      for (final item in rawChallenges) {
        if (item is! Map) return null;
        final map = Map<String, dynamic>.from(item);
        final title = map['title'];
        final mode = map['tracking_mode'];
        final startedAt = map['started_at'];
        if (title is! String || title.trim().isEmpty) return null;
        if (mode != null &&
            mode != ChallengeModel.modeTimer &&
            mode != ChallengeModel.modeCounter) {
          return null;
        }
        if (startedAt is! String || DateTime.tryParse(startedAt) == null) {
          return null;
        }
        challenges.add(map);
      }

      final logs = <Map<String, dynamic>>[];
      for (final item in rawLogs) {
        if (item is! Map) return null;
        final map = Map<String, dynamic>.from(item);
        final challengeId = map['challenge_id'];
        final dateStr = map['date_str'];
        final eventType = map['event_type'];
        if (challengeId is! int) return null;
        if (dateStr is! String || dateStr.trim().isEmpty) return null;
        if (eventType != ChallengeLogModel.typeResisted &&
            eventType != ChallengeLogModel.typeRelapsed) {
          return null;
        }
        logs.add(map);
      }

      return {
        'challenges': challenges,
        'challenge_logs': logs,
      };
    } catch (_) {
      return null;
    }
  }

  static Future<bool> importBackupJson(String jsonStr) async {
    try {
      final parsed = parseAndValidateBackupJson(jsonStr);
      if (parsed == null) {
        debugPrint('[DatabaseService] 백업 복원 중단: 유효하지 않은 스키마');
        return false;
      }

      final challenges = parsed['challenges']!;
      final logs = parsed['challenge_logs']!;

      final db = await database;
      await db.transaction((txn) async {
        await txn.delete('challenge_logs');
        await txn.delete('challenges');

        for (final row in challenges) {
          final map = Map<String, dynamic>.from(row);
          map['tracking_mode'] ??= ChallengeModel.modeTimer;
          map['best_duration_seconds'] ??= 0;
          map['unit_cost'] ??= 0.0;
          map['is_active'] ??= 1;
          map['order_index'] ??= 0;
          map['color_value'] ??= 0xFF10B981;
          map['icon_code_point'] ??= ChallengeIcons.available.first.codePoint;
          map['created_at'] ??= DateTime.now().toIso8601String();
          await txn.insert('challenges', map);
        }

        for (final row in logs) {
          final map = Map<String, dynamic>.from(row);
          map['saved_amount'] ??= 0.0;
          map['duration_seconds'] ??= 0;
          map['created_at'] ??= DateTime.now().toIso8601String();
          await txn.insert('challenge_logs', map);
        }
      });
      return true;
    } catch (e) {
      debugPrint('[DatabaseService] 백업 복원 실패: $e');
      return false;
    }
  }
}
