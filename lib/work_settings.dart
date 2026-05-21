class WorkSettings {
  /// Work duration in minutes per weekday (1=Monday, 7=Sunday)
  final Map<int, int> workMinutesPerDay;

  /// Which days are working days (1=Monday, 7=Sunday)
  final Set<int> workingDays;

  /// Default lunch break enabled per weekday (1=Monday, 7=Sunday)
  final Map<int, bool> lunchBreakDefaultPerDay;

  /// Minimum lunch break in minutes
  final int minLunchBreakMinutes;

  /// Minimum work start time in minutes from midnight (null = disabled).
  /// Entry punches before this time are clamped to this time for calculation.
  final int? workStartMinutes;

  /// Whether exit reminder notifications are enabled.
  final bool exitNotificationEnabled;

  /// Minutes before the suggested exit time to send the reminder (0 = at exact time).
  final int exitNotificationAnticipationMinutes;

  /// Whether the punch reminder notification is enabled.
  final bool punchReminderEnabled;

  /// Minutes after the work start time before sending the punch reminder.
  final int punchReminderDelayMinutes;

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
    this.workStartMinutes,
    this.exitNotificationEnabled = false,
    this.exitNotificationAnticipationMinutes = 0,
    this.punchReminderEnabled = false,
    this.punchReminderDelayMinutes = 30,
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
    Object? workStartMinutes = _sentinel,
    bool? exitNotificationEnabled,
    int? exitNotificationAnticipationMinutes,
    bool? punchReminderEnabled,
    int? punchReminderDelayMinutes,
  }) {
    return WorkSettings(
      workMinutesPerDay: workMinutesPerDay ?? this.workMinutesPerDay,
      workingDays: workingDays ?? this.workingDays,
      lunchBreakDefaultPerDay: lunchBreakDefaultPerDay ?? this.lunchBreakDefaultPerDay,
      minLunchBreakMinutes: minLunchBreakMinutes ?? this.minLunchBreakMinutes,
      workStartMinutes: workStartMinutes == _sentinel
          ? this.workStartMinutes
          : workStartMinutes as int?,
      exitNotificationEnabled: exitNotificationEnabled ?? this.exitNotificationEnabled,
      exitNotificationAnticipationMinutes: exitNotificationAnticipationMinutes
          ?? this.exitNotificationAnticipationMinutes,
      punchReminderEnabled: punchReminderEnabled ?? this.punchReminderEnabled,
      punchReminderDelayMinutes: punchReminderDelayMinutes ?? this.punchReminderDelayMinutes,
    );
  }

  static const Object _sentinel = Object();

  Map<String, dynamic> toJson() {
    return {
      'workMinutesPerDay':
          workMinutesPerDay.map((k, v) => MapEntry(k.toString(), v)),
      'workingDays': workingDays.toList(),
      'lunchBreakDefaultPerDay':
          lunchBreakDefaultPerDay.map((k, v) => MapEntry(k.toString(), v)),
      'minLunchBreakMinutes': minLunchBreakMinutes,
      if (workStartMinutes != null) 'workStartMinutes': workStartMinutes,
      'exitNotificationEnabled': exitNotificationEnabled,
      'exitNotificationAnticipationMinutes': exitNotificationAnticipationMinutes,
      'punchReminderEnabled': punchReminderEnabled,
      'punchReminderDelayMinutes': punchReminderDelayMinutes,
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
      workStartMinutes: json['workStartMinutes'] as int?,
      exitNotificationEnabled:
          json['exitNotificationEnabled'] as bool? ?? false,
      exitNotificationAnticipationMinutes:
          json['exitNotificationAnticipationMinutes'] as int? ?? 0,
      punchReminderEnabled:
          json['punchReminderEnabled'] as bool? ?? false,
      punchReminderDelayMinutes:
          json['punchReminderDelayMinutes'] as int? ?? 30,
    );
  }
}
