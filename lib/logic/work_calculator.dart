import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/models/work_settings.dart';

class DayResult {
  final Duration worked;
  final Duration expected;
  final Duration lunchDeduction;
  final Duration breaksTaken;
  final DateTime? suggestedExitTime;

  const DayResult({
    required this.worked,
    required this.expected,
    required this.lunchDeduction,
    required this.breaksTaken,
    this.suggestedExitTime,
  });

  Duration get remaining {
    final r = expected - worked;
    return r.isNegative ? Duration.zero : r;
  }

  Duration get excess {
    final e = worked - expected;
    return e.isNegative ? Duration.zero : e;
  }
}

class WorkCalculator {
  static Duration truncateSeconds(Duration d) =>
      Duration(minutes: d.inMinutes);

  static Duration calculateWorked(List<Punch> punches,
      {int? workStartMinutes}) {
    final sorted = _sorted(punches);
    Duration total = Duration.zero;
    Punch? currentEntry;

    for (final punch in sorted) {
      if (punch.type == PunchType.entrata) {
        currentEntry = punch;
      } else if (punch.type == PunchType.uscita && currentEntry != null) {
        final effectiveEntry = workStartMinutes != null
            ? _clampToWorkStart(currentEntry.timestamp, workStartMinutes)
            : currentEntry.timestamp;
        final diff = punch.timestamp.difference(effectiveEntry);
        if (!diff.isNegative) total += diff;
        currentEntry = null;
      }
    }

    return truncateSeconds(total);
  }

  /// Returns [ts] clamped forward to [workStartMinutes] from midnight if earlier.
  static DateTime _clampToWorkStart(DateTime ts, int workStartMinutes) {
    final startOfDay = DateTime(ts.year, ts.month, ts.day);
    final workStart = startOfDay.add(Duration(minutes: workStartMinutes));
    return ts.isBefore(workStart) ? workStart : ts;
  }

  static Duration calculateBreaks(List<Punch> punches) {
    final sorted = _sorted(punches);
    Duration total = Duration.zero;

    for (int i = 0; i < sorted.length - 1; i++) {
      if (sorted[i].type == PunchType.uscita &&
          sorted[i + 1].type == PunchType.entrata) {
        total += sorted[i + 1].timestamp.difference(sorted[i].timestamp);
      }
    }

    return truncateSeconds(total);
  }

  static Duration calculateLunchDeduction({
    required Duration breaksTaken,
    required DayOptions options,
    required WorkSettings settings,
  }) {
    if (!options.lunchBreakEnabled || options.smartWorking) {
      return Duration.zero;
    }

    final minLunch = Duration(minutes: settings.minLunchBreakMinutes);
    if (breaksTaken >= minLunch) return Duration.zero;

    return minLunch - breaksTaken;
  }

  static DayResult calculateDay({
    required List<Punch> punches,
    required DateTime date,
    required DayOptions options,
    required WorkSettings settings,
  }) {
    final expected = options.holiday
        ? Duration.zero
        : settings.workDurationFor(date);

    if (options.holiday) {
      return const DayResult(
        worked: Duration.zero,
        expected: Duration.zero,
        lunchDeduction: Duration.zero,
        breaksTaken: Duration.zero,
      );
    }

    if (options.smartWorking) {
      return DayResult(
        worked: expected,
        expected: expected,
        lunchDeduction: Duration.zero,
        breaksTaken: Duration.zero,
      );
    }

    final sorted = _sorted(punches);
    final rawWorked = calculateWorked(sorted,
        workStartMinutes: settings.workStartMinutes);
    final breaksTaken = calculateBreaks(sorted);
    final lunchDeduction = calculateLunchDeduction(
      breaksTaken: breaksTaken,
      options: options,
      settings: settings,
    );
    final net = rawWorked - lunchDeduction;
    final worked = net.isNegative ? Duration.zero : net;

    final suggestedExit = _suggestedExitTime(
      punches: sorted,
      date: date,
      options: options,
      settings: settings,
      worked: rawWorked,
      breaksTaken: breaksTaken,
      expected: expected,
    );

    return DayResult(
      worked: worked,
      expected: expected,
      lunchDeduction: lunchDeduction,
      breaksTaken: breaksTaken,
      suggestedExitTime: suggestedExit,
    );
  }

  static DateTime? _suggestedExitTime({
    required List<Punch> punches,
    required DateTime date,
    required DayOptions options,
    required WorkSettings settings,
    required Duration worked,
    required Duration breaksTaken,
    required Duration expected,
  }) {
    if (options.smartWorking || !settings.isWorkingDay(date)) return null;

    final sorted = _sorted(punches);
    if (sorted.isEmpty) return null;

    final lastPunch = sorted.last;
    if (lastPunch.type != PunchType.entrata) return null;

    final needed = expected - worked;
    if (needed <= Duration.zero) return null;

    Duration lunchToAdd = Duration.zero;
    if (options.lunchBreakEnabled) {
      final minLunch = Duration(minutes: settings.minLunchBreakMinutes);
      if (breaksTaken < minLunch) {
        lunchToAdd = minLunch - breaksTaken;
      }
    }

    final effectiveLastEntry = settings.workStartMinutes != null
        ? _clampToWorkStart(lastPunch.timestamp, settings.workStartMinutes!)
        : lastPunch.timestamp;
    return effectiveLastEntry.add(needed + lunchToAdd);
  }

  static List<Punch> _sorted(List<Punch> punches) {
    final copy = List<Punch>.from(punches);
    copy.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return copy;
  }
}
