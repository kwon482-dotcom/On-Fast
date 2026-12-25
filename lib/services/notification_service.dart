import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/challenge_model.dart';
import 'app_settings.dart';
import 'database_service.dart';
import 'locale_service.dart';

class ScheduledAlarmPlan {
  final int id;
  final DateTime scheduledDate;
  final DateTimeComponents? matchDateTimeComponents;

  const ScheduledAlarmPlan({
    required this.id,
    required this.scheduledDate,
    required this.matchDateTimeComponents,
  });
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _isInitialized = false;
  static Future<void>? _refreshInFlight;
  static bool _refreshQueued = false;

  static const String _channelId = 'onfast_reminder_channel';

  static Future<void> init() async {
    if (_isInitialized || kIsWeb) return;

    try {
      tz.initializeTimeZones();

      try {
        final timeZoneInfo = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(timeZoneInfo.identifier));
      } catch (_) {
        final localOffset = DateTime.now().timeZoneOffset;
        for (final loc in tz.timeZoneDatabase.locations.values) {
          if (loc.currentTimeZone.offset == localOffset) {
            tz.setLocalLocation(loc);
            break;
          }
        }
      }

      const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (details) {
          debugPrint('[NotificationService] tapped: ${details.payload}');
        },
      );

      final androidPlatform = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlatform != null) {
        final channel = AndroidNotificationChannel(
          _channelId,
          LocaleService.tr('notif_channel_name'),
          description: LocaleService.tr('notif_channel_desc'),
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        );
        await androidPlatform.createNotificationChannel(channel);
      }

      _isInitialized = true;
      LocaleService.currentLocale.addListener(() {
        refreshAllNotifications();
      });
    } catch (e) {
      debugPrint('[NotificationService] init failed: $e');
    }
  }

  static Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      final androidPlatform = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlatform != null) {
        final alreadyEnabled = await androidPlatform.areNotificationsEnabled();
        if (alreadyEnabled == true) return true;
        return await androidPlatform.requestNotificationsPermission() ?? false;
      }
      final iosPlatform = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosPlatform != null) {
        return await iosPlatform.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (e) {
      debugPrint('[NotificationService] requestPermission error: $e');
    }
    return false;
  }

  static Future<bool> areNotificationsEnabled() async {
    if (kIsWeb) return false;
    try {
      final androidPlatform = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlatform != null) {
        return await androidPlatform.areNotificationsEnabled() ?? false;
      }
      final iosPlatform = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosPlatform != null) {
        final permissions = await iosPlatform.checkPermissions();
        return permissions?.isEnabled ?? false;
      }
      return true;
    } catch (e) {
      debugPrint('[NotificationService] areNotificationsEnabled error: $e');
      return false;
    }
  }

  static Future<void> openNotificationSettings() async {
    if (kIsWeb) return;
    try {
      final androidPlatform = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlatform != null) {
        await androidPlatform.openAppNotificationSettings();
        return;
      }
      final iosPlatform = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosPlatform != null) {
        await iosPlatform.openAppNotificationSettings();
      }
    } catch (e) {
      debugPrint('[NotificationService] openNotificationSettings error: $e');
    }
  }

  static Future<bool> showTestNotification() async {
    if (kIsWeb) return false;
    try {
      final granted = await requestPermission();
      if (!granted) return false;

      final details = _buildDetails(AndroidNotificationCategory.reminder);
      final nickname = AppSettings.userNickname.value;
      final vocative = LocaleService.formatVocative(nickname);
      final title = nickname.trim().isNotEmpty
          ? LocaleService.tr('notif_daily_title_named', {'vocative': vocative})
          : LocaleService.tr('notif_daily_title');
      final body = LocaleService.tr('notif_daily_body_${DateTime.now().weekday}');

      await _plugin.show(
        id: 9999,
        title: title,
        body: body,
        notificationDetails: details,
      );
      return true;
    } catch (e) {
      debugPrint('[NotificationService] test notification error: $e');
      return false;
    }
  }

  static Future<void> refreshAllNotifications() async {
    if (kIsWeb) return;
    if (_refreshInFlight != null) {
      _refreshQueued = true;
      return _refreshInFlight;
    }
    _refreshInFlight = _runRefreshLoop();
    try {
      await _refreshInFlight;
    } finally {
      _refreshInFlight = null;
    }
  }

  static Future<void> _runRefreshLoop() async {
    do {
      _refreshQueued = false;
      await _performRefresh();
    } while (_refreshQueued);
  }

  static Future<void> _performRefresh() async {
    try {
      await cancelAll();
      final tzNow = tz.TZDateTime.now(tz.local);
      final now = DateTime(
        tzNow.year,
        tzNow.month,
        tzNow.day,
        tzNow.hour,
        tzNow.minute,
        tzNow.second,
      );

      final details = _buildDetails(AndroidNotificationCategory.reminder);

      // 1. 매일 격려 리마인더 (요일별 7개 순환)
      if (AppSettings.dailyReminderEnabled.value) {
        final time = AppSettings.dailyReminderTime.value;
        final nickname = AppSettings.userNickname.value;
        final vocative = LocaleService.formatVocative(nickname);
        final title = nickname.trim().isNotEmpty
            ? LocaleService.tr('notif_daily_title_named', {'vocative': vocative})
            : LocaleService.tr('notif_daily_title');

        final plans = buildWeeklyReminderPlans(
          now: now,
          hour: time.hour,
          minute: time.minute,
        );
        for (final plan in plans) {
          final body = LocaleService.tr(
            'notif_daily_body_${plan.scheduledDate.weekday}',
          );
          await _scheduleZoned(
            plan: plan,
            title: title,
            body: body,
            details: details,
          );
        }
      }

      // 2. 항목별 취약 시간대 알람
      final challenges = await DatabaseService.getAllChallenges();
      for (final c in challenges) {
        if (!c.hasAlarm) continue;
        final plans = buildChallengeAlarmPlans(now: now, challenge: c);
        final title = LocaleService.tr('app_name');
        final body = LocaleService.tr(
          'notif_challenge_body',
          {'title': c.title},
        );
        for (final plan in plans) {
          await _scheduleZoned(
            plan: plan,
            title: title,
            body: body,
            details: details,
          );
        }
      }
    } catch (e) {
      debugPrint('[NotificationService] _performRefresh error: $e');
    }
  }

  /// 일일 요일별 순환 알림 스케줄 계획 생성
  @visibleForTesting
  static List<ScheduledAlarmPlan> buildWeeklyReminderPlans({
    required DateTime now,
    required int hour,
    required int minute,
  }) {
    final plans = <ScheduledAlarmPlan>[];
    for (int offset = 0; offset < 7; offset++) {
      var target = DateTime(now.year, now.month, now.day + offset, hour, minute);
      if (!target.isAfter(now)) {
        target = DateTime(target.year, target.month, target.day + 7, hour, minute);
      }
      plans.add(
        ScheduledAlarmPlan(
          id: 100 + target.weekday,
          scheduledDate: target,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        ),
      );
    }
    return plans;
  }

  /// 개별 챌린지 취약 시간대 알람 계획 생성
  @visibleForTesting
  static List<ScheduledAlarmPlan> buildChallengeAlarmPlans({
    required DateTime now,
    required ChallengeModel challenge,
  }) {
    if (!challenge.hasAlarm) return const [];
    final id = 1000 + (challenge.id ?? 0);
    var target = DateTime(
      now.year,
      now.month,
      now.day,
      challenge.alarmHour!,
      challenge.alarmMinute!,
    );
    if (!target.isAfter(now)) {
      target = DateTime(
        target.year,
        target.month,
        target.day + 1,
        challenge.alarmHour!,
        challenge.alarmMinute!,
      );
    }
    return [
      ScheduledAlarmPlan(
        id: id,
        scheduledDate: target,
        matchDateTimeComponents: DateTimeComponents.time,
      ),
    ];
  }

  static NotificationDetails _buildDetails(
    AndroidNotificationCategory category,
  ) {
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      LocaleService.tr('notif_channel_name'),
      channelDescription: LocaleService.tr('notif_channel_desc'),
      importance: Importance.max,
      priority: Priority.max,
      category: category,
      visibility: NotificationVisibility.public,
      icon: '@mipmap/launcher_icon',
      playSound: true,
      enableVibration: true,
    );
    const iosDetails = DarwinNotificationDetails();
    return NotificationDetails(android: androidDetails, iOS: iosDetails);
  }

  static Future<void> _scheduleZoned({
    required ScheduledAlarmPlan plan,
    required String title,
    required String body,
    required NotificationDetails details,
  }) async {
    final tzDate = tz.TZDateTime(
      tz.local,
      plan.scheduledDate.year,
      plan.scheduledDate.month,
      plan.scheduledDate.day,
      plan.scheduledDate.hour,
      plan.scheduledDate.minute,
    );

    try {
      await _plugin.zonedSchedule(
        id: plan.id,
        title: title,
        body: body,
        scheduledDate: tzDate,
        notificationDetails: details,
        androidScheduleMode: (!kIsWeb && Platform.isAndroid)
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.exact,
        matchDateTimeComponents: plan.matchDateTimeComponents,
      );
    } catch (e) {
      try {
        await _plugin.zonedSchedule(
          id: plan.id,
          title: title,
          body: body,
          scheduledDate: tzDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: plan.matchDateTimeComponents,
        );
      } catch (fallbackErr) {
        debugPrint('[NotificationService] schedule fallback failed: $fallbackErr');
      }
    }
  }

  static Future<void> cancelAll() async {
    if (kIsWeb) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('[NotificationService] cancelAll error: $e');
    }
  }
}
