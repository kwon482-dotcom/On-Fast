import 'dart:async';

import 'package:flutter/material.dart';

import '../models/challenge_log_model.dart';
import '../models/challenge_model.dart';
import '../services/app_settings.dart';
import '../services/challenge_calculator.dart';
import '../services/database_service.dart';
import '../services/locale_service.dart';
import '../services/review_service.dart';
import '../services/sound_service.dart';
import '../services/widget_service.dart';
import '../widgets/circular_progress_ring.dart';
import '../widgets/disposable_controller_scope.dart';
import 'challenge_detail_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  final VoidCallback? onNavigateToManage;

  const HomeDashboardScreen({super.key, this.onNavigateToManage});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen>
    with WidgetsBindingObserver {
  List<ChallengeModel> _challenges = [];
  Map<int, List<ChallengeLogModel>> _logsByChallenge = {};
  List<ChallengeLogModel> _allLogs = [];
  int? _selectedChallengeId;
  bool _isLoading = true;
  Timer? _tickTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppSettings.dataVersion.addListener(_loadData);
    _loadData();
    _startTickTimer();
  }

  @override
  void dispose() {
    _stopTickTimer();
    WidgetsBinding.instance.removeObserver(this);
    AppSettings.dataVersion.removeListener(_loadData);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
      _startTickTimer();
      _loadData();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      // 화면이 꺼지거나 백그라운드일 때 타이머 중지 → 배터리 소모 0%
      _stopTickTimer();
    }
  }

  void _startTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasTimer = _challenges.any((c) => c.isTimer);
      if (hasTimer) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  void _stopTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  Future<void> _loadData() async {
    try {
      final challenges = await DatabaseService.getAllChallenges();
      final logs = await DatabaseService.getAllLogs();
      final grouped = <int, List<ChallengeLogModel>>{};
      for (final log in logs) {
        grouped.putIfAbsent(log.challengeId, () => []).add(log);
      }

      int? nextSelected = _selectedChallengeId;
      if (challenges.isEmpty) {
        nextSelected = null;
      } else if (nextSelected == null ||
          !challenges.any((c) => c.id == nextSelected)) {
        nextSelected = challenges.first.id;
      }

      if (mounted) {
        setState(() {
          _challenges = challenges;
          _allLogs = logs;
          _logsByChallenge = grouped;
          _selectedChallengeId = nextSelected;
          _now = DateTime.now();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[HomeDashboardScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  ChallengeModel? get _selectedChallenge {
    if (_challenges.isEmpty) return null;
    return _challenges.firstWhere(
      (c) => c.id == _selectedChallengeId,
      orElse: () => _challenges.first,
    );
  }

  int _resistCountFor(int? challengeId) {
    if (challengeId == null) return 0;
    final list = _logsByChallenge[challengeId] ?? const [];
    return list.where((l) => l.isResisted).length;
  }

  Future<void> _onResistTap(ChallengeModel challenge) async {
    if (challenge.id == null) return;
    final lang = LocaleService.currentLocale.value.languageCode;
    final currency = AppSettings.currencyCode.value;
    final prevCount = _resistCountFor(challenge.id);
    final prevMilestone = ChallengeCalculator.computeCounterMilestone(
      prevCount,
      lang: lang,
    );

    await DatabaseService.recordResisted(challenge);
    final newCount = prevCount + 1;
    final newMilestone = ChallengeCalculator.computeCounterMilestone(
      newCount,
      lang: lang,
    );
    final crossedMilestone = challenge.isCounter &&
        newMilestone.achievedStageCount > prevMilestone.achievedStageCount;

    if (crossedMilestone) {
      await SoundService.playMilestoneCelebration();
    } else {
      await SoundService.playResistSuccess();
    }

    await _loadData();
    await WidgetService.updateWidget();
    AppSettings.notifyDataChanged();

    final totalResisted = _allLogs.where((l) => l.isResisted).length;
    final dayMap = ChallengeCalculator.computeDayStatusMap(
      _challenges,
      _allLogs,
      DateTime.now(),
    );
    final streak = ChallengeCalculator.computeStreakSummary(
      dayMap,
      DateTime.now(),
    );
    ReviewService.maybeRequestReview(
      maxStreakDays: streak.bestStreak,
      totalResistedCount: totalResisted,
    );

    if (!mounted) return;
    final message = crossedMilestone
        ? LocaleService.tr(
            'resist_toast_milestone',
            {'label': prevMilestone.nextLabel},
          )
        : (challenge.isCounter
            ? LocaleService.tr(
                'resist_toast_counter',
                {
                  'amount':
                      ChallengeCalculator.formatCurrency(challenge.unitCost, currency),
                },
              )
            : LocaleService.tr('resist_toast_timer'));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 2200),
        ),
      );
  }

  Future<void> _showRelapseDialog(ChallengeModel challenge) async {
    if (challenge.id == null) return;
    final now = DateTime.now();
    final lang = LocaleService.currentLocale.value.languageCode;
    final currency = AppSettings.currencyCode.value;
    final elapsed = ChallengeCalculator.elapsedSeconds(challenge, now);
    final frozenSaved = ChallengeCalculator.currentTimerRunSaved(challenge, now);
    final isNewBest = challenge.isTimer && elapsed > challenge.bestDurationSeconds;
    final memoController = TextEditingController();
    String? selectedCause;

    final causeKeys = [
      'cause_stress',
      'cause_social',
      'cause_hungry',
      'cause_bored',
      'cause_habit',
    ];

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DisposableControllerScope(
          controllers: [memoController],
          child: StatefulBuilder(
            builder: (ctx, setModalState) {
              final isDark = Theme.of(ctx).brightness == Brightness.dark;
              final viewInsets = MediaQuery.of(ctx).viewInsets.bottom;
              return Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + viewInsets),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF475569)
                                : const Color(0xFFCBD5E1),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        LocaleService.tr('relapse_title'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        challenge.isTimer
                            ? LocaleService.tr('relapse_subtitle_timer', {
                                'duration':
                                    ChallengeCalculator.formatCompactDuration(
                                  elapsed,
                                  lang,
                                ),
                              })
                            : LocaleService.tr('relapse_subtitle_counter'),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                      if (isNewBest) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B)
                                .withValues(alpha: isDark ? 0.2 : 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            LocaleService.tr('relapse_new_best'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                      if (challenge.isTimer && frozenSaved > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          LocaleService.tr('relapse_saved_frozen', {
                            'amount': ChallengeCalculator.formatCurrency(
                              frozenSaved,
                              currency,
                            ),
                          }),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(ctx).colorScheme.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        LocaleService.tr('relapse_cause_title'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: causeKeys.map((key) {
                          final label = LocaleService.tr(key);
                          final isSelected = selectedCause == label;
                          return ChoiceChip(
                            label: Text(label),
                            selected: isSelected,
                            onSelected: (selected) {
                              setModalState(() {
                                selectedCause = selected ? label : null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: memoController,
                        maxLines: 2,
                        maxLength: 80,
                        decoration: InputDecoration(
                          hintText: LocaleService.tr('relapse_memo_hint'),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(LocaleService.tr('cancel')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFEF4444),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                LocaleService.tr('relapse_confirm'),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );

    if (confirmed != true) return;
    final extraMemo = memoController.text.trim();
    final combinedMemo = (selectedCause != null && extraMemo.isNotEmpty)
        ? '$selectedCause: $extraMemo'
        : (selectedCause ?? extraMemo);

    await SoundService.playRelapseFeedback();
    await DatabaseService.recordRelapseAndReset(
      challenge,
      memo: combinedMemo,
      now: now,
    );
    await _loadData();
    await WidgetService.updateWidget();
    AppSettings.notifyDataChanged();

    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(LocaleService.tr('relapse_done')),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = LocaleService.currentLocale.value.languageCode;
    final currency = AppSettings.currencyCode.value;

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final totalSaved = ChallengeCalculator.totalSavedAll(
      _challenges,
      _allLogs,
      _now,
    );
    final totalResisted = _allLogs.where((l) => l.isResisted).length;
    final featured = _selectedChallenge;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        title: Row(
          children: [
            Icon(
              Icons.shield_rounded,
              color: Theme.of(context).colorScheme.primary,
              size: 22,
            ),
            const SizedBox(width: 8),
            Text(LocaleService.tr('home_title')),
          ],
        ),
        actions: [
          if (_challenges.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: isDark ? 0.22 : 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    LocaleService.tr(
                      'home_all_active',
                      {'count': '${_challenges.length}'},
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _challenges.isEmpty
          ? _buildEmptyState(isDark)
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                children: [
                  _buildSummaryCard(totalSaved, totalResisted, currency, isDark),
                  const SizedBox(height: 12),
                  if (_challenges.length > 1) ...[
                    _buildSelectorPills(isDark),
                    const SizedBox(height: 12),
                  ],
                  if (featured != null)
                    _buildFeaturedCard(featured, lang, currency, isDark),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        LocaleService.tr('label_all_challenges'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: widget.onNavigateToManage,
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: Text(
                          LocaleService.tr('btn_add_challenge'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ..._challenges.map(
                    (c) => _buildChallengeTile(c, lang, currency, isDark),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shield_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 16),
            Text(
              LocaleService.tr('home_empty_title'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              LocaleService.tr('home_empty_desc'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: widget.onNavigateToManage,
              icon: const Icon(Icons.add_rounded),
              label: Text(LocaleService.tr('btn_add_challenge')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    double totalSaved,
    int totalResisted,
    String currency,
    bool isDark,
  ) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF0F2F2A), const Color(0xFF132A3E)]
              : [primary, primary.withValues(alpha: 0.82)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: isDark ? 0.16 : 0.24),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  LocaleService.tr('home_total_saved'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ChallengeCalculator.formatCurrency(totalSaved, currency),
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Text(
                  LocaleService.tr('home_total_resisted'),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  LocaleService.tr(
                    'home_count_suffix',
                    {'count': '$totalResisted'},
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectorPills(bool isDark) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _challenges.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final c = _challenges[idx];
          final isSelected = c.id == _selectedChallenge?.id;
          return ChoiceChip(
            avatar: Icon(
              ChallengeIcons.fromCodePoint(c.iconCodePoint),
              size: 15,
              color: isSelected ? Colors.white : c.color,
            ),
            label: Text(
              c.title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected
                    ? Colors.white
                    : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
              ),
            ),
            selected: isSelected,
            selectedColor: c.color,
            checkmarkColor: Colors.white,
            showCheckmark: false,
            onSelected: (_) {
              SoundService.playTap();
              setState(() => _selectedChallengeId = c.id);
            },
          );
        },
      ),
    );
  }

  Widget _buildFeaturedCard(
    ChallengeModel c,
    String lang,
    String currency,
    bool isDark,
  ) {
    final logs = c.id != null ? (_logsByChallenge[c.id!] ?? const <ChallengeLogModel>[]) : const <ChallengeLogModel>[];
    final saved = ChallengeCalculator.totalSavedForChallenge(c, logs, _now);
    final elapsed = ChallengeCalculator.elapsedSeconds(c, _now);
    final bestSec = ChallengeCalculator.effectiveBestSeconds(c, _now);
    final resistCount = logs.where((l) => l.isResisted).length;
    final isFasting = ChallengeCalculator.isFastingChallenge(c.title);

    final milestone = c.isTimer
        ? ChallengeCalculator.computeTimerMilestone(
            elapsed,
            isFasting: isFasting,
            lang: lang,
          )
        : ChallengeCalculator.computeCounterMilestone(
            resistCount,
            lang: lang,
          );

    final pct = (milestone.progress * 100).floor();

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: c.color.withValues(alpha: isDark ? 0.35 : 0.22),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  ChallengeIcons.fromCodePoint(c.iconCodePoint),
                  color: c.color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      c.isTimer
                          ? LocaleService.tr('label_elapsed_live')
                          : LocaleService.tr('label_mode_counter'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  Navigator.of(context).push(ChallengeDetailScreen.route(c));
                },
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: c.title,
              ),
            ],
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: () {
              Navigator.of(context).push(ChallengeDetailScreen.route(c));
            },
            child: CircularProgressRing(
              progress: milestone.progress,
              color: c.color,
              isDark: isDark,
              maxSize: 222,
              strokeWidth: 14,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${LocaleService.tr('label_next_milestone', {'label': milestone.nextLabel})} · $pct%',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: c.color,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                          fontSize: c.isTimer ? 25 : 36,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.isTimer
                          ? LocaleService.tr('label_remaining', {
                              'val': ChallengeCalculator.formatCompactDuration(
                                milestone.remainingValue,
                                lang,
                              ),
                            })
                          : LocaleService.tr('label_remaining_count', {
                              'count': '${milestone.remainingValue}',
                            }),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _InfoChip(
                icon: Icons.savings_rounded,
                color: const Color(0xFF10B981),
                label: LocaleService.tr('label_saved', {
                  'val': ChallengeCalculator.formatCurrency(saved, currency),
                }),
                isDark: isDark,
              ),
              if (c.isTimer) ...[
                const SizedBox(width: 8),
                _InfoChip(
                  icon: Icons.emoji_events_rounded,
                  color: const Color(0xFFF59E0B),
                  label: LocaleService.tr('label_best_record', {
                    'val': ChallengeCalculator.formatCompactDuration(bestSec, lang),
                  }),
                  isDark: isDark,
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: () => _onResistTap(c),
                  icon: const Icon(Icons.shield_rounded, size: 19),
                  label: Text(
                    LocaleService.tr('btn_resist_now'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: c.color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  onPressed: () => _showRelapseDialog(c),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: BorderSide(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    LocaleService.tr('btn_reset_reflect'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChallengeTile(
    ChallengeModel c,
    String lang,
    String currency,
    bool isDark,
  ) {
    final logs = c.id != null ? (_logsByChallenge[c.id!] ?? const <ChallengeLogModel>[]) : const <ChallengeLogModel>[];
    final saved = ChallengeCalculator.totalSavedForChallenge(c, logs, _now);
    final elapsed = ChallengeCalculator.elapsedSeconds(c, _now);
    final resistCount = logs.where((l) => l.isResisted).length;
    final subtitle = c.isTimer
        ? '${ChallengeCalculator.formatCompactDuration(elapsed, lang)} · ${ChallengeCalculator.formatCurrency(saved, currency)}'
        : '${LocaleService.tr('label_defense_count', {'count': '$resistCount'})} · ${ChallengeCalculator.formatCurrency(saved, currency)}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        onTap: () => Navigator.of(context).push(ChallengeDetailScreen.route(c)),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: c.color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            ChallengeIcons.fromCodePoint(c.iconCodePoint),
            color: c.color,
            size: 21,
          ),
        ),
        title: Text(
          c.title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        trailing: FilledButton.tonal(
          onPressed: () => _onResistTap(c),
          style: FilledButton.styleFrom(
            backgroundColor: c.color.withValues(alpha: isDark ? 0.25 : 0.12),
            foregroundColor: c.color,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            LocaleService.tr('resist_quick'),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final bool isDark;

  const _InfoChip({
    required this.icon,
    required this.color,
    required this.label,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
