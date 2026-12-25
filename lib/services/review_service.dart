import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReviewService {
  static final InAppReview _inAppReview = InAppReview.instance;
  static const String _prefHasRequestedKey = 'has_requested_in_app_review';

  /// 3일 스프린트 달성 또는 유혹 방어 3회 이상 달성 시 1회 자연스럽게 리뷰 요청
  static Future<void> maybeRequestReview({
    required int maxStreakDays,
    required int totalResistedCount,
  }) async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefHasRequestedKey) ?? false) return;

      if (maxStreakDays >= 3 || totalResistedCount >= 3) {
        if (await _inAppReview.isAvailable()) {
          await Future.delayed(const Duration(milliseconds: 500));
          await _inAppReview.requestReview();
          await prefs.setBool(_prefHasRequestedKey, true);
        }
      }
    } catch (e) {
      debugPrint('[ReviewService] requestReview error: $e');
    }
  }

  static Future<void> openStoreListing() async {
    try {
      await _inAppReview.openStoreListing();
    } catch (e) {
      debugPrint('[ReviewService] openStoreListing error: $e');
    }
  }
}
