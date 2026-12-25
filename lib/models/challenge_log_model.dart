class ChallengeLogModel {
  static const String typeResisted = 'resisted';
  static const String typeRelapsed = 'relapsed';

  final int? id;
  final int challengeId;
  final String dateStr; // YYYY-MM-DD
  final String eventType; // 'resisted' | 'relapsed'
  final double savedAmount;
  final int durationSeconds;
  final String? memo;
  final DateTime createdAt;

  ChallengeLogModel({
    this.id,
    required this.challengeId,
    required this.dateStr,
    required this.eventType,
    this.savedAmount = 0.0,
    this.durationSeconds = 0,
    this.memo,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isResisted => eventType == typeResisted;
  bool get isRelapsed => eventType == typeRelapsed;

  ChallengeLogModel copyWith({
    int? id,
    int? challengeId,
    String? dateStr,
    String? eventType,
    double? savedAmount,
    int? durationSeconds,
    String? memo,
    DateTime? createdAt,
  }) {
    return ChallengeLogModel(
      id: id ?? this.id,
      challengeId: challengeId ?? this.challengeId,
      dateStr: dateStr ?? this.dateStr,
      eventType: eventType ?? this.eventType,
      savedAmount: savedAmount ?? this.savedAmount,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      memo: memo ?? this.memo,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'challenge_id': challengeId,
      'date_str': dateStr,
      'event_type': eventType,
      'saved_amount': savedAmount,
      'duration_seconds': durationSeconds,
      'memo': memo,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory ChallengeLogModel.fromMap(Map<String, dynamic> map) {
    final createdRaw = map['created_at'] as String?;
    final typeRaw = (map['event_type'] as String?) ?? typeResisted;
    return ChallengeLogModel(
      id: (map['id'] as num?)?.toInt(),
      challengeId: (map['challenge_id'] as num?)?.toInt() ?? 0,
      dateStr: (map['date_str'] as String?) ?? '',
      eventType: typeRaw == typeRelapsed ? typeRelapsed : typeResisted,
      savedAmount: (map['saved_amount'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: (map['duration_seconds'] as num?)?.toInt() ?? 0,
      memo: map['memo'] as String?,
      createdAt: (createdRaw != null ? DateTime.tryParse(createdRaw) : null) ??
          DateTime.now(),
    );
  }
}
