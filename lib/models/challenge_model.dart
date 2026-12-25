import 'package:flutter/material.dart';

class ChallengeModel {
  static const String modeTimer = 'timer';
  static const String modeCounter = 'counter';

  final int? id;
  final String title;
  final String trackingMode; // 'timer' | 'counter'
  final DateTime startedAt;
  final int bestDurationSeconds;
  final double unitCost;
  final int? alarmHour;
  final int? alarmMinute;
  final int colorValue;
  final int iconCodePoint;
  final bool isActive;
  final int orderIndex;
  final DateTime createdAt;

  ChallengeModel({
    this.id,
    required this.title,
    this.trackingMode = modeTimer,
    DateTime? startedAt,
    this.bestDurationSeconds = 0,
    this.unitCost = 0.0,
    this.alarmHour,
    this.alarmMinute,
    this.colorValue = 0xFF10B981,
    this.iconCodePoint = 0xe55d, // shield_rounded fallback
    this.isActive = true,
    this.orderIndex = 0,
    DateTime? createdAt,
  })  : startedAt = startedAt ?? DateTime.now(),
        createdAt = createdAt ?? DateTime.now();

  bool get isTimer => trackingMode == modeTimer;
  bool get isCounter => trackingMode == modeCounter;

  Color get color => Color(colorValue);

  bool get hasAlarm => alarmHour != null && alarmMinute != null;

  String get formattedAlarmTime {
    if (!hasAlarm) return '';
    return '${alarmHour!.toString().padLeft(2, '0')}:${alarmMinute!.toString().padLeft(2, '0')}';
  }

  ChallengeModel copyWith({
    int? id,
    String? title,
    String? trackingMode,
    DateTime? startedAt,
    int? bestDurationSeconds,
    double? unitCost,
    int? alarmHour,
    int? alarmMinute,
    bool clearAlarm = false,
    int? colorValue,
    int? iconCodePoint,
    bool? isActive,
    int? orderIndex,
    DateTime? createdAt,
  }) {
    return ChallengeModel(
      id: id ?? this.id,
      title: title ?? this.title,
      trackingMode: trackingMode ?? this.trackingMode,
      startedAt: startedAt ?? this.startedAt,
      bestDurationSeconds: bestDurationSeconds ?? this.bestDurationSeconds,
      unitCost: unitCost ?? this.unitCost,
      alarmHour: clearAlarm ? null : (alarmHour ?? this.alarmHour),
      alarmMinute: clearAlarm ? null : (alarmMinute ?? this.alarmMinute),
      colorValue: colorValue ?? this.colorValue,
      iconCodePoint: iconCodePoint ?? this.iconCodePoint,
      isActive: isActive ?? this.isActive,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'tracking_mode': trackingMode,
      'started_at': startedAt.toIso8601String(),
      'best_duration_seconds': bestDurationSeconds,
      'unit_cost': unitCost,
      'alarm_hour': alarmHour,
      'alarm_minute': alarmMinute,
      'color_value': colorValue,
      'icon_code_point': iconCodePoint,
      'is_active': isActive ? 1 : 0,
      'order_index': orderIndex,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory ChallengeModel.fromMap(Map<String, dynamic> map) {
    final startedRaw = map['started_at'] as String?;
    final createdRaw = map['created_at'] as String?;
    final modeRaw = (map['tracking_mode'] as String?) ?? modeTimer;
    return ChallengeModel(
      id: (map['id'] as num?)?.toInt(),
      title: (map['title'] as String?) ?? '',
      trackingMode: modeRaw == modeCounter ? modeCounter : modeTimer,
      startedAt: (startedRaw != null ? DateTime.tryParse(startedRaw) : null) ??
          DateTime.now(),
      bestDurationSeconds: (map['best_duration_seconds'] as num?)?.toInt() ?? 0,
      unitCost: (map['unit_cost'] as num?)?.toDouble() ?? 0.0,
      alarmHour: (map['alarm_hour'] as num?)?.toInt(),
      alarmMinute: (map['alarm_minute'] as num?)?.toInt(),
      colorValue: (map['color_value'] as num?)?.toInt() ?? 0xFF10B981,
      iconCodePoint: (map['icon_code_point'] as num?)?.toInt() ?? 0xe55d,
      isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
      orderIndex: (map['order_index'] as num?)?.toInt() ?? 0,
      createdAt: (createdRaw != null ? DateTime.tryParse(createdRaw) : null) ??
          DateTime.now(),
    );
  }
}

/// Safe Material Icon lookup so icon rendering stays tree-shake friendly.
class ChallengeIcons {
  static const List<IconData> available = [
    Icons.shield_rounded,
    Icons.smoke_free_rounded,
    Icons.no_drinks_rounded,
    Icons.no_food_rounded,
    Icons.delivery_dining_rounded,
    Icons.shopping_bag_outlined,
    Icons.schedule_rounded,
    Icons.phonelink_erase_rounded,
    Icons.local_cafe_rounded,
    Icons.savings_rounded,
  ];

  static const List<Color> availableColors = [
    Color(0xFF10B981), // Emerald
    Color(0xFF06B6D4), // Cyan
    Color(0xFF4F46E5), // Indigo
    Color(0xFF8B5CF6), // Violet
    Color(0xFFF97316), // Orange
    Color(0xFFEC4899), // Pink
    Color(0xFFEF4444), // Coral Red
    Color(0xFF0EA5E9), // Sky
  ];

  static IconData fromCodePoint(int codePoint) {
    for (final icon in available) {
      if (icon.codePoint == codePoint) return icon;
    }
    return Icons.shield_rounded;
  }
}
