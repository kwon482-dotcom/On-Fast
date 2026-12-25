import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:on_fast/models/challenge_log_model.dart';
import 'package:on_fast/models/challenge_model.dart';
import 'package:on_fast/services/challenge_calculator.dart';
import 'package:on_fast/services/database_service.dart';
import 'package:on_fast/services/notification_service.dart';

void main() {
  group('Elapsed time & formatting', () {
    test('clamps negative clock skew to 0', () {
      final now = DateTime(2026, 12, 25, 12, 0, 0);
      final futureStart = now.add(const Duration(hours: 2));
      final challenge = ChallengeModel(
        id: 1,
        title: '금연',
        trackingMode: ChallengeModel.modeTimer,
        startedAt: futureStart,
      );
      expect(ChallengeCalculator.elapsedSeconds(challenge, now), 0);
    });

    test('formats duration across ko, ja, en', () {
      const sec = (12 * 86400) + (4 * 3600) + (32 * 60) + 10;
      expect(ChallengeCalculator.formatDuration(sec, 'ko'), '12일 04:32:10');
      expect(ChallengeCalculator.formatDuration(sec, 'ja'), '12日 04:32:10');
      expect(ChallengeCalculator.formatDuration(sec, 'en'), '12d 04:32:10');
      expect(ChallengeCalculator.formatDuration(3661, 'ko'), '01:01:01');
    });
  });

  group('Milestone progress', () {
    test('standard abstinence milestones (1d -> 3d -> 7d -> 30d -> 100d)', () {
      final m1 = ChallengeCalculator.computeTimerMilestone(
        12 * 3600,
        isFasting: false,
        lang: 'ko',
      );
      expect(m1.nextLabel, '1일');
      expect(m1.progress, closeTo(0.5, 0.001));
      expect(m1.achievedStageCount, 0);

      final m2 = ChallengeCalculator.computeTimerMilestone(
        2 * 86400,
        isFasting: false,
        lang: 'ko',
      );
      expect(m2.currentLabel, '1일');
      expect(m2.nextLabel, '3일');
      expect(m2.progress, closeTo(0.5, 0.001));
      expect(m2.achievedStageCount, 1);

      final m3 = ChallengeCalculator.computeTimerMilestone(
        30 * 86400,
        isFasting: false,
        lang: 'en',
      );
      expect(m3.nextLabel, '60d');
    });

    test('16:8 fasting uses hourly milestones', () {
      expect(ChallengeCalculator.isFastingChallenge('16:8 간헐적 단식'), isTrue);
      expect(ChallengeCalculator.isFastingChallenge('금연'), isFalse);

      final m = ChallengeCalculator.computeTimerMilestone(
        14 * 3600,
        isFasting: true,
        lang: 'ko',
      );
      expect(m.currentLabel, '12시간');
      expect(m.nextLabel, '16시간');
      expect(m.progress, closeTo(0.5, 0.001));
    });

    test('counter milestones compute properly', () {
      final m = ChallengeCalculator.computeCounterMilestone(4, lang: 'ko');
      expect(m.currentLabel, '3회');
      expect(m.nextLabel, '5회');
      expect(m.progress, closeTo(0.5, 0.001));
      expect(m.remainingValue, 1);
    });
  });

  group('Savings calculation & best record preservation', () {
    test('timer savings combine live run and frozen relapse logs without double counting', () {
      final now = DateTime(2026, 12, 25, 12, 0, 0);
      final timer = ChallengeModel(
        id: 1,
        title: '금연',
        trackingMode: ChallengeModel.modeTimer,
        startedAt: now.subtract(const Duration(days: 12)),
        bestDurationSeconds: 10 * 86400,
        unitCost: 4500.0,
      );
      final logs = [
        // 이전 연속 기록 종료 시 동결된 절약액 (10일 * 4500 = 45000)
        ChallengeLogModel(
          id: 1,
          challengeId: 1,
          dateStr: '2026-12-13',
          eventType: ChallengeLogModel.typeRelapsed,
          savedAmount: 45000.0,
          durationSeconds: 10 * 86400,
          memo: '회식·모임',
        ),
        // timer형 resisted 로그는 savedAmount=0.0 (이중 합산 방지)
        ChallengeLogModel(
          id: 2,
          challengeId: 1,
          dateStr: '2026-12-20',
          eventType: ChallengeLogModel.typeResisted,
          savedAmount: 0.0,
          durationSeconds: 7 * 86400,
        ),
      ];

      final saved = ChallengeCalculator.totalSavedForChallenge(timer, logs, now);
      // 12일 * 4500 = 54000 + 45000 = 99000
      expect(saved, closeTo(99000.0, 0.01));
      expect(ChallengeCalculator.formatCurrency(54000, 'KRW'), '₩54,000');
      expect(ChallengeCalculator.formatCurrency(12500, 'JPY'), '¥12,500');
      expect(ChallengeCalculator.formatCurrency(45.5, 'USD'), '\$45.50');
      expect(ChallengeCalculator.formatCurrency(45.0, 'USD'), '\$45');

      // 현재 연속 12일이 기존 best 10일보다 길면 유효 최고 기록은 12일
      expect(
        ChallengeCalculator.effectiveBestSeconds(timer, now),
        12 * 86400,
      );
    });

    test('counter savings sum resisted logs only', () {
      final now = DateTime(2026, 12, 25);
      final counter = ChallengeModel(
        id: 2,
        title: '야식 참기',
        trackingMode: ChallengeModel.modeCounter,
        unitCost: 20000.0,
      );
      final logs = [
        ChallengeLogModel(
          challengeId: 2,
          dateStr: '2026-12-24',
          eventType: ChallengeLogModel.typeResisted,
          savedAmount: 20000.0,
        ),
        ChallengeLogModel(
          challengeId: 2,
          dateStr: '2026-12-25',
          eventType: ChallengeLogModel.typeResisted,
          savedAmount: 20000.0,
        ),
        ChallengeLogModel(
          challengeId: 2,
          dateStr: '2026-12-23',
          eventType: ChallengeLogModel.typeRelapsed,
          savedAmount: 5000.0,
          memo: '새벽 배고픔',
        ),
      ];
      expect(
        ChallengeCalculator.totalSavedForChallenge(counter, logs, now),
        closeTo(40000.0, 0.01),
      );
    });

    test('topRelapseCauses ranks top 3 memos', () {
      final logs = [
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-01', eventType: 'relapsed', memo: '스트레스'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-02', eventType: 'relapsed', memo: '스트레스'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-03', eventType: 'relapsed', memo: '스트레스'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-04', eventType: 'relapsed', memo: '회식·모임'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-05', eventType: 'relapsed', memo: '회식·모임'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-06', eventType: 'relapsed', memo: '새벽 배고픔'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-07', eventType: 'relapsed', memo: '심심함'),
        ChallengeLogModel(challengeId: 1, dateStr: '2026-12-08', eventType: 'resisted', memo: '스트레스'),
      ];
      final top = ChallengeCalculator.topRelapseCauses(logs, limit: 3);
      expect(top.length, 3);
      expect(top[0].cause, '스트레스');
      expect(top[0].count, 3);
      expect(top[1].cause, '회식·모임');
      expect(top[1].count, 2);
      expect(top[2].cause, '새벽 배고픔');
      expect(top[2].count, 1);
    });
  });

  group('Day heatmap & 3-day sprint streaks', () {
    test('marks clean days and excludes relapsed days from streak', () {
      final now = DateTime(2026, 12, 25, 18, 0);
      final timer = ChallengeModel(
        id: 1,
        title: '금연',
        trackingMode: ChallengeModel.modeTimer,
        startedAt: DateTime(2026, 12, 22, 10, 0),
      );
      final logs = [
        ChallengeLogModel(
          challengeId: 1,
          dateStr: '2026-12-23',
          eventType: ChallengeLogModel.typeRelapsed,
          memo: '스트레스',
        ),
      ];
      final map = ChallengeCalculator.computeDayStatusMap([timer], logs, now);
      expect(map['2026-12-22']?.isCleanSuccessDay, isTrue);
      expect(map['2026-12-23']?.hasRelapse, isTrue);
      expect(map['2026-12-24']?.isCleanSuccessDay, isTrue);
      expect(map['2026-12-25']?.isCleanSuccessDay, isTrue);

      final streak = ChallengeCalculator.computeStreakSummary(map, now);
      expect(streak.currentStreak, 2);
      expect(streak.bestStreak, 2);
    });
  });

  group('Backup JSON validation', () {
    test('accepts valid schema', () {
      final valid = jsonEncode({
        'version': 1,
        'challenges': [
          {
            'id': 1,
            'title': '금연',
            'tracking_mode': 'timer',
            'started_at': '2026-12-01T09:00:00.000',
            'best_duration_seconds': 86400,
            'unit_cost': 4500.0,
          },
        ],
        'challenge_logs': [
          {
            'id': 1,
            'challenge_id': 1,
            'date_str': '2026-12-05',
            'event_type': 'resisted',
            'saved_amount': 0.0,
          },
        ],
      });
      final parsed = DatabaseService.parseAndValidateBackupJson(valid);
      expect(parsed, isNotNull);
      expect(parsed!['challenges']!.length, 1);
      expect(parsed['challenge_logs']!.length, 1);
    });

    test('rejects corrupted or invalid backups', () {
      expect(DatabaseService.parseAndValidateBackupJson('{not json'), isNull);
      expect(DatabaseService.parseAndValidateBackupJson('{}'), isNull);
      expect(
        DatabaseService.parseAndValidateBackupJson(
          jsonEncode({
            'challenges': [
              {
                'title': '',
                'tracking_mode': 'timer',
                'started_at': '2026-12-01T09:00:00.000',
              },
            ],
            'challenge_logs': [],
          }),
        ),
        isNull,
      );
      expect(
        DatabaseService.parseAndValidateBackupJson(
          jsonEncode({
            'challenges': [
              {
                'title': '금연',
                'tracking_mode': 'countdown',
                'started_at': '2026-12-01T09:00:00.000',
              },
            ],
            'challenge_logs': [],
          }),
        ),
        isNull,
      );
      expect(
        DatabaseService.parseAndValidateBackupJson(
          jsonEncode({
            'challenges': [],
            'challenge_logs': [
              {
                'challenge_id': 1,
                'date_str': '2026-12-01',
                'event_type': 'unknown',
              },
            ],
          }),
        ),
        isNull,
      );
    });
  });

  group('Notification scheduling rollover', () {
    test('rolls past time to next day or next week', () {
      final now = DateTime(2026, 12, 25, 22, 0);
      final challenge = ChallengeModel(
        id: 7,
        title: '야식 참기',
        alarmHour: 21,
        alarmMinute: 30,
      );
      final plans = NotificationService.buildChallengeAlarmPlans(
        now: now,
        challenge: challenge,
      );
      expect(plans.length, 1);
      expect(plans.first.scheduledDate, DateTime(2026, 12, 26, 21, 30));

      final weekly = NotificationService.buildWeeklyReminderPlans(
        now: now,
        hour: 21,
        minute: 0,
      );
      expect(weekly.length, 7);
      expect(weekly.first.scheduledDate, DateTime(2027, 1, 1, 21, 0));
    });
  });
}
