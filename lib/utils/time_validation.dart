import 'package:flutter/material.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/utils/formatters.dart';

/// Minutes elapsed since midnight for [t].
int toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

/// Returns the [TimeOfDay] of the latest punch in [dayPunches], or `null` if
/// the list is empty. Used to enforce that new punches are strictly after the
/// previous one.
TimeOfDay? minimumAllowedTime(List<Punch> dayPunches) {
  if (dayPunches.isEmpty) return null;
  final last = dayPunches.last;
  return TimeOfDay(hour: last.timestamp.hour, minute: last.timestamp.minute);
}

/// Whether a valid time slot exists between [min] (exclusive) and [max] (inclusive).
bool hasAnyValidTime(TimeOfDay? min, TimeOfDay? max) {
  if (min == null || max == null) return true;
  return toMinutes(min) < toMinutes(max);
}

/// Whether [t] is strictly after [min] (if any) and not after [max] (if any).
bool isTimeValid(TimeOfDay t, TimeOfDay? min, TimeOfDay? max) {
  if (min != null && toMinutes(t) <= toMinutes(min)) return false;
  if (max != null && toMinutes(t) > toMinutes(max)) return false;
  return true;
}

/// Human-readable message explaining why [t] is not valid against [min]/[max],
/// or `null` if the time is valid.
String? timeValidationMessage(TimeOfDay t, TimeOfDay? min, TimeOfDay? max) {
  if (min != null && toMinutes(t) <= toMinutes(min)) {
    return 'L\'orario deve essere successivo all\'ultima timbratura: ${formatTimeOfDay(min)}';
  }
  if (max != null && toMinutes(t) > toMinutes(max)) {
    return 'Per oggi non puoi inserire un orario successivo all\'ora attuale: ${formatTimeOfDay(max)}';
  }
  return null;
}

/// Suggested initial time for the wheel picker when adding a new punch.
TimeOfDay getSuggestedTime({
  required TimeOfDay? minTime,
  required TimeOfDay? maxTime,
  required bool isToday,
}) {
  TimeOfDay t;
  if (minTime != null && toMinutes(minTime) >= toMinutes(TimeOfDay.now())) {
    final next = DateTime.now()
        .copyWith(hour: minTime.hour, minute: minTime.minute)
        .add(const Duration(minutes: 1));
    t = TimeOfDay(hour: next.hour, minute: next.minute);
  } else if (isToday) {
    t = TimeOfDay.now();
  } else {
    t = const TimeOfDay(hour: 9, minute: 0);
  }
  if (maxTime != null && toMinutes(t) > toMinutes(maxTime)) t = maxTime;
  return t;
}
