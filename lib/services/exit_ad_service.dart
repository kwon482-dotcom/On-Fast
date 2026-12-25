import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../widgets/exit_ad_dialog.dart';

/// Android 종료 확인 네이티브 광고 서비스
/// - Android Release: 참았니_종료 정식 네이티브 고급형 단위 ID
/// - Debug: Google 공식 테스트 네이티브 단위 ID
class ExitAdService {
  static NativeAd? _nativeAd;
  static bool _isLoaded = false;
  static bool _isLoading = false;

  static String get _adUnitId {
    if (kIsWeb || !Platform.isAndroid) return '';
    if (kReleaseMode) {
      return 'ca-app-pub-4701087745821757/4074629186';
    }
    return 'ca-app-pub-3940256099942544/2247696110';
  }

  static void preloadAd() {
    if (kIsWeb || !Platform.isAndroid) return;
    if (_nativeAd != null || _isLoading) return;

    _isLoading = true;
    _nativeAd = NativeAd(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          _isLoaded = true;
          _isLoading = false;
          debugPrint('[ExitAdService] native ad loaded');
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('[ExitAdService] native ad failed: $error');
          _isLoaded = false;
          _isLoading = false;
          ad.dispose();
          _nativeAd = null;
        },
      ),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
        mainBackgroundColor: Colors.white,
        cornerRadius: 12.0,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: const Color(0xFF10B981),
          style: NativeTemplateFontStyle.bold,
          size: 15.0,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF0F172A),
          style: NativeTemplateFontStyle.bold,
          size: 15.0,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF64748B),
          size: 13.0,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF94A3B8),
          size: 12.0,
        ),
      ),
    )..load();
  }

  static NativeAd? consumeAd() {
    if (!_isLoaded || _nativeAd == null) return null;
    final ad = _nativeAd;
    _nativeAd = null;
    _isLoaded = false;
    _isLoading = false;
    return ad;
  }

  static Future<void> showExitDialog(BuildContext context) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final ad = consumeAd();
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => ExitAdDialog(nativeAd: ad),
    );
    preloadAd();
  }
}
