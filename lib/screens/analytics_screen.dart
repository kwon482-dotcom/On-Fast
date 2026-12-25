import 'package:flutter/material.dart';

import '../models/challenge_log_model.dart';
import '../models/challenge_model.dart';
import '../models/day_status_model.dart';
import '../services/app_settings.dart';
import '../services/challenge_calculator.dart';
import '../services/database_service.dart';
import '../services/locale_service.dart';
import '../services/review_service.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with WidgetsBindingObserver {
  List<ChallengeModel> _challenges = [];
  List<ChallengeLogModel> _logs = [];
  Map<String, DayStatusModel> _dayMap = {};
  List<RelapseCauseStat> _topCauses = [];
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  StreakSummary _streak = const StreakSummary(currentStreak: 0, bestStreak: 0);
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppSettings.dataVersion.addListener(_loadData);
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppSettings.dataVersion.removeListener(_loadData);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadData();
  }

  Future<void> _loadData() async {
    try {
      final now = DateTime.now();
      final challenges = await DatabaseService.getAllChallenges();
      final logs = await DatabaseService.getAllLogs();
      final dayMap = ChallengeCalculator.computeDayStatusMap(
        challenges,
        logs,
        now,
      );
      final streak = ChallengeCalculator.computeStreakSummary(dayMap, now);
      final topCauses = ChallengeCalculator.topRelapseCauses(logs, limit: 3);

      if (mounted) {
        setState(() {
          _challenges = challenges;
          _logs = logs;
          _dayMap = dayMap;
          _streak = streak;
          _topCauses = topCauses;
          _isLoading = false;
        });

        final totalResisted = logs.where((l) => l.isResisted).length;
        if (streak.bestStreak >= 3) {
          ReviewService.maybeRequestReview(
            maxStreakDays: streak.bestStreak,
            totalResistedCount: totalResisted,
          );
        }
      }
    } catch (e) {
      debugPrint('[AnalyticsScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showDayLogs(String dateStr) {
    final dayLogs = _logs.where((l) => l.dateStr == dateStr).toList();
    final currency = AppSettings.currencyCode.value;
    final lang = LocaleService.currentLocale.value.languageCode;
    final dayStatus = _dayMap[dateStr];
    final challengeNames = {
      for (final c in _challenges)
        if (c.id != null) c.id!: c.title,
    };

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateStr,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (dayStatus != null && dayStatus.savedAmount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    LocaleService.tr('day_detail_saved', {
                      'amount': ChallengeCalculator.formatCurrency(
                        dayStatus.savedAmount,
                        currency,
                      ),
                    }),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (dayLogs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      LocaleService.tr('day_detail_empty'),
                      style: const TextStyle(fontSize: 13),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: dayLogs.length,
                      itemBuilder: (_, idx) {
                        final log = dayLogs[idx];
                        final name = challengeNames[log.challengeId] ?? '#';
                        final isRelapse = log.isRelapsed;
                        final color = isRelapse
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: Icon(
                            isRelapse
                                ? Icons.refresh_rounded
                                : Icons.shield_rounded,
                            color: color,
                            size: 20,
                          ),
                          title: Text(
                            '$name · ${isRelapse ? LocaleService.tr('detail_event_relapsed') : LocaleService.tr('detail_event_resisted')}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            [
                              if (log.durationSeconds > 0)
                                ChallengeCalculator.formatCompactDuration(
                                  log.durationSeconds,
                                  lang,
                                ),
                              if (log.savedAmount > 0)
                                ChallengeCalculator.formatCurrency(
                                  log.savedAmount,
                                  currency,
                                ),
                              if (log.memo != null && log.memo!.isNotEmpty)
                                '"${log.memo}"',
                            ].join(' · '),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currency = AppSettings.currencyCode.value;
    final now = DateTime.now();

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final totalSaved = ChallengeCalculator.totalSavedAll(
      _challenges,
      _logs,
      now,
    );
    final totalResisted = _logs.where((l) => l.isResisted).length;
    final completedSprints = _streak.bestStreak ~/ 3;
    final todayStr = ChallengeCalculator.formatDate(now);
    final todaySuccess = _dayMap[todayStr]?.isCleanSuccessDay ?? false;
    final currentSprintDay = (_streak.currentStreak > 0 &&
            _streak.currentStreak % 3 == 0)
        ? (todaySuccess ? 3 : 0)
        : (_streak.currentStreak % 3);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        title: Text(LocaleService.tr('analytics_title')),
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
          children: [
            _buildSummaryRow(totalSaved, totalResisted, currency, isDark),
            const SizedBox(height: 10),
            _buildRetroSprintBoard(completedSprints, currentSprintDay),
            const SizedBox(height: 10),
            if (completedSprints > 0) ...[
              _buildSprintHistory(completedSprints, isDark),
              const SizedBox(height: 10),
            ],
            _buildMonthlyHeatmap(isDark),
            const SizedBox(height: 10),
            _buildTopCausesCard(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(
    double totalSaved,
    int totalResisted,
    String currency,
    bool isDark,
  ) {
    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            icon: Icons.savings_rounded,
            color: const Color(0xFF10B981),
            label: LocaleService.tr('summary_saved'),
            value: ChallengeCalculator.formatCurrency(totalSaved, currency),
            isDark: isDark,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryCard(
            icon: Icons.shield_rounded,
            color: const Color(0xFF06B6D4),
            label: LocaleService.tr('summary_resisted'),
            value: LocaleService.tr(
              'home_count_suffix',
              {'count': '$totalResisted'},
            ),
            isDark: isDark,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryCard(
            icon: Icons.local_fire_department_rounded,
            color: const Color(0xFFF97316),
            label: LocaleService.tr('summary_best_streak'),
            value: LocaleService.tr(
              'days_unit',
              {'days': '${_streak.bestStreak}'},
            ),
            isDark: isDark,
          ),
        ),
      ],
    );
  }

  Widget _buildRetroSprintBoard(int completedSprints, int currentDay) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Color(0xFF34D399), size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  LocaleService.tr('jaksim_title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '$currentDay / 3',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(3, (idx) {
              final lit = idx < currentDay;
              return Expanded(
                child: Container(
                  height: 22,
                  margin: EdgeInsets.only(right: idx < 2 ? 8 : 0),
                  decoration: BoxDecoration(
                    color: lit
                        ? const Color(0xFF10B981)
                        : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(7),
                    boxShadow: lit
                        ? [
                            BoxShadow(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.45),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      'DAY ${idx + 1}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: lit ? Colors.white : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          Text(
            LocaleService.tr(
              'jaksim_desc',
              {'count': '$completedSprints'},
            ),
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSprintHistory(int completedSprints, bool isDark) {
    final displayCount = completedSprints > 12 ? 12 : completedSprints;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleService.tr('sprint_history_title'),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(displayCount, (idx) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.24 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '🔥 ${LocaleService.tr('sprint_badge', {'num': '${idx + 1}'})}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF10B981),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlyHeatmap(bool isDark) {
    final firstDay = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final daysInMonth =
        DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1;
    final weekdays = [
      'weekday_mon',
      'weekday_tue',
      'weekday_wed',
      'weekday_thu',
      'weekday_fri',
      'weekday_sat',
      'weekday_sun',
    ];
    final todayStr = ChallengeCalculator.formatDate(DateTime.now());
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  LocaleService.tr('heatmap_title'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
                onPressed: () {
                  setState(() {
                    _selectedMonth = DateTime(
                      _selectedMonth.year,
                      _selectedMonth.month - 1,
                    );
                  });
                },
              ),
              Text(
                LocaleService.tr('month_format', {
                  'year': '${_selectedMonth.year}',
                  'month': '${_selectedMonth.month}',
                }),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
                onPressed: () {
                  setState(() {
                    _selectedMonth = DateTime(
                      _selectedMonth.year,
                      _selectedMonth.month + 1,
                    );
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: weekdays
                .map(
                  (k) => Expanded(
                    child: Center(
                      child: Text(
                        LocaleService.tr(k),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemCount: leadingBlanks + daysInMonth,
            itemBuilder: (context, idx) {
              if (idx < leadingBlanks) return const SizedBox.shrink();
              final day = idx - leadingBlanks + 1;
              final dStr = ChallengeCalculator.formatDate(
                DateTime(_selectedMonth.year, _selectedMonth.month, day),
              );
              final status = _dayMap[dStr];
              final isToday = dStr == todayStr;

              Color bg =
                  isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
              Color fg =
                  isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
              if (status != null) {
                if (status.hasRelapse) {
                  bg = const Color(0xFFEF4444).withValues(alpha: 0.22);
                  fg = const Color(0xFFEF4444);
                } else if (status.hasSuccess) {
                  final intensity =
                      (status.resistedCount >= 3) ? 1.0 : (status.resistedCount >= 1 ? 0.85 : 0.62);
                  bg = primary.withValues(alpha: intensity);
                  fg = Colors.white;
                }
              }

              return InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => _showDayLogs(dStr),
                child: Container(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(9),
                    border: isToday
                        ? Border.all(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            width: 1.5,
                          )
                        : null,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      if (status != null && status.hasRelapse)
                        Positioned(
                          bottom: 3,
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _LegendDot(
                color: primary,
                label: LocaleService.tr('heatmap_legend_clean'),
              ),
              const SizedBox(width: 12),
              _LegendDot(
                color: const Color(0xFFEF4444),
                label: LocaleService.tr('heatmap_legend_relapse'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopCausesCard(bool isDark) {
    final maxCount = _topCauses.isEmpty ? 1 : _topCauses.first.count;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.insights_rounded,
                size: 18,
                color: Color(0xFFF97316),
              ),
              const SizedBox(width: 6),
              Text(
                LocaleService.tr('top_causes_title'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_topCauses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                LocaleService.tr('top_causes_empty'),
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
              ),
            )
          else
            ...List.generate(_topCauses.length, (idx) {
              final stat = _topCauses[idx];
              final ratio = stat.count / maxCount;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${idx + 1}. ${stat.cause}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          LocaleService.tr(
                            'home_count_suffix',
                            {'count': '${stat.count}'},
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFF97316),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 6,
                        backgroundColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFF97316),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool isDark;

  const _SummaryCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
