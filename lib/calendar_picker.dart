import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:work_hour_calculator/providers.dart';
import 'package:work_hour_calculator/work_calculator.dart';
import 'package:work_hour_calculator/work_settings.dart';

// ── Day status ────────────────────────────────────────────────────────────────

enum DayStatus { complete, overtime, incomplete, smartWorking, holiday, none }

Color dayStatusColor(DayStatus status) {
  switch (status) {
    case DayStatus.complete:
      return Colors.green;
    case DayStatus.overtime:
      return Colors.purple;
    case DayStatus.incomplete:
      return Colors.red;
    case DayStatus.smartWorking:
      return Colors.blue;
    case DayStatus.holiday:
      return Colors.orange;
    case DayStatus.none:
      return Colors.grey.shade400;
  }
}

// ── Provider: status map for a given month ────────────────────────────────────

final monthStatusProvider = FutureProvider.family<Map<DateTime, DayStatus>,
    DateTime>((ref, focusedMonth) async {
  final punches = await ref.watch(punchesProvider.future);
  final settings = await ref.watch(settingsProvider.future);
  final dayOptionsService = ref.read(dayOptionsStorageProvider);

  final today = DateTime(
      DateTime.now().year, DateTime.now().month, DateTime.now().day);
  final firstDay = DateTime(focusedMonth.year, focusedMonth.month, 1);
  final lastDay = DateTime(focusedMonth.year, focusedMonth.month + 1, 0);

  final byDay = <DateTime, List>{};
  for (final p in punches) {
    final d = DateTime(p.timestamp.year, p.timestamp.month, p.timestamp.day);
    byDay.putIfAbsent(d, () => []).add(p);
  }

  final result = <DateTime, DayStatus>{};

  for (var d = firstDay;
      !d.isAfter(lastDay) && !d.isAfter(today);
      d = DateTime(d.year, d.month, d.day + 1)) {
    if (!settings.isWorkingDay(d)) continue;

    final opts =
        await dayOptionsService.getOptionsForDay(d, settings: settings);

    if (opts.holiday) {
      result[d] = DayStatus.holiday;
      continue;
    }
    if (opts.smartWorking) {
      result[d] = DayStatus.smartWorking;
      continue;
    }

    final dayResult = WorkCalculator.calculateDay(
      punches: (byDay[d] ?? []).cast(),
      date: d,
      options: opts,
      settings: settings,
    );

    if (dayResult.worked == Duration.zero) {
      result[d] = DayStatus.none;
    } else if (dayResult.excess > Duration.zero) {
      result[d] = DayStatus.overtime;
    } else if (dayResult.remaining == Duration.zero) {
      result[d] = DayStatus.complete;
    } else {
      result[d] = DayStatus.incomplete;
    }
  }

  return result;
});

// ── CalendarPickerSheet ───────────────────────────────────────────────────────

class CalendarPickerSheet extends ConsumerStatefulWidget {
  final DateTime initialDay;
  final DateTime firstDay;
  final DateTime lastDay;
  final WorkSettings settings;

  const CalendarPickerSheet({
    super.key,
    required this.initialDay,
    required this.firstDay,
    required this.lastDay,
    required this.settings,
  });

  @override
  ConsumerState<CalendarPickerSheet> createState() =>
      _CalendarPickerSheetState();
}

class _CalendarPickerSheetState extends ConsumerState<CalendarPickerSheet> {
  late DateTime _focusedMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    _focusedMonth =
        DateTime(widget.initialDay.year, widget.initialDay.month);
    _selectedDay = widget.initialDay;
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(monthStatusProvider(_focusedMonth));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 12),
            TableCalendar(
              firstDay: widget.firstDay,
              lastDay: widget.lastDay,
              focusedDay: _focusedMonth,
              selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
              enabledDayPredicate: (d) =>
                  widget.settings.isWorkingDay(d) &&
                  !d.isAfter(widget.lastDay),
              onDaySelected: (selected, focused) {
                if (!widget.settings.isWorkingDay(selected)) return;
                Navigator.of(context).pop(selected);
              },
              onPageChanged: (focused) {
                setState(() {
                  _focusedMonth =
                      DateTime(focused.year, focused.month);
                });
              },
              calendarFormat: CalendarFormat.month,
              availableCalendarFormats: const {
                CalendarFormat.month: 'Mese',
              },
              startingDayOfWeek: StartingDayOfWeek.monday,
              headerStyle: const HeaderStyle(
                formatButtonVisible: false,
                titleCentered: true,
              ),
              calendarStyle: CalendarStyle(
                outsideDaysVisible: false,
                todayDecoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 1.5,
                  ),
                  shape: BoxShape.circle,
                ),
                todayTextStyle: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
                selectedDecoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
              calendarBuilders: CalendarBuilders(
                defaultBuilder: (context, day, focusedDay) {
                  final d = DateTime(day.year, day.month, day.day);
                  final status = statusAsync.valueOrNull?[d];
                  if (status == null) return null;
                  return _coloredDay(context, day, status, selected: false);
                },
                selectedBuilder: (context, day, focusedDay) {
                  final d = DateTime(day.year, day.month, day.day);
                  final status = statusAsync.valueOrNull?[d];
                  return _coloredDay(context, day, status, selected: true);
                },
                todayBuilder: (context, day, focusedDay) {
                  final d = DateTime(day.year, day.month, day.day);
                  final status = statusAsync.valueOrNull?[d];
                  return _todayDay(context, day, status);
                },
              ),
            ),
            const SizedBox(height: 8),
            _buildLegend(),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _coloredDay(BuildContext context, DateTime day, DayStatus? status,
      {required bool selected}) {
    final color =
        status != null ? dayStatusColor(status) : Colors.transparent;
    final textColor = selected ? Colors.white : null;

    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: selected
            ? Theme.of(context).colorScheme.primary
            : color.withAlpha(51),
        shape: BoxShape.circle,
        border: status != null && !selected
            ? Border.all(color: color, width: 1.5)
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        '${day.day}',
        style: TextStyle(
          color: selected ? textColor : (status != null ? color : null),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _todayDay(BuildContext context, DateTime day, DayStatus? status) {
    final color =
        status != null ? dayStatusColor(status) : Colors.transparent;
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: status != null ? color.withAlpha(51) : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(color: primaryColor, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        '${day.day}',
        style: TextStyle(
          color: status != null ? color : primaryColor,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildLegend() {
    final items = [
      (DayStatus.complete, 'Completo'),
      (DayStatus.overtime, 'Straordinario'),
      (DayStatus.incomplete, 'Incompleto'),
      (DayStatus.smartWorking, 'Smart W.'),
      (DayStatus.holiday, 'Ferie'),
    ];

    return Wrap(
      spacing: 12,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      children: items.map((item) {
        final (status, label) = item;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dayStatusColor(status),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 11, color: Colors.grey.shade700)),
          ],
        );
      }).toList(),
    );
  }
}
