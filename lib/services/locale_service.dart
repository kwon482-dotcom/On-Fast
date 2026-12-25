import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_settings.dart';
import 'database_service.dart';
import 'i18n/en.dart';
import 'i18n/ja.dart';
import 'i18n/ko.dart';

class LocaleService {
  static const String _prefLangKey = 'selected_language_code';

  static final ValueNotifier<Locale> currentLocale =
      ValueNotifier<Locale>(const Locale('ko'));

  static final Map<String, Map<String, String>> _localizedValues = {
    'ko': koTranslations,
    'ja': jaTranslations,
    'en': enTranslations,
  };

  static Future<String> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCode = prefs.getString(_prefLangKey);

    if (savedCode != null && _localizedValues.containsKey(savedCode)) {
      currentLocale.value = Locale(savedCode);
    } else {
      final deviceLocale = ui.PlatformDispatcher.instance.locale;
      if (deviceLocale.languageCode == 'ja') {
        currentLocale.value = const Locale('ja');
      } else if (deviceLocale.languageCode == 'en') {
        currentLocale.value = const Locale('en');
      } else {
        currentLocale.value = const Locale('ko');
      }
    }

    return currentLocale.value.languageCode;
  }

  static Future<void> changeLocale(String languageCode) async {
    if (!_localizedValues.containsKey(languageCode)) return;
    currentLocale.value = Locale(languageCode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLangKey, languageCode);
    AppSettings.syncCurrencyIfNotCustom(languageCode);
    await DatabaseService.syncDefaultChallengesLanguage(languageCode);
    AppSettings.notifyDataChanged();
  }

  static String tr(String key, [Map<String, String>? params]) {
    final lang = currentLocale.value.languageCode;
    String text =
        _localizedValues[lang]?[key] ?? _localizedValues['ko']?[key] ?? key;
    if (params != null) {
      params.forEach((k, v) {
        text = text.replaceAll('{$k}', v);
      });
    }
    return text;
  }

  static String formatVocative(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '';
    final lang = currentLocale.value.languageCode;
    if (lang == 'ko') {
      final lastCode = trimmed.codeUnitAt(trimmed.length - 1);
      if (lastCode >= 0xAC00 && lastCode <= 0xD7A3) {
        final hasJongseong = (lastCode - 0xAC00) % 28 > 0;
        return hasJongseong ? '$trimmed아' : '$trimmed야';
      }
      return '$trimmed야';
    } else if (lang == 'ja') {
      return '$trimmedさん';
    } else {
      return 'Hey $trimmed';
    }
  }
}
