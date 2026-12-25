import 'dart:async';

import 'package:flutter/material.dart';

import '../models/challenge_log_model.dart';
import '../models/challenge_model.dart';
import '../services/app_settings.dart';
import '../services/challenge_calculator.dart';
import '../services/database_service.dart';
import '../services/locale_service.dart';
import '../services/notification_service.dart';
import '../services/widget_service.dart';
import '../widgets/circular_progress_ring.dart';

class ChallengeDetailScreen extends StatefulWidget {
  final ChallengeModel challenge;

  const ChallengeDetailScreen({super.key, required this.challenge});

  static Route<void> route(ChallengeModel challenge) {
    return MaterialPageRoute<void>(
      builder: (_) => ChallengeDetailScreen(challenge: challenge),
    );
  }

  @override
  State<ChallengeDetailScreen> createState() => _ChallengeDetailScreenState();
}

class _ChallengeDetailScreenState extends State<ChallengeDetailScreen> {
  late ChallengeModel _challenge;
  List<ChallengeLogModel> _logs = [];
  bool _isLoading = true;
  DateTime _now = DateTime.now();
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _challenge = widget.challenge;
    AppSettings.dataVersion.addListener(_loadData);
    _loadData();
    if (_challenge.isTimer) {
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    AppSettings.dataVersion.removeListener(_loadData);
    super.dispose();
  }

