import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Google AdMob 보상형 광고 서비스 (슬롯 확장용)
/// - Android Release: 참았니_슬롯추가 정식 단위 ID
/// - Debug & iOS: Google 공식 테스트 단위 ID
/// - TODO: 추후 Unity Ads 폴백 및 iOS 정식 ID 연동 가능
class RewardedAdService {
  static RewardedAd? _rewardedAd;
  static bool _isLoading = false;

  static String get _adUnitId {
    if (kIsWeb) return '';
    if (kReleaseMode && Platform.isAndroid) {
      return 'ca-app-pub-4701087745821757/3875639437';
    }
    return Platform.isAndroid
        ? 'ca-app-pub-3940256099942544/5224354917'
        : 'ca-app-pub-3940256099942544/1712485313';
  }

  static Future<void> init() async {
    if (kIsWeb) return;
    preloadAd();
  }

  static void preloadAd() {
    if (kIsWeb || _rewardedAd != null || _isLoading) return;
    _isLoading = true;

    try {
      RewardedAd.load(
        adUnitId: _adUnitId,
        request: AdRequest(nonPersonalizedAds: !kIsWeb && Platform.isIOS),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _rewardedAd = ad;
            _isLoading = false;
            debugPrint('[RewardedAdService] preloaded');
          },
          onAdFailedToLoad: (error) {
            _rewardedAd = null;
            _isLoading = false;
            debugPrint('[RewardedAdService] load failed: $error');
          },
        ),
      );
    } catch (e) {
      _isLoading = false;
      debugPrint('[RewardedAdService] preload exception: $e');
    }
  }

  static bool get isAdReady => _rewardedAd != null;

  static Future<void> showRewardedAd({
    required VoidCallback onRewarded,
    VoidCallback? onDismissed,
    VoidCallback? onFailed,
  }) async {
    if (kIsWeb) {
      onRewarded();
      return;
    }

    final ad = _rewardedAd;
    if (ad == null) {
      preloadAd();
      if (onFailed != null) {
        onFailed();
      } else {
        onRewarded();
      }
      return;
    }

    bool earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _rewardedAd = null;
        preloadAd();
        if (earned) onRewarded();
        onDismissed?.call();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('[RewardedAdService] show failed: $error');
        ad.dispose();
        _rewardedAd = null;
        preloadAd();
        if (onFailed != null) {
          onFailed();
        } else {
          onRewarded();
        }
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (ad, reward) {
          earned = true;
        },
      );
    } catch (e) {
      debugPrint('[RewardedAdService] ad.show exception: $e');
      ad.dispose();
      _rewardedAd = null;
      preloadAd();
      if (onFailed != null) {
        onFailed();
      } else {
        onRewarded();
      }
    }
  }
}
