class WorkSettings {
  /// Work duration in minutes per weekday (1=Monday, 7=Sunday)
  final Map<int, int> workMinutesPerDay;

  /// Which days are working days (1=Monday, 7=Sunday)
  final Set<int> workingDays;

  /// Default lunch break enabled per weekday (1=Monday, 7=Sunday)
  final Map<int, bool> lunchBreakDefaultPerDay;

  /// Minimum lunch break in minutes
  final int minLunchBreakMinutes;

  /// Maximum lunch break in minutes
  final int maxLunchBreakMinutes;

  const WorkSettings({
    this.workMinutesPerDay = const {
      1: 480, // Monday 8h
      2: 480, // Tuesday 8h
      3: 480, // Wednesday 8h
      4: 480, // Thursday 8h
      5: 360, // Friday 6h
    },
    this.workingDays = const {1, 2, 3, 4, 5},
    this.lunchBreakDefaultPerDay = const {
      1: true,
      2: true,
      3: true,
      4: true,
      5: true,
    },
    this.minLunchBreakMinutes = 30,
    this.maxLunchBreakMinutes = 120,
  });

  int workMinutesFor(DateTime date) {
    final weekday = date.weekday; // 1=Monday, 7=Sunday
    return workMinutesPerDay[weekday] ?? 0;
  }

  Duration workDurationFor(DateTime date) {
    return Duration(minutes: workMinutesFor(date));
  }

  bool isWorkingDay(DateTime date) {
    return workingDays.contains(date.weekday);
  }

  bool lunchBreakDefaultFor(DateTime date) {
    return lunchBreakDefaultPerDay[date.weekday] ?? true;
  }

  WorkSettings copyWith({
    Map<int, int>? workMinutesPerDay,
    Set<int>? workingDays,
    Map<int, bool>? lunchBreakDefaultPerDay,
    int? minLunchBreakMinutes,
    int? maxLunchBreakMinutes,
  }) {
    return WorkSettings(
      workMinutesPerDay: workMinutesPerDay ?? this.workMinutesPerDay,
      workingDays: workingDays ?? this.workingDays,
      lunchBreakDefaultPerDay: lunchBreakDefaultPerDay ?? this.lunchBreakDefaultPerDay,
      minLunchBreakMinutes: minLunchBreakMinutes ?? this.minLunchBreakMinutes,
      maxLunchBreakMinutes: maxLunchBreakMinutes ?? this.maxLunchBreakMinutes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'workMinutesPerDay':
          workMinutesPerDay.map((k, v) => MapEntry(k.toString(), v)),
      'workingDays': workingDays.toList(),
      'lunchBreakDefaultPerDay':
          lunchBreakDefaultPerDay.map((k, v) => MapEntry(k.toString(), v)),
      'minLunchBreakMinutes': minLunchBreakMinutes,
      'maxLunchBreakMinutes': maxLunchBreakMinutes,
    };
  }

  factory WorkSettings.fromJson(Map<String, dynamic> json) {
    final rawMinutes = json['workMinutesPerDay'] as Map<String, dynamic>?;
    final rawDays = json['workingDays'] as List<dynamic>?;
    final rawLunchDefaults = json['lunchBreakDefaultPerDay'] as Map<String, dynamic>?;

    return WorkSettings(
      workMinutesPerDay: rawMinutes?.map(
            (k, v) => MapEntry(int.parse(k), v as int),
          ) ??
          const {1: 480, 2: 480, 3: 480, 4: 480, 5: 360},
      workingDays: rawDays?.map((e) => e as int).toSet() ?? const {1, 2, 3, 4, 5},
      lunchBreakDefaultPerDay: rawLunchDefaults?.map(
            (k, v) => MapEntry(int.parse(k), v as bool),
          ) ??
          const {1: true, 2: true, 3: true, 4: true, 5: true},
      minLunchBreakMinutes: json['minLunchBreakMinutes'] as int? ?? 30,
      maxLunchBreakMinutes: json['maxLunchBreakMinutes'] as int? ?? 120,
    );
  }
}
