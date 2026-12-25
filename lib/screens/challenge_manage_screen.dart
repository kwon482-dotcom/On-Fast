import 'package:flutter/material.dart';

import '../models/challenge_model.dart';
import '../services/app_settings.dart';
import '../services/challenge_calculator.dart';
import '../services/database_service.dart';
import '../services/locale_service.dart';
import '../services/notification_service.dart';
import '../services/rewarded_ad_service.dart';
import '../services/widget_service.dart';
import '../widgets/disposable_controller_scope.dart';
import 'challenge_detail_screen.dart';

class _ChallengePreset {
  final String titleKey;
  final String mode;
  final double defaultCostKrw;
  final double defaultCostJpy;
  final double defaultCostUsd;
  final int colorValue;
  final int iconIdx;

  const _ChallengePreset({
    required this.titleKey,
    required this.mode,
    required this.defaultCostKrw,
    required this.defaultCostJpy,
    required this.defaultCostUsd,
    required this.colorValue,
    required this.iconIdx,
  });

  double costFor(String currency) => switch (currency) {
        'JPY' => defaultCostJpy,
        'USD' => defaultCostUsd,
        _ => defaultCostKrw,
      };
}

class ChallengeManageScreen extends StatefulWidget {
  const ChallengeManageScreen({super.key});

  @override
  State<ChallengeManageScreen> createState() => _ChallengeManageScreenState();
}

class _ChallengeManageScreenState extends State<ChallengeManageScreen> {
  List<ChallengeModel> _challenges = [];
  bool _isLoading = true;

  static const List<_ChallengePreset> _presets = [
    _ChallengePreset(
      titleKey: 'preset_smoke',
      mode: ChallengeModel.modeTimer,
      defaultCostKrw: 4500,
      defaultCostJpy: 600,
      defaultCostUsd: 10,
      colorValue: 0xFF06B6D4,
      iconIdx: 1,
    ),
    _ChallengePreset(
      titleKey: 'preset_drink',
      mode: ChallengeModel.modeTimer,
      defaultCostKrw: 15000,
      defaultCostJpy: 1500,
      defaultCostUsd: 15,
      colorValue: 0xFF8B5CF6,
      iconIdx: 2,
    ),
    _ChallengePreset(
      titleKey: 'preset_night_snack',
      mode: ChallengeModel.modeCounter,
      defaultCostKrw: 20000,
      defaultCostJpy: 1500,
      defaultCostUsd: 15,
      colorValue: 0xFF10B981,
      iconIdx: 3,
    ),
    _ChallengePreset(
      titleKey: 'preset_delivery',
      mode: ChallengeModel.modeCounter,
      defaultCostKrw: 22000,
      defaultCostJpy: 2000,
      defaultCostUsd: 22,
      colorValue: 0xFFF97316,
      iconIdx: 4,
    ),
    _ChallengePreset(
      titleKey: 'preset_shopping',
      mode: ChallengeModel.modeCounter,
      defaultCostKrw: 30000,
      defaultCostJpy: 3000,
      defaultCostUsd: 25,
      colorValue: 0xFF4F46E5,
      iconIdx: 5,
    ),
    _ChallengePreset(
      titleKey: 'preset_fasting',
      mode: ChallengeModel.modeTimer,
      defaultCostKrw: 10000,
      defaultCostJpy: 1000,
      defaultCostUsd: 12,
      colorValue: 0xFF0EA5E9,
      iconIdx: 6,
    ),
    _ChallengePreset(
      titleKey: 'preset_sns',
      mode: ChallengeModel.modeTimer,
      defaultCostKrw: 0,
      defaultCostJpy: 0,
      defaultCostUsd: 0,
      colorValue: 0xFFEC4899,
      iconIdx: 7,
    ),
  ];

  @override
  void initState() {
    super.initState();
    AppSettings.dataVersion.addListener(_loadChallenges);
    _loadChallenges();
  }

