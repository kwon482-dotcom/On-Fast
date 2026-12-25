import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'locale_service.dart';

enum PastelTheme {
  emerald(Color(0xFF10B981), Color(0xFFECFDF5)),
  indigo(Color(0xFF4F46E5), Color(0xFFEEF2FF)),
  peach(Color(0xFFF97316), Color(0xFFFFF7ED)),
  lavender(Color(0xFF8B5CF6), Color(0xFFF5F3FF));

  final Color primary;
  final Color lightBg;
  const PastelTheme(this.primary, this.lightBg);

  String get label => LocaleService.tr('color_$name');
}

enum AppFontSize {
  small(0.88),
  medium(1.0),
  large(1.15);

  final double scale;
  const AppFontSize(this.scale);

  String get label => LocaleService.tr('font_size_$name');
}

class AppSettings {
  static const String _prefHasSeenOnboardingKey = 'has_seen_onboarding';
  static const String _prefMaxSlotsKey = 'max_challenge_slots';
  static const String _prefDailyReminderEnabledKey = 'daily_reminder_enabled';
  static const String _prefDailyReminderHourKey = 'daily_reminder_hour';
  static const String _prefDailyReminderMinuteKey = 'daily_reminder_minute';
  static const String _prefUserNicknameKey = 'user_nickname';
  static const String _prefThemeModeKey = 'theme_mode';
  static const String _prefPastelThemeKey = 'pastel_theme';
  static const String _prefFontSizeKey = 'font_size_scale';
  static const String _prefCurrencyKey = 'currency_code';
  static const String _prefSoundEnabledKey = 'sound_enabled';
  static const String _prefVibrationEnabledKey = 'vibration_enabled';

  static const int defaultFreeSlots = 5;

  static final ValueNotifier<bool> hasSeenOnboarding = ValueNotifier<bool>(false);
  static final ValueNotifier<int> maxChallengeSlots =
      ValueNotifier<int>(defaultFreeSlots);
  static final ValueNotifier<int> dataVersion = ValueNotifier<int>(0);
  static final ValueNotifier<bool> dailyReminderEnabled =
      ValueNotifier<bool>(false);
  static final ValueNotifier<TimeOfDay> dailyReminderTime =
      ValueNotifier<TimeOfDay>(const TimeOfDay(hour: 21, minute: 0));
  static final ValueNotifier<String> userNickname = ValueNotifier<String>('');
  static final ValueNotifier<ThemeMode> themeMode =
      ValueNotifier<ThemeMode>(ThemeMode.system);
  static final ValueNotifier<PastelTheme> currentPastelTheme =
      ValueNotifier<PastelTheme>(PastelTheme.emerald);
  static final ValueNotifier<AppFontSize> appFontSize =
      ValueNotifier<AppFontSize>(AppFontSize.medium);
  static final ValueNotifier<String> currencyCode = ValueNotifier<String>('KRW');
  static final ValueNotifier<bool> soundEnabled = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> vibrationEnabled = ValueNotifier<bool>(true);

  static bool _hasCustomCurrency = false;

  static String defaultCurrencyForLang(String langCode) {
    switch (langCode) {
      case 'ja':
        return 'JPY';
      case 'en':
        return 'USD';
      default:
        return 'KRW';
    }
  }

  static Future<void> init({String initialLangCode = 'ko'}) async {
    final prefs = await SharedPreferences.getInstance();
    hasSeenOnboarding.value = prefs.getBool(_prefHasSeenOnboardingKey) ?? false;
    maxChallengeSlots.value = prefs.getInt(_prefMaxSlotsKey) ?? defaultFreeSlots;
    dailyReminderEnabled.value =
        prefs.getBool(_prefDailyReminderEnabledKey) ?? false;
    final hour = prefs.getInt(_prefDailyReminderHourKey) ?? 21;
    final minute = prefs.getInt(_prefDailyReminderMinuteKey) ?? 0;
    dailyReminderTime.value = TimeOfDay(hour: hour, minute: minute);
    userNickname.value = prefs.getString(_prefUserNicknameKey) ?? '';

    final savedCurrency = prefs.getString(_prefCurrencyKey);
    if (savedCurrency != null && savedCurrency.isNotEmpty) {
      currencyCode.value = savedCurrency;
      _hasCustomCurrency = true;
    } else {
      currencyCode.value = defaultCurrencyForLang(initialLangCode);
      _hasCustomCurrency = false;
    }

    soundEnabled.value = prefs.getBool(_prefSoundEnabledKey) ?? true;
    vibrationEnabled.value = prefs.getBool(_prefVibrationEnabledKey) ?? true;

    final fontStr = prefs.getString(_prefFontSizeKey) ?? 'medium';
    appFontSize.value = AppFontSize.values.firstWhere(
      (e) => e.name == fontStr,
      orElse: () => AppFontSize.medium,
    );

    final modeStr = prefs.getString(_prefThemeModeKey) ?? 'system';
    if (modeStr == 'dark') {
      themeMode.value = ThemeMode.dark;
    } else if (modeStr == 'light') {
      themeMode.value = ThemeMode.light;
    } else {
      themeMode.value = ThemeMode.system;
    }

    final themeStr = prefs.getString(_prefPastelThemeKey) ?? 'emerald';
    currentPastelTheme.value = PastelTheme.values.firstWhere(
      (e) => e.name == themeStr,
      orElse: () => PastelTheme.emerald,
    );
  }

  static Future<void> setHasSeenOnboarding(bool seen) async {
    hasSeenOnboarding.value = seen;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefHasSeenOnboardingKey, seen);
  }

  static Future<void> expandSlot() async {
    maxChallengeSlots.value += 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefMaxSlotsKey, maxChallengeSlots.value);
  }

  static Future<void> setDailyReminderEnabled(bool enabled) async {
    dailyReminderEnabled.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDailyReminderEnabledKey, enabled);
  }

  static Future<void> setDailyReminderTime(TimeOfDay time) async {
    dailyReminderTime.value = time;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefDailyReminderHourKey, time.hour);
    await prefs.setInt(_prefDailyReminderMinuteKey, time.minute);
  }

  static Future<void> setUserNickname(String nickname) async {
    userNickname.value = nickname;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUserNicknameKey, nickname);
    notifyDataChanged();
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeModeKey, mode.name);
  }

  static Future<void> setPastelTheme(PastelTheme theme) async {
    currentPastelTheme.value = theme;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefPastelThemeKey, theme.name);
    notifyDataChanged();
  }

  static Future<void> setFontSize(AppFontSize size) async {
    appFontSize.value = size;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefFontSizeKey, size.name);
    notifyDataChanged();
  }

  static Future<void> setCurrencyCode(String code) async {
    _hasCustomCurrency = true;
    currencyCode.value = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCurrencyKey, code);
    notifyDataChanged();
  }

  static void syncCurrencyIfNotCustom(String langCode) {
    if (!_hasCustomCurrency) {
      currencyCode.value = defaultCurrencyForLang(langCode);
    }
  }

  static Future<void> setSoundEnabled(bool enabled) async {
    soundEnabled.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefSoundEnabledKey, enabled);
  }

  static Future<void> setVibrationEnabled(bool enabled) async {
    vibrationEnabled.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefVibrationEnabledKey, enabled);
  }

  static void notifyDataChanged() {
    dataVersion.value += 1;
  }
}
