import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/app_settings.dart';
import '../services/exit_ad_service.dart';
import '../services/locale_service.dart';
import '../services/notification_service.dart';
import '../services/rewarded_ad_service.dart';
import '../services/update_service.dart';
import '../services/widget_service.dart';
import '../widgets/ad_banner_widget.dart';
import 'analytics_screen.dart';
import 'challenge_manage_screen.dart';
import 'home_dashboard_screen.dart';
import 'settings_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  late final PageController _pageController;
  String _currentDateStr = '';
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController(initialPage: _currentIndex);
    _currentDateStr = _todayStr();
    _scheduleMidnightCheck();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        UpdateService.checkForUpdate(context);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  String _todayStr() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  void _scheduleMidnightCheck() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 0, 0, 1);
    _midnightTimer = Timer(tomorrow.difference(now), () {
      if (mounted) {
        _checkDateChange();
        _scheduleMidnightCheck();
      }
    });
  }

  void _checkDateChange() {
    final today = _todayStr();
    if (_currentDateStr != today) {
      _currentDateStr = today;
      AppSettings.notifyDataChanged();
      WidgetService.updateWidget();
      NotificationService.refreshAllNotifications();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkDateChange();
      _scheduleMidnightCheck();
      RewardedAdService.preloadAd();
      ExitAdService.preloadAd();
      NotificationService.refreshAllNotifications();
      WidgetService.updateWidget();
    }
  }

  void _onTabTapped(int index) {
    _checkDateChange();
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeInOut,
    );
  }

  void _onPageChanged(int index) {
    _checkDateChange();
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleService.currentLocale,
      builder: (context, _, _) {
        return PopScope(
          canPop: !isAndroid,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (_currentIndex != 0) {
              _onTabTapped(0);
              return;
            }
            if (isAndroid) {
              await ExitAdService.showExitDialog(context);
            }
          },
          child: Scaffold(
            body: SafeArea(
              top: false,
              bottom: false,
              child: Column(
                children: [
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: _onPageChanged,
                      children: [
                        HomeDashboardScreen(
                          onNavigateToManage: () => _onTabTapped(2),
                        ),
                        const AnalyticsScreen(),
                        const ChallengeManageScreen(),
                        const SettingsScreen(),
                      ],
                    ),
                  ),
                  const AdBannerWidget(),
                ],
              ),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: _onTabTapped,
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.shield_outlined, size: 22),
                  selectedIcon: const Icon(Icons.shield_rounded, size: 22),
                  label: LocaleService.tr('nav_home'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.grid_view_rounded, size: 21),
                  selectedIcon: const Icon(Icons.grid_view_sharp, size: 21),
                  label: LocaleService.tr('nav_analytics'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.format_list_bulleted_rounded, size: 22),
                  selectedIcon:
                      const Icon(Icons.format_list_bulleted_rounded, size: 22),
                  label: LocaleService.tr('nav_manage'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.settings_outlined, size: 21),
                  selectedIcon: const Icon(Icons.settings_rounded, size: 21),
                  label: LocaleService.tr('nav_settings'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