  @override
  void dispose() {
    AppSettings.dataVersion.removeListener(_loadChallenges);
    super.dispose();
  }

  Future<void> _loadChallenges() async {
    try {
      final list = await DatabaseService.getAllChallenges();
      if (mounted) {
        setState(() {
          _challenges = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[ChallengeManageScreen] load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool> _ensureSlotAvailable() async {
    if (_challenges.length < AppSettings.maxChallengeSlots.value) return true;
    final maxSlots = AppSettings.maxChallengeSlots.value;
    final watch = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(LocaleService.tr('slot_full_title')),
        content: Text(
          LocaleService.tr('slot_full_msg', {'max': '$maxSlots'}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(LocaleService.tr('cancel')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
            label: Text(LocaleService.tr('slot_watch_ad')),
          ),
        ],
      ),
    );
    if (watch != true) return false;
    await _expandSlotWithAd();
    return _challenges.length < AppSettings.maxChallengeSlots.value;
  }

  Future<void> _expandSlotWithAd() async {
    await RewardedAdService.showRewardedAd(
      onRewarded: () async {
        await AppSettings.expandSlot();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                LocaleService.tr('slot_expanded_toast', {
                  'max': '${AppSettings.maxChallengeSlots.value}',
                }),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
          setState(() {});
        }
      },
      onFailed: () {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(LocaleService.tr('slot_ad_failed')),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
    );
  }

  Future<void> _openChallengeEditor({
    ChallengeModel? existing,
    _ChallengePreset? preset,
  }) async {
    if (existing == null && !await _ensureSlotAvailable()) return;
    if (!mounted) return;

    final currency = AppSettings.currencyCode.value;
    final symbol = ChallengeCalculator.currencySymbol(currency);

    final initialTitle =
        existing?.title ?? (preset != null ? LocaleService.tr(preset.titleKey) : '');
    final initialMode =
        existing?.trackingMode ?? preset?.mode ?? ChallengeModel.modeTimer;
    final initialCost = existing?.unitCost ?? preset?.costFor(currency) ?? 0.0;
    final initialColor =
        existing?.colorValue ?? preset?.colorValue ?? 0xFF10B981;
    final initialIcon = existing?.iconCodePoint ??
        ChallengeIcons.available[preset?.iconIdx ?? 0].codePoint;

    final titleController = TextEditingController(text: initialTitle);
    final costController = TextEditingController(
      text: initialCost > 0
          ? (initialCost == initialCost.floorToDouble()
              ? initialCost.toInt().toString()
              : initialCost.toString())
          : '',
    );

    String mode = initialMode;
    int colorValue = initialColor;
    int iconCodePoint = initialIcon;
    DateTime startedAt = existing?.startedAt ?? DateTime.now();
    TimeOfDay? alarmTime = existing?.hasAlarm == true
        ? TimeOfDay(hour: existing!.alarmHour!, minute: existing.alarmMinute!)
        : null;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DisposableControllerScope(
          controllers: [titleController, costController],
          child: StatefulBuilder(
            builder: (ctx, setModalState) {
              final viewInsets = MediaQuery.of(ctx).viewInsets.bottom;
              return Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + viewInsets),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        existing == null
                            ? LocaleService.tr('challenge_add_title')
                            : LocaleService.tr('challenge_edit_title'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: titleController,
                        decoration: InputDecoration(
                          labelText: LocaleService.tr('field_title'),
                          hintText: LocaleService.tr('field_title_hint'),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        LocaleService.tr('field_mode'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SegmentedButton<String>(
                        segments: [
                          ButtonSegment(
                            value: ChallengeModel.modeTimer,
                            icon: const Icon(Icons.timer_rounded, size: 16),
                            label: Text(LocaleService.tr('label_mode_timer')),
                          ),
                          ButtonSegment(
                            value: ChallengeModel.modeCounter,
                            icon: const Icon(Icons.shield_rounded, size: 16),
                            label: Text(LocaleService.tr('label_mode_counter')),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (s) {
                          setModalState(() => mode = s.first);
                        },
                      ),
                      const SizedBox(height: 4),
                      Text(
                        mode == ChallengeModel.modeTimer
                            ? LocaleService.tr('field_mode_timer_desc')
                            : LocaleService.tr('field_mode_counter_desc'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: costController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: mode == ChallengeModel.modeTimer
                              ? LocaleService.tr(
                                  'field_cost_timer',
                                  {'symbol': symbol},
                                )
                              : LocaleService.tr(
                                  'field_cost_counter',
                                  {'symbol': symbol},
                                ),
                          prefixText: '$symbol ',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      if (mode == ChallengeModel.modeTimer) ...[
                        const SizedBox(height: 10),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.calendar_today_rounded, size: 18),
                          title: Text(LocaleService.tr('field_started_at')),
                          trailing: Text(
                            '${startedAt.year}-${startedAt.month.toString().padLeft(2, '0')}-${startedAt.day.toString().padLeft(2, '0')} ${startedAt.hour.toString().padLeft(2, '0')}:${startedAt.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          onTap: () async {
                            final pickedDate = await showDatePicker(
                              context: ctx,
                              initialDate: startedAt,
                              firstDate: DateTime(2015),
                              lastDate: DateTime.now(),
                            );
                            if (pickedDate == null || !ctx.mounted) return;
                            final pickedTime = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay.fromDateTime(startedAt),
                            );
                            if (!ctx.mounted) return;
                            final candidate = DateTime(
                              pickedDate.year,
                              pickedDate.month,
                              pickedDate.day,
                              pickedTime?.hour ?? startedAt.hour,
                              pickedTime?.minute ?? startedAt.minute,
                            );
                            setModalState(() {
                              startedAt = candidate.isAfter(DateTime.now())
                                  ? DateTime.now()
                                  : candidate;
                            });
                          },
                        ),
                      ],
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.notifications_active_outlined, size: 19),
                        title: Text(LocaleService.tr('field_alarm')),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              alarmTime == null
                                  ? LocaleService.tr('field_alarm_off')
                                  : '${alarmTime!.hour.toString().padLeft(2, '0')}:${alarmTime!.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            if (alarmTime != null)
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  setModalState(() => alarmTime = null);
                                },
                              ),
                          ],
                        ),
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: alarmTime ?? const TimeOfDay(hour: 22, minute: 0),
                          );
                          if (picked != null) {
                            setModalState(() => alarmTime = picked);
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        LocaleService.tr('field_color'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        children: ChallengeIcons.availableColors.map((col) {
                          final selected = col.toARGB32() == colorValue;
                          return GestureDetector(
                            onTap: () {
                              setModalState(() => colorValue = col.toARGB32());
                            },
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: col,
                                shape: BoxShape.circle,
                                border: selected
                                    ? Border.all(
                                        color: Theme.of(ctx).colorScheme.onSurface,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child: selected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    )
                                  : null,
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        LocaleService.tr('field_icon'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ChallengeIcons.available.map((ic) {
                          final selected = ic.codePoint == iconCodePoint;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setModalState(() => iconCodePoint = ic.codePoint);
                            },
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: selected
                                    ? Color(colorValue).withValues(alpha: 0.2)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? Color(colorValue)
                                      : const Color(0xFFCBD5E1).withValues(alpha: 0.5),
                                ),
                              ),
                              child: Icon(
                                ic,
                                size: 20,
                                color: selected
                                    ? Color(colorValue)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: () async {
                          final title = titleController.text.trim();
                          if (title.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text(
                                  LocaleService.tr('field_title_required'),
                                ),
                              ),
                            );
                            return;
                          }
                          final rawCost = costController.text
                              .replaceAll(',', '')
                              .trim();
                          final parsedCost = double.tryParse(rawCost) ?? 0.0;
                          final safeCost = parsedCost < 0 ? 0.0 : parsedCost;

                          if (existing == null) {
                            final model = ChallengeModel(
                              title: title,
                              trackingMode: mode,
                              startedAt: startedAt,
                              unitCost: safeCost,
                              alarmHour: alarmTime?.hour,
                              alarmMinute: alarmTime?.minute,
                              colorValue: colorValue,
                              iconCodePoint: iconCodePoint,
                              orderIndex: _challenges.length,
                            );
                            await DatabaseService.insertChallenge(model);
                          } else {
                            final updated = existing.copyWith(
                              title: title,
                              trackingMode: mode,
                              startedAt: startedAt,
                              unitCost: safeCost,
                              alarmHour: alarmTime?.hour,
                              alarmMinute: alarmTime?.minute,
                              clearAlarm: alarmTime == null,
                              colorValue: colorValue,
                              iconCodePoint: iconCodePoint,
                            );
                            await DatabaseService.updateChallenge(updated);
                          }

                          await NotificationService.refreshAllNotifications();
                          await WidgetService.updateWidget();
                          AppSettings.notifyDataChanged();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          LocaleService.tr('save'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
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
  }

  Future<void> _deleteChallenge(ChallengeModel c) async {
    if (c.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(c.title),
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
    await DatabaseService.deleteChallenge(c.id!);
    await NotificationService.refreshAllNotifications();
    await WidgetService.updateWidget();
    AppSettings.notifyDataChanged();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currency = AppSettings.currencyCode.value;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        title: Text(LocaleService.tr('manage_title')),
        actions: [
          IconButton(
            onPressed: () => _openChallengeEditor(),
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 슬롯 카드
                      ValueListenableBuilder<int>(
                        valueListenable: AppSettings.maxChallengeSlots,
                        builder: (context, maxSlots, _) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        LocaleService.tr('slot_status', {
                                          'used': '${_challenges.length}',
                                          'max': '$maxSlots',
                                        }),
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        LocaleService.tr('slot_expand_desc'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? const Color(0xFF94A3B8)
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonal(
                                  onPressed: _expandSlotWithAd,
                                  child: Text(
                                    LocaleService.tr('slot_expand'),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(
                        LocaleService.tr('presets_title'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _presets.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final p = _presets[idx];
                            return ActionChip(
                              avatar: Icon(
                                ChallengeIcons.available[p.iconIdx],
                                size: 15,
                                color: Color(p.colorValue),
                              ),
                              label: Text(
                                LocaleService.tr(p.titleKey),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: () =>
                                  _openChallengeEditor(preset: p),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        LocaleService.tr('widget_order_tip'),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: _challenges.length,
                    onReorderItem: (oldIndex, newIndex) async {
                      final item = _challenges.removeAt(oldIndex);
                      _challenges.insert(newIndex, item);
                      setState(() {});
                      await DatabaseService.updateChallengeOrders(_challenges);
                      await WidgetService.updateWidget();
                      AppSettings.notifyDataChanged();
                    },
                    itemBuilder: (context, idx) {
                      final c = _challenges[idx];
                      final costText = c.unitCost > 0
                          ? ChallengeCalculator.formatCurrency(
                              c.unitCost,
                              currency,
                            )
                          : '';
                      return Container(
                        key: ValueKey('ch_${c.id ?? idx}'),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: ListTile(
                          onTap: () => Navigator.of(context)
                              .push(ChallengeDetailScreen.route(c)),
                          leading: Container(
                            width: 40,
                            height: 40,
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
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  c.title,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (idx == 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    LocaleService.tr('widget_primary_badge'),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            [
                              c.isTimer
                                  ? LocaleService.tr('label_mode_timer')
                                  : LocaleService.tr('label_mode_counter'),
                              if (costText.isNotEmpty) costText,
                              if (c.hasAlarm) '🔔 ${c.formattedAlarmTime}',
                            ].join(' · '),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 19),
                                onPressed: () =>
                                    _openChallengeEditor(existing: c),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 19,
                                  color: Color(0xFFEF4444),
                                ),
                                onPressed: () => _deleteChallenge(c),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
