import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'app_settings.dart';
import 'challenge_calculator.dart';
import 'database_service.dart';
import 'locale_service.dart';

class WidgetService {
  static const String appWidgetProviderName = 'OnFastWidgetProvider';

  /// Android 홈 화면 위젯 최신 데이터 동기화 (iOS WidgetKit 미구성으로 가드 처리)
  static Future<void> updateWidget() async {
    if (kIsWeb || !Platform.isAndroid) return;

    try {
      final lang = LocaleService.currentLocale.value.languageCode;
      final appTitle = LocaleService.tr('app_name');
      final currency = AppSettings.currencyCode.value;
      final challenges = await DatabaseService.getAllChallenges();

      if (challenges.isEmpty) {
        await HomeWidget.saveWidgetData<String>('widget_title', appTitle);
        await HomeWidget.saveWidgetData<String>('widget_lang', lang);
        await HomeWidget.saveWidgetData<String>('widget_primary_mode', null);
        await HomeWidget.saveWidgetData<String>(
          'widget_headline',
          LocaleService.tr('widget_empty_headline'),
        );
        await HomeWidget.saveWidgetData<String>(
          'widget_subline',
          LocaleService.tr('widget_empty_subline'),
        );
        await HomeWidget.saveWidgetData<int>('widget_progress_percent', 0);
        await HomeWidget.saveWidgetData<String>('widget_emoji', '🛡️');
        await HomeWidget.updateWidget(
          name: appWidgetProviderName,
          androidName: appWidgetProviderName,
        );
        return;
      }

      // 1순위(order_index == 0) 활성 챌린지를 위젯 대표로 표시
      final primary = challenges.first;
      final logs = primary.id != null
          ? await DatabaseService.getLogsForChallenge(primary.id!)
          : [];
      final baseSaved = ChallengeCalculator.baseLoggedSavedForChallenge(
        primary,
        logs.cast(),
      );
      final resistCount = logs.where((l) => l.isResisted).length;

      await HomeWidget.saveWidgetData<String>('widget_title', appTitle);
      await HomeWidget.saveWidgetData<String>('widget_lang', lang);
      await HomeWidget.saveWidgetData<String>('widget_currency', currency);
      await HomeWidget.saveWidgetData<String>(
        'widget_primary_mode',
        primary.trackingMode,
      );
      await HomeWidget.saveWidgetData<String>(
        'widget_primary_title',
        primary.title,
      );
      await HomeWidget.saveWidgetData<int>(
        'widget_primary_started_at_ms',
        primary.startedAt.millisecondsSinceEpoch,
      );
      await HomeWidget.saveWidgetData<double>(
        'widget_primary_unit_cost',
        primary.unitCost,
      );
      await HomeWidget.saveWidgetData<double>(
        'widget_base_saved',
        baseSaved,
      );
      await HomeWidget.saveWidgetData<int>(
        'widget_primary_resist_count',
        resistCount,
      );
      await HomeWidget.saveWidgetData<String>(
        'widget_emoji',
        primary.isTimer ? '🛡️' : '💪',
      );

      await HomeWidget.updateWidget(
        name: appWidgetProviderName,
        androidName: appWidgetProviderName,
      );
    } catch (e) {
      debugPrint('[WidgetService] updateWidget error: $e');
    }
  }
}
