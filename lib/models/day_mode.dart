import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/work_settings.dart';

/// High-level mode of the selected day, derived from [DayOptions] and the
/// configured [WorkSettings]. Used by the UI to switch between the calculator,
/// the smart-working banner, the holiday banner, etc.
enum DayMode { holiday, smartWorking, nonWorkingDay, normal }

DayMode dayModeFor(DayOptions options, WorkSettings settings, DateTime day) {
  if (options.holiday) return DayMode.holiday;
  if (options.smartWorking) return DayMode.smartWorking;
  if (!settings.isWorkingDay(day)) return DayMode.nonWorkingDay;
  return DayMode.normal;
}
