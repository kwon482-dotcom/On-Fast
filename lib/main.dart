import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'screens/main_navigation_screen.dart';
import 'services/app_settings.dart';
import 'services/exit_ad_service.dart';
import 'services/locale_service.dart';
import 'services/notification_service.dart';
import 'services/rewarded_ad_service.dart';
import 'services/sound_service.dart';
import 'services/widget_service.dart';
import 'widgets/onboarding_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final langCode = await LocaleService.init();
    await AppSettings.init(initialLangCode: langCode);
    await SoundService.init();
    await NotificationService.init();

    if (!kIsWeb) {
      await MobileAds.instance.initialize();
      await RewardedAdService.init();
      ExitAdService.preloadAd();
    }

    await NotificationService.refreshAllNotifications();
    await WidgetService.updateWidget();
  } catch (e) {
    debugPrint('[Main] Init error: $e');
  }

  runApp(const OnFastApp());
}

class OnFastApp extends StatelessWidget {
  const OnFastApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleService.currentLocale,
      builder: (context, locale, _) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: AppSettings.themeMode,
          builder: (context, themeMode, _) {
            return ValueListenableBuilder<PastelTheme>(
              valueListenable: AppSettings.currentPastelTheme,
              builder: (context, pastel, _) {
                return ValueListenableBuilder<AppFontSize>(
                  valueListenable: AppSettings.appFontSize,
                  builder: (context, fontSize, _) {
                    return MaterialApp(
                      title: LocaleService.tr('app_name'),
                      debugShowCheckedModeBanner: false,
                      locale: locale,
                      builder: (context, child) {
                        return MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            textScaler: TextScaler.linear(fontSize.scale),
                          ),
                          child: child ?? const SizedBox(),
                        );
                      },
                      supportedLocales: const [
                        Locale('ko'),
                        Locale('ja'),
                        Locale('en'),
                      ],
                      localizationsDelegates: const [
                        GlobalMaterialLocalizations.delegate,
                        GlobalWidgetsLocalizations.delegate,
                        GlobalCupertinoLocalizations.delegate,
                      ],
                      themeMode: themeMode,
                      theme: ThemeData(
                        useMaterial3: true,
                        colorScheme: ColorScheme.fromSeed(
                          seedColor: pastel.primary,
                          primary: pastel.primary,
                          surface: Colors.white,
                          brightness: Brightness.light,
                        ),
                        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
                        cardColor: Colors.white,
                        cardTheme: const CardThemeData(
                          color: Colors.white,
                          elevation: 0,
                        ),
                        appBarTheme: const AppBarTheme(
                          backgroundColor: Colors.white,
                          elevation: 0,
                          scrolledUnderElevation: 0,
                          iconTheme: IconThemeData(color: Color(0xFF0F172A)),
                          titleTextStyle: TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        navigationBarTheme: NavigationBarThemeData(
                          backgroundColor: Colors.white,
                          indicatorColor: pastel.lightBg,
                          iconTheme: WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return IconThemeData(color: pastel.primary);
                            }
                            return const IconThemeData(color: Color(0xFF64748B));
                          }),
                          labelTextStyle:
                              WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return TextStyle(
                                color: pastel.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              );
                            }
                            return const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            );
                          }),
                        ),
                      ),
                      darkTheme: ThemeData(
                        useMaterial3: true,
                        colorScheme: ColorScheme.fromSeed(
                          seedColor: pastel.primary,
                          primary: pastel.primary,
                          surface: const Color(0xFF1E293B),
                          brightness: Brightness.dark,
                        ),
                        scaffoldBackgroundColor: const Color(0xFF0F172A),
                        cardColor: const Color(0xFF1E293B),
                        cardTheme: const CardThemeData(
                          color: Color(0xFF1E293B),
                          elevation: 0,
                        ),
                        appBarTheme: const AppBarTheme(
                          backgroundColor: Color(0xFF0F172A),
                          elevation: 0,
                          scrolledUnderElevation: 0,
                          iconTheme: IconThemeData(color: Colors.white),
                          titleTextStyle: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        navigationBarTheme: NavigationBarThemeData(
                          backgroundColor: const Color(0xFF1E293B),
                          indicatorColor: pastel.primary.withValues(alpha: 0.25),
                          iconTheme: WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return IconThemeData(color: pastel.primary);
                            }
                            return const IconThemeData(color: Color(0xFF94A3B8));
                          }),
                          labelTextStyle:
                              WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              );
                            }
                            return const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            );
                          }),
                        ),
                      ),
                      home: ValueListenableBuilder<bool>(
                        valueListenable: AppSettings.hasSeenOnboarding,
                        builder: (context, hasSeen, _) {
                          if (!hasSeen) {
                            return const OnboardingScreen();
                          }
                          return const MainNavigationScreen();
                        },
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
