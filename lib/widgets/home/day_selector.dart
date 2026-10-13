import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/work_settings.dart';
import 'package:work_hour_calculator/providers/providers.dart';
import 'package:work_hour_calculator/utils/date_utils.dart';
import 'package:work_hour_calculator/utils/formatters.dart';
import 'package:work_hour_calculator/widgets/calendar_picker.dart';

class DaySelector extends ConsumerWidget {
  const DaySelector({super.key});

  void _goToPreviousDay(WidgetRef ref, WorkSettings settings) {
    var day = dateOnly(
        ref.read(selectedDayProvider).subtract(const Duration(days: 1)));
    while (!settings.isWorkingDay(day)) {
      day = dateOnly(day.subtract(const Duration(days: 1)));
    }
    ref.read(selectedDayProvider.notifier).state = day;
  }

  void _goToNextDay(WidgetRef ref, WorkSettings settings) {
    final today = dateOnly(DateTime.now());
    var next = dateOnly(
        ref.read(selectedDayProvider).add(const Duration(days: 1)));
    while (!settings.isWorkingDay(next) && !next.isAfter(today)) {
      next = dateOnly(next.add(const Duration(days: 1)));
    }
    if (next.isAfter(today)) return;
    ref.read(selectedDayProvider.notifier).state = next;
  }

  Future<void> _selectDay(
    BuildContext context,
    WidgetRef ref,
    WorkSettings settings,
  ) async {
    final today = dateOnly(DateTime.now());
    final current = ref.read(selectedDayProvider);
    final selected = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CalendarPickerSheet(
        initialDay: current.isAfter(today) ? today : current,
        firstDay: DateTime(2020),
        lastDay: today,
        settings: settings,
      ),
    );
    if (selected == null) return;
    ref.read(selectedDayProvider.notifier).state = dateOnly(selected);
  }

  DateTime _nearestWorkingDay(WorkSettings settings) {
    var day = dateOnly(DateTime.now());
    while (!settings.isWorkingDay(day)) {
      day = dateOnly(day.subtract(const Duration(days: 1)));
    }
    return day;
  }

  void _goToToday(WidgetRef ref, WorkSettings settings) {
    ref.read(selectedDayProvider.notifier).state =
        _nearestWorkingDay(settings);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.valueOrNull;
    if (settings == null) return const SizedBox.shrink();

    final canGoNext = dateOnly(day).isBefore(dateOnly(DateTime.now()));
    final target = _nearestWorkingDay(settings);
    final showReturn = day != target;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => _goToPreviousDay(ref, settings),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => _selectDay(context, ref, settings),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Text(dayName(day.weekday),
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.grey)),
                          const SizedBox(height: 4),
                          Text(formatDate(day),
                              style: Theme.of(context).textTheme.titleLarge),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: canGoNext
                      ? () => _goToNextDay(ref, settings)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (showReturn) ...[
              const Divider(height: 1),
              Builder(builder: (context) {
                final isActuallyToday = isSameDay(target, DateTime.now());
                final label = isActuallyToday
                    ? 'Torna ad oggi'
                    : 'Torna a ${dayName(target.weekday)} ${formatDate(target)}';
                return TextButton.icon(
                  onPressed: () => _goToToday(ref, settings),
                  icon: const Icon(Icons.today, size: 16),
                  label: Text(label),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
