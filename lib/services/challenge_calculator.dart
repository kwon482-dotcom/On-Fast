import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../models/challenge_log_model.dart';
import '../models/challenge_model.dart';
import '../models/day_status_model.dart';

class MilestoneProgress {
  final double progress; // 0.0 ~ 1.0 within current milestone stage
  final String currentLabel;
  final String nextLabel;
  final int nextTargetValue; // seconds for timer, count for counter
  final int remainingValue; // seconds for timer, count for counter
  final int achievedStageCount;

  const MilestoneProgress({
    required this.progress,
    required this.currentLabel,
    required this.nextLabel,
    required this.nextTargetValue,
    required this.remainingValue,
    required this.achievedStageCount,
  });
}

class MilestoneBadgeInfo {
  final String label;
  final int targetValue;
  final bool achieved;

  const MilestoneBadgeInfo({
    required this.label,
    required this.targetValue,
    required this.achieved,
  });
}

class RelapseCauseStat {
  final String cause;
  final int count;

  const RelapseCauseStat({required this.cause, required this.count});
}

class StreakSummary {
  final int currentStreak;
  final int bestStreak;

  const StreakSummary({required this.currentStreak, required this.bestStreak});
}

class ChallengeCalculator {
  static const int secondsPerHour = 3600;
  static const int secondsPerDay = 86400;

  static const List<int> standardMilestoneDays = [
    1,
    3,
    7,
    14,
    30,
    60,
    100,
    180,
    365,
  ];

  static const List<int> fastingMilestoneHours = [
    4,
    8,
    12,
    16,
    18,
    20,
    24,
    36,
    48,
    72,
  ];

  static const List<int> counterMilestoneTargets = [
    1,
    3,
    5,
    10,
    20,
    30,
    50,
    100,
    200,
    365,
  ];