  Future<void> _loadData() async {
    if (_challenge.id == null) return;
    try {
      final all = await DatabaseService.getAllChallenges();
      final latest = all.firstWhere(
        (c) => c.id == _challenge.id,
        orElse: () => _challenge,
      );
      final logs = await DatabaseService.getLogsForChallenge(_challenge.id!);
      if (mounted) {
        setState(() {
          _challenge = latest;
          _logs = logs;
          _now = DateTime.now();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[ChallengeDetailScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteChallenge() async {
    if (_challenge.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(LocaleService.tr('detail_delete_challenge')),
        content: Text(LocaleService.tr('challenge_delete_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(LocaleService.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(LocaleService.tr('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await DatabaseService.deleteChallenge(_challenge.id!);
    await NotificationService.refreshAllNotifications();
    await WidgetService.updateWidget();
    AppSettings.notifyDataChanged();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteLog(ChallengeLogModel log) async {
    if (log.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(LocaleService.tr('detail_delete_log')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(LocaleService.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(LocaleService.tr('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await DatabaseService.deleteLog(log.id!);
    await WidgetService.updateWidget();
    AppSettings.notifyDataChanged();
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = LocaleService.currentLocale.value.languageCode;
    final currency = AppSettings.currencyCode.value;
    final c = _challenge;
    final elapsed = ChallengeCalculator.elapsedSeconds(c, _now);
    final bestSec = ChallengeCalculator.effectiveBestSeconds(c, _now);
    final resistCount = _logs.where((l) => l.isResisted).length;
    final totalSaved = ChallengeCalculator.totalSavedForChallenge(c, _logs, _now);
    final isFasting = ChallengeCalculator.isFastingChallenge(c.title);

    final milestone = c.isTimer
        ? ChallengeCalculator.computeTimerMilestone(
            elapsed,
            isFasting: isFasting,
            lang: lang,
          )
        : ChallengeCalculator.computeCounterMilestone(resistCount, lang: lang);

    final badges = c.isTimer
        ? ChallengeCalculator.buildTimerBadges(
            bestSec,
            isFasting: isFasting,
            lang: lang,
          )
        : ChallengeCalculator.buildCounterBadges(resistCount, lang: lang);

    final dayMap = ChallengeCalculator.computeDayStatusMap([c], _logs, _now);

    return Scaffold(
      appBar: AppBar(
        title: Text(c.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
            onPressed: _deleteChallenge,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
              children: [
                // 1. 상단 원형 게이지 & 시작일
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      CircularProgressRing(
                        progress: milestone.progress,
                        color: c.color,
                        isDark: isDark,
                        maxSize: 196,
                        strokeWidth: 13,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              milestone.nextLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.color,
                              ),
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                c.isTimer
                                    ? ChallengeCalculator.formatDuration(elapsed, lang)
                                    : LocaleService.tr(
                                        'home_count_suffix',
                                        {'count': '$resistCount'},
                                      ),
                                style: TextStyle(
                                  fontSize: c.isTimer ? 22 : 30,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (c.isTimer)
                        Text(
                          LocaleService.tr('detail_started_at', {
                            'date':
                                '${c.startedAt.year}-${c.startedAt.month.toString().padLeft(2, '0')}-${c.startedAt.day.toString().padLeft(2, '0')} ${c.startedAt.hour.toString().padLeft(2, '0')}:${c.startedAt.minute.toString().padLeft(2, '0')}',
                          }),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _StatBox(
                              label: LocaleService.tr('detail_current'),
                              value: c.isTimer
                                  ? ChallengeCalculator.formatCompactDuration(
                                      elapsed,
                                      lang,
                                    )
                                  : LocaleService.tr(
                                      'home_count_suffix',
                                      {'count': '$resistCount'},
                                    ),
                              color: c.color,
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatBox(
                              label: LocaleService.tr('detail_best'),
                              value: c.isTimer
                                  ? ChallengeCalculator.formatCompactDuration(
                                      bestSec,
                                      lang,
                                    )
                                  : LocaleService.tr(
                                      'home_count_suffix',
                                      {'count': '$resistCount'},
                                    ),
                              color: const Color(0xFFF59E0B),
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatBox(
                              label: LocaleService.tr('detail_saved'),
                              value: ChallengeCalculator.formatCurrency(
                                totalSaved,
                                currency,
                              ),
                              color: const Color(0xFF10B981),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 2. 마일스톤 배지 그리드
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        LocaleService.tr('detail_badges'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: badges.map((b) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: b.achieved
                                  ? c.color.withValues(alpha: isDark ? 0.25 : 0.14)
                                  : (isDark
                                      ? const Color(0xFF0F172A)
                                      : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: b.achieved
                                    ? c.color
                                    : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  b.achieved
                                      ? Icons.verified_rounded
                                      : Icons.lock_outline_rounded,
                                  size: 14,
                                  color: b.achieved
                                      ? c.color
                                      : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  b.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: b.achieved
                                        ? c.color
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. 개별 월간 히트맵
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            LocaleService.tr('detail_heatmap'),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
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
                        ],
                      ),
                      const SizedBox(height: 6),
                      _MiniMonthGrid(
                        month: _selectedMonth,
                        dayMap: dayMap,
                        accentColor: c.color,
                        isDark: isDark,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4. 방어 · 회고 히스토리
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        LocaleService.tr('detail_history'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_logs.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: Text(
                              LocaleService.tr('detail_history_empty'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.5,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        )
                      else
                        ..._logs.map((log) {
                          final isRelapse = log.isRelapsed;
                          final color = isRelapse
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981);
                          final subtitleParts = <String>[log.dateStr];
                          if (log.durationSeconds > 0) {
                            subtitleParts.add(
                              ChallengeCalculator.formatCompactDuration(
                                log.durationSeconds,
                                lang,
                              ),
                            );
                          }
                          if (log.savedAmount > 0) {
                            subtitleParts.add(
                              ChallengeCalculator.formatCurrency(
                                log.savedAmount,
                                currency,
                              ),
                            );
                          }
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: color.withValues(alpha: 0.14),
                              child: Icon(
                                isRelapse
                                    ? Icons.refresh_rounded
                                    : Icons.shield_rounded,
                                size: 16,
                                color: color,
                              ),
                            ),
                            title: Text(
                              isRelapse
                                  ? LocaleService.tr('detail_event_relapsed')
                                  : LocaleService.tr('detail_event_resisted'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  subtitleParts.join(' · '),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                if (log.memo != null && log.memo!.isNotEmpty)
                                  Text(
                                    '"${log.memo}"',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontStyle: FontStyle.italic,
                                      color: isDark
                                          ? const Color(0xFFCBD5E1)
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                              ],
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, size: 18),
                              onPressed: () => _deleteLog(log),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool isDark;

  const _StatBox({
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniMonthGrid extends StatelessWidget {
  final DateTime month;
  final Map<String, dynamic> dayMap;
  final Color accentColor;
  final bool isDark;

  const _MiniMonthGrid({
    required this.month,
    required this.dayMap,
    required this.accentColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1;
    final cells = leadingBlanks + daysInMonth;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 5,
        crossAxisSpacing: 5,
      ),
      itemCount: cells,
      itemBuilder: (context, idx) {
        if (idx < leadingBlanks) return const SizedBox.shrink();
        final day = idx - leadingBlanks + 1;
        final dStr = ChallengeCalculator.formatDate(
          DateTime(month.year, month.month, day),
        );
        final status = dayMap[dStr];
        Color bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
        Color fg = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        if (status != null) {
          if (status.hasRelapse) {
            bg = const Color(0xFFEF4444).withValues(alpha: 0.22);
            fg = const Color(0xFFEF4444);
          } else if (status.hasSuccess) {
            bg = accentColor.withValues(alpha: 0.85);
            fg = Colors.white;
          }
        }
        return Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        );
      },
    );
  }
}
