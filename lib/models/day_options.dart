class DayOptions {
  final bool smartWorking;
  final bool lunchBreakEnabled;
  final bool holiday;

  const DayOptions({
    this.smartWorking = false,
    this.lunchBreakEnabled = true,
    this.holiday = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'smartWorking': smartWorking,
      'lunchBreakEnabled': lunchBreakEnabled,
      'holiday': holiday,
    };
  }

  factory DayOptions.fromJson(Map<String, dynamic> json) {
    return DayOptions(
      smartWorking: json['smartWorking'] as bool? ?? false,
      lunchBreakEnabled: json['lunchBreakEnabled'] as bool? ?? true,
      holiday: json['holiday'] as bool? ?? false,
    );
  }

  DayOptions copyWith({
    bool? smartWorking,
    bool? lunchBreakEnabled,
    bool? holiday,
  }) {
    return DayOptions(
      smartWorking: smartWorking ?? this.smartWorking,
      lunchBreakEnabled: lunchBreakEnabled ?? this.lunchBreakEnabled,
      holiday: holiday ?? this.holiday,
    );
  }
}
