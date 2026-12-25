import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';

/// 효과음 및 햅틱 피드백 서비스 (on-timer 사운드 감성 이식).
/// 유혹 방어 성공·마일스톤 달성 시 즉각적이고 기분 좋은 피드백을 제공합니다.
class SoundService {
  static final AudioPlayer _resistPlayer = AudioPlayer();
  static final AudioPlayer _milestonePlayer = AudioPlayer();
  static bool _isInitialized = false;

  static const String _resistAsset = 'sounds/chime_finish.mp3';
  static const String _milestoneAsset = 'sounds/happy_bells_finish.mp3';
  static const String _tapAsset = 'sounds/tick_soft.wav';
  static const String _previewAsset = 'sounds/marimba_finish.mp3';

  static Future<void> init() async {
    if (_isInitialized || kIsWeb) return;
    _isInitialized = true;

    final audioContext = AudioContext(
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers},
      ),
      android: const AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: false,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gainTransientMayDuck,
      ),
    );

    try {
      await _resistPlayer.setAudioContext(audioContext);
      await _resistPlayer.setReleaseMode(ReleaseMode.stop);
      await _milestonePlayer.setAudioContext(audioContext);
      await _milestonePlayer.setReleaseMode(ReleaseMode.stop);
      await AudioCache.instance.loadAll([
        _resistAsset,
        _milestoneAsset,
        _tapAsset,
        _previewAsset,
      ]);
    } catch (e) {
      debugPrint('[SoundService] init warning: $e');
    }
  }

  /// "지금 유혹 참았다!" 버튼 피드백
  static Future<void> playResistSuccess() async {
    if (AppSettings.vibrationEnabled.value) {
      await HapticFeedback.lightImpact();
      await Future.delayed(const Duration(milliseconds: 60));
      await HapticFeedback.mediumImpact();
    }
    if (AppSettings.soundEnabled.value) {
      await _playAsset(_resistPlayer, _resistAsset);
    }
  }

  /// 마일스톤 돌파 시 축하 팡파레 피드백
  static Future<void> playMilestoneCelebration() async {
    if (AppSettings.vibrationEnabled.value) {
      await HapticFeedback.lightImpact();
      await Future.delayed(const Duration(milliseconds: 65));
      await HapticFeedback.mediumImpact();
      await Future.delayed(const Duration(milliseconds: 80));
      await HapticFeedback.heavyImpact();
    }
    if (AppSettings.soundEnabled.value) {
      await _playAsset(_milestonePlayer, _milestoneAsset);
    }
  }

  /// 실패/리셋 확인 시 묵직한 피드백
  static Future<void> playRelapseFeedback() async {
    if (AppSettings.vibrationEnabled.value) {
      await HapticFeedback.heavyImpact();
    }
  }

  /// 가벼운 UI 틱 피드백
  static Future<void> playTap() async {
    if (AppSettings.vibrationEnabled.value) {
      await HapticFeedback.selectionClick();
    }
  }

  /// 설정 화면 효과음 미리듣기
  static Future<void> playPreview() async {
    await _playAsset(_resistPlayer, _previewAsset);
  }

  static Future<void> _playAsset(AudioPlayer player, String assetPath) async {
    if (kIsWeb) return;
    try {
      await player.stop();
      await player.play(AssetSource(assetPath));
    } catch (e) {
      debugPrint('[SoundService] play error ($assetPath): $e');
    }
  }
}