  /// YYYY-MM-DD 포맷 헬퍼
  static String formatDate(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}-'
        '${dt.month.toString().padLeft(2, '0')}-'
        '${dt.day.toString().padLeft(2, '0')}';
  }

  /// 시작 시각 대비 현재 경과 초 (기기 시계 역전 등 음수 방지)
  static int elapsedSeconds(ChallengeModel challenge, DateTime now) {
    final diff = now.difference(challenge.startedAt).inSeconds;
    return diff < 0 ? 0 : diff;
  }

  /// 현재 연속 기록을 반영한 유효 최고 기록(초)
  static int effectiveBestSeconds(ChallengeModel challenge, DateTime now) {
    if (!challenge.isTimer) return challenge.bestDurationSeconds;
    return math.max(challenge.bestDurationSeconds, elapsedSeconds(challenge, now));
  }

  /// 단식형 챌린지 여부 판별 (DB 변경 없이 시간 단위 마일스톤 자동 적용)
  static bool isFastingChallenge(String title) {
    final lower = title.toLowerCase();
    return lower.contains('16:8') ||
        lower.contains('18:6') ||
        lower.contains('20:4') ||
        lower.contains('단식') ||
        lower.contains('fast') ||
        lower.contains('断食');
  }

  /// 실시간 카운트업 표시 문자열 (예: `12일 04:32:10` / `04:32:10`)
  static String formatDuration(int totalSeconds, String lang) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final days = safe ~/ secondsPerDay;
    final hours = (safe % secondsPerDay) ~/ secondsPerHour;
    final minutes = (safe % secondsPerHour) ~/ 60;
    final seconds = safe % 60;

    final hms = '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';

    if (days <= 0) return hms;
    final dayUnit = _dayUnit(lang);
    return '$days$dayUnit $hms';
  }

  /// 요약 배지용 컴팩트 경과 시간 (예: `12일 4시간`, `4시간 32분`, `32분`)
  static String formatCompactDuration(int totalSeconds, String lang) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final days = safe ~/ secondsPerDay;
    final hours = (safe % secondsPerDay) ~/ secondsPerHour;
    final minutes = (safe % secondsPerHour) ~/ 60;

    final dUnit = _dayUnit(lang);
    final hUnit = _hourUnit(lang);
    final mUnit = _minuteUnit(lang);

    if (days > 0) {
      if (hours > 0) return '$days$dUnit $hours$hUnit';
      return '$days$dUnit';
    }
    if (hours > 0) {
      if (minutes > 0) return '$hours$hUnit $minutes$mUnit';
      return '$hours$hUnit';
    }
    if (minutes > 0) return '$minutes$mUnit';
    return '$safe${_secondUnit(lang)}';
  }

  static String _dayUnit(String lang) => switch (lang) {
        'ja' => '日',
        'en' => 'd',
        _ => '일',
      };

  static String _hourUnit(String lang) => switch (lang) {
        'ja' => '時間',
        'en' => 'h',
        _ => '시간',
      };

  static String _minuteUnit(String lang) => switch (lang) {
        'ja' => '分',
        'en' => 'm',
        _ => '분',
      };

  static String _secondUnit(String lang) => switch (lang) {
        'ja' => '秒',
        'en' => 's',
        _ => '초',
      };

  static String _countUnit(String lang) => switch (lang) {
        'ja' => '回',
        'en' => 'x',
        _ => '회',
      };

  static String _labelForSeconds(int sec, String lang) {
    if (sec >= secondsPerDay && sec % secondsPerDay == 0) {
      return '${sec ~/ secondsPerDay}${_dayUnit(lang)}';
    }
    return '${sec ~/ secondsPerHour}${_hourUnit(lang)}';
  }

  /// 타이머형 마일스톤 진행률 계산
  static MilestoneProgress computeTimerMilestone(
    int elapsedSec, {
    required bool isFasting,
    required String lang,
  }) {
    final safe = elapsedSec < 0 ? 0 : elapsedSec;
    final stagesSec = <int>[
      if (isFasting) ...fastingMilestoneHours.map((h) => h * secondsPerHour),
      ...standardMilestoneDays
          .map((d) => d * secondsPerDay)
          .where((s) => !isFasting || s > fastingMilestoneHours.last * secondsPerHour),
    ];

    int prevTarget = 0;
    for (int i = 0; i < stagesSec.length; i++) {
      final target = stagesSec[i];
      if (safe < target) {
        final span = target - prevTarget;
        final progress =
            span > 0 ? ((safe - prevTarget) / span).clamp(0.0, 1.0) : 0.0;
        return MilestoneProgress(
          progress: progress,
          currentLabel: prevTarget == 0 ? '0' : _labelForSeconds(prevTarget, lang),
          nextLabel: _labelForSeconds(target, lang),
          nextTargetValue: target,
          remainingValue: target - safe,
          achievedStageCount: i,
        );
      }
      prevTarget = target;
    }

    // 365일 이상: 연 단위 무한 확장
    final yearSec = 365 * secondsPerDay;
    final completedYears = safe ~/ yearSec;
    final prevYearSec = completedYears * yearSec;
    final nextYearSec = (completedYears + 1) * yearSec;
    final progress = ((safe - prevYearSec) / yearSec).clamp(0.0, 1.0);
    return MilestoneProgress(
      progress: progress,
      currentLabel: _labelForSeconds(prevYearSec, lang),
      nextLabel: _labelForSeconds(nextYearSec, lang),
      nextTargetValue: nextYearSec,
      remainingValue: nextYearSec - safe,
      achievedStageCount: stagesSec.length + (completedYears - 1),
    );
  }

  /// 상세 화면 마일스톤 배지 목록
  static List<MilestoneBadgeInfo> buildTimerBadges(
    int bestOrCurrentSeconds, {
    required bool isFasting,
    required String lang,
  }) {
    final stagesSec = isFasting
        ? [
            4 * secondsPerHour,
            8 * secondsPerHour,
            12 * secondsPerHour,
            16 * secondsPerHour,
            20 * secondsPerHour,
            24 * secondsPerHour,
            48 * secondsPerHour,
            72 * secondsPerHour,
            7 * secondsPerDay,
            30 * secondsPerDay,
          ]
        : standardMilestoneDays.map((d) => d * secondsPerDay).toList();

    return stagesSec
        .map(
          (sec) => MilestoneBadgeInfo(
            label: _labelForSeconds(sec, lang),
            targetValue: sec,
            achieved: bestOrCurrentSeconds >= sec,
          ),
        )
        .toList();
  }

  /// 횟수 방어형(counter) 마일스톤 진행률 계산
  static MilestoneProgress computeCounterMilestone(
    int resistCount, {
    required String lang,
  }) {
    final safe = resistCount < 0 ? 0 : resistCount;
    final unit = _countUnit(lang);
    int prevTarget = 0;

    for (int i = 0; i < counterMilestoneTargets.length; i++) {
      final target = counterMilestoneTargets[i];
      if (safe < target) {
        final span = target - prevTarget;
        final progress =
            span > 0 ? ((safe - prevTarget) / span).clamp(0.0, 1.0) : 0.0;
        return MilestoneProgress(
          progress: progress,
          currentLabel: prevTarget == 0 ? '0' : '$prevTarget$unit',
          nextLabel: '$target$unit',
          nextTargetValue: target,
          remainingValue: target - safe,
          achievedStageCount: i,
        );
      }
      prevTarget = target;
    }

    final nextTarget = ((safe ~/ 100) + 1) * 100;
    final base = nextTarget - 100;
    final progress = ((safe - base) / 100.0).clamp(0.0, 1.0);
    return MilestoneProgress(
      progress: progress,
      currentLabel: '$base$unit',
      nextLabel: '$nextTarget$unit',
      nextTargetValue: nextTarget,
      remainingValue: nextTarget - safe,
      achievedStageCount: counterMilestoneTargets.length + ((safe - 365) ~/ 100),
    );
  }

  static List<MilestoneBadgeInfo> buildCounterBadges(
    int resistCount, {
    required String lang,
  }) {
    final unit = _countUnit(lang);
    return counterMilestoneTargets
        .map(
          (target) => MilestoneBadgeInfo(
            label: '$target$unit',
            targetValue: target,
            achieved: resistCount >= target,
          ),
        )
        .toList();
  }

  /// 현재 진행 중인 타이머 연속 기록의 실시간 누적 절약액
  static double currentTimerRunSaved(ChallengeModel challenge, DateTime now) {
    if (!challenge.isTimer || challenge.unitCost <= 0) return 0.0;
    final sec = elapsedSeconds(challenge, now);
    return (sec / secondsPerDay) * challenge.unitCost;
  }

  /// 챌린지별 총 누적 절약 금액 (이중 합산 원천 방지)
  /// - timer형: 현재 진행 중인 연속 기록 실시간 절약액 + 과거 relapsed 로그에 동결된 절약액 합계
  ///   (resisted 로그는 timer형에서 saved_amount=0.0으로 저장됨)
  /// - counter형: resisted 로그의 saved_amount 합계
  static double totalSavedForChallenge(
    ChallengeModel challenge,
    List<ChallengeLogModel> challengeLogs,
    DateTime now,
  ) {
    double logSum = 0.0;
    for (final log in challengeLogs) {
      if (challenge.isTimer) {
        logSum += log.savedAmount;
      } else if (log.isResisted) {
        logSum += log.savedAmount;
      }
    }
    return challenge.isTimer
        ? currentTimerRunSaved(challenge, now) + logSum
        : logSum;
  }

  /// 전체 챌린지 합산 절약 금액
  static double totalSavedAll(
    List<ChallengeModel> challenges,
    List<ChallengeLogModel> allLogs,
    DateTime now,
  ) {
    final logsByChallenge = <int, List<ChallengeLogModel>>{};
    for (final log in allLogs) {
      logsByChallenge.putIfAbsent(log.challengeId, () => []).add(log);
    }
    double total = 0.0;
    for (final c in challenges) {
      final cid = c.id;
      final logs = cid != null ? (logsByChallenge[cid] ?? const []) : const <ChallengeLogModel>[];
      total += totalSavedForChallenge(c, logs, now);
    }
    return total;
  }

  /// 과거 로그에 저장된 고정 절약 금액 합계 (Android 홈 위젯 전달용)
  static double baseLoggedSavedForChallenge(
    ChallengeModel challenge,
    List<ChallengeLogModel> challengeLogs,
  ) {
    double sum = 0.0;
    for (final log in challengeLogs) {
      if (challenge.isTimer) {
        sum += log.savedAmount;
      } else if (log.isResisted) {
        sum += log.savedAmount;
      }
    }
    return sum;
  }

  /// 통화 포맷 (KRW, JPY, USD)
  static String formatCurrency(double amount, String currencyCode) {
    final safe = amount < 0 ? 0.0 : amount;
    switch (currencyCode.toUpperCase()) {
      case 'JPY':
        final v = safe.floor();
        return '¥${NumberFormat('#,##0', 'en_US').format(v)}';
      case 'USD':
        if (safe == safe.floorToDouble()) {
          return '\$${NumberFormat('#,##0', 'en_US').format(safe.toInt())}';
        }
        return '\$${NumberFormat('#,##0.00', 'en_US').format(safe)}';
      case 'KRW':
      default:
        final v = safe.floor();
        return '₩${NumberFormat('#,##0', 'en_US').format(v)}';
    }
  }

  static String currencySymbol(String currencyCode) {
    switch (currencyCode.toUpperCase()) {
      case 'JPY':
        return '¥';
      case 'USD':
        return '\$';
      case 'KRW':
      default:
        return '₩';
    }
  }

  /// 실패 회고 원인 TOP N 집계
  static List<RelapseCauseStat> topRelapseCauses(
    List<ChallengeLogModel> logs, {
    int limit = 3,
  }) {
    final counts = <String, int>{};
    for (final log in logs) {
      if (!log.isRelapsed) continue;
      final memo = log.memo?.trim();
      if (memo == null || memo.isEmpty) continue;
      counts[memo] = (counts[memo] ?? 0) + 1;
    }
    final list = counts.entries
        .map((e) => RelapseCauseStat(cause: e.key, count: e.value))
        .toList();
    list.sort((a, b) {
      final cmp = b.count.compareTo(a.count);
      return cmp != 0 ? cmp : a.cause.compareTo(b.cause);
    });
    return list.take(limit).toList();
  }

  /// 달력 잔디(히트맵)용 날짜별 상태 맵 계산
  /// - challenge_logs의 resisted/relapsed 기록
  /// - 활성 timer 챌린지의 현재 연속 유지 구간 (started_at ~ today)
  static Map<String, DayStatusModel> computeDayStatusMap(
    List<ChallengeModel> challenges,
    List<ChallengeLogModel> logs,
    DateTime now,
  ) {
    final map = <String, DayStatusModel>{};
    final relapsedChallengeDates = <String>{};

    for (final log in logs) {
      final existing = map[log.dateStr] ?? DayStatusModel(dateStr: log.dateStr);
      if (log.isResisted) {
        map[log.dateStr] = existing.copyWith(
          resistedCount: existing.resistedCount + 1,
          savedAmount: existing.savedAmount + log.savedAmount,
        );
      } else {
        relapsedChallengeDates.add('${log.challengeId}|${log.dateStr}');
        map[log.dateStr] = existing.copyWith(
          relapsedCount: existing.relapsedCount + 1,
          savedAmount: existing.savedAmount + log.savedAmount,
        );
      }
    }

    final today = DateTime(now.year, now.month, now.day);
    for (final c in challenges) {
      if (!c.isTimer || !c.isActive) continue;
      final elapsed = elapsedSeconds(c, now);
      if (elapsed < 60 && c.startedAt.isAfter(now)) continue;
      var cursor = DateTime(c.startedAt.year, c.startedAt.month, c.startedAt.day);
      // 최대 366일 범위로 제한하여 과도한 루프 방지
      final minCursor = DateTime(today.year, today.month, today.day - 365);
      if (cursor.isBefore(minCursor)) cursor = minCursor;

      while (!cursor.isAfter(today)) {
        final dStr = formatDate(cursor);
        final key = '${c.id}|$dStr';
        if (!relapsedChallengeDates.contains(key)) {
          final existing = map[dStr] ?? DayStatusModel(dateStr: dStr);
          map[dStr] = existing.copyWith(hasCleanTimerDay: true);
        }
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
    }

    return map;
  }

  /// 3일 스프린트 전광판 및 인앱 리뷰용 연속 일수 계산
  static StreakSummary computeStreakSummary(
    Map<String, DayStatusModel> dayMap,
    DateTime now,
  ) {
    final successDates = dayMap.values
        .where((d) => d.hasSuccess && !d.hasRelapse)
        .map((d) => d.dateStr)
        .toSet();

    if (successDates.isEmpty) {
      return const StreakSummary(currentStreak: 0, bestStreak: 0);
    }

    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final todayStr = formatDate(today);
    final yesterdayStr = formatDate(yesterday);

    int currentStreak = 0;
    if (successDates.contains(todayStr) || successDates.contains(yesterdayStr)) {
      var cursor = successDates.contains(todayStr) ? today : yesterday;
      while (successDates.contains(formatDate(cursor))) {
        currentStreak++;
        cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
      }
    }

    final sortedDates = successDates.toList()..sort();
    int bestStreak = 0;
    int run = 0;
    DateTime? prev;
    for (final dStr in sortedDates) {
      final parts = dStr.split('-');
      if (parts.length != 3) continue;
      final d = DateTime.utc(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      if (prev == null) {
        run = 1;
      } else {
        final diff = d.difference(prev).inDays;
        run = diff == 1 ? run + 1 : 1;
      }
      if (run > bestStreak) bestStreak = run;
      prev = d;
    }

    return StreakSummary(
      currentStreak: currentStreak,
      bestStreak: math.max(bestStreak, currentStreak),
    );
  }
}
