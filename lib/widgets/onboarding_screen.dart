import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_settings.dart';
import '../services/locale_service.dart';
import '../services/notification_service.dart';
import 'circular_progress_ring.dart';

/// 4페이지 다국어 온보딩 (광고 100% 차단)
class OnboardingScreen extends StatefulWidget {
  final bool isReviewMode;
  final VoidCallback? onFinish;

  const OnboardingScreen({
    super.key,
    this.isReviewMode = false,
    this.onFinish,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const int _slideCount = 4;

  Future<void> _complete() async {
    if (widget.isReviewMode) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final granted = await NotificationService.requestPermission();
    await AppSettings.setDailyReminderEnabled(granted);
    if (granted) {
      await NotificationService.refreshAllNotifications();
    }
    await AppSettings.setHasSeenOnboarding(true);
    widget.onFinish?.call();
  }

  void _next() {
    if (_currentPage < _slideCount - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _complete();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;

    final slides = [
      _SlideData(
        title: LocaleService.tr('onb_title_1'),
        desc: LocaleService.tr('onb_desc_1'),
        color: const Color(0xFF10B981),
        visual: CircularProgressRing(
          progress: 0.72,
          color: const Color(0xFF10B981),
          isDark: isDark,
          maxSize: 185,
          strokeWidth: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.timer_rounded, color: Color(0xFF10B981), size: 32),
              const SizedBox(height: 6),
              Text(
                '12:04:32',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
      _SlideData(
        title: LocaleService.tr('onb_title_2'),
        desc: LocaleService.tr('onb_desc_2'),
        color: const Color(0xFF06B6D4),
        visual: CircularProgressRing(
          progress: 0.85,
          color: const Color(0xFF06B6D4),
          isDark: isDark,
          maxSize: 185,
          strokeWidth: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '85%',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '1d → 3d → 7d → 30d',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF06B6D4),
                ),
              ),
            ],
          ),
        ),
      ),
      _SlideData(
        title: LocaleService.tr('onb_title_3'),
        desc: LocaleService.tr('onb_desc_3'),
        color: const Color(0xFF4F46E5),
        visual: Container(
          width: 185,
          height: 185,
          decoration: BoxDecoration(
            color: const Color(0xFF4F46E5).withValues(alpha: isDark ? 0.18 : 0.10),
            shape: BoxShape.circle,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.shield_rounded, color: Color(0xFF4F46E5), size: 54),
              const SizedBox(height: 8),
              Text(
                '+ ₩20,000',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
      _SlideData(
        title: LocaleService.tr('onb_title_4'),
        desc: LocaleService.tr('onb_desc_4'),
        color: const Color(0xFFF97316),
        visual: Container(
          width: 185,
          height: 185,
          decoration: BoxDecoration(
            color: const Color(0xFFF97316).withValues(alpha: isDark ? 0.18 : 0.10),
            shape: BoxShape.circle,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.emoji_events_rounded, color: Color(0xFFF97316), size: 54),
              const SizedBox(height: 8),
              Text(
                'TOP 3',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        automaticallyImplyLeading: false,
        actions: [
          if (widget.isReviewMode)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            )
          else if (_currentPage < _slideCount - 1)
            TextButton(
              onPressed: _complete,
              child: Text(
                LocaleService.tr('btn_skip'),
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slideCount,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemBuilder: (context, index) {
                  final s = slides[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(height: 200, child: Center(child: s.visual)),
                        const SizedBox(height: 36),
                        Text(
                          s.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            height: 1.32,
                            letterSpacing: -0.4,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          s.desc,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.55,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _slideCount,
                      (idx) => AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: _currentPage == idx ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _currentPage == idx
                              ? primary
                              : (isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        _currentPage == _slideCount - 1
                            ? (widget.isReviewMode
                                ? LocaleService.tr('btn_close')
                                : LocaleService.tr('btn_start'))
                            : LocaleService.tr('btn_next'),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideData {
  final String title;
  final String desc;
  final Color color;
  final Widget visual;

  const _SlideData({
    required this.title,
    required this.desc,
    required this.color,
    required this.visual,
  });
}
