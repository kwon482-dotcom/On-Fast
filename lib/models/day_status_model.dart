class DayStatusModel {
  final String dateStr;
  final int resistedCount;
  final int relapsedCount;
  final double savedAmount;
  final bool hasCleanTimerDay;

  const DayStatusModel({
    required this.dateStr,
    this.resistedCount = 0,
    this.relapsedCount = 0,
    this.savedAmount = 0.0,
    this.hasCleanTimerDay = false,
  });

  bool get hasSuccess => resistedCount > 0 || hasCleanTimerDay;
  bool get hasRelapse => relapsedCount > 0;
  bool get hasActivity => hasSuccess || hasRelapse;
  bool get isCleanSuccessDay => hasSuccess && !hasRelapse;

  DayStatusModel copyWith({
    int? resistedCount,
    int? relapsedCount,
    double? savedAmount,
    bool? hasCleanTimerDay,
  }) {
    return DayStatusModel(
      dateStr: dateStr,
      resistedCount: resistedCount ?? this.resistedCount,
      relapsedCount: relapsedCount ?? this.relapsedCount,
      savedAmount: savedAmount ?? this.savedAmount,
      hasCleanTimerDay: hasCleanTimerDay ?? this.hasCleanTimerDay,
    );
  }
}
