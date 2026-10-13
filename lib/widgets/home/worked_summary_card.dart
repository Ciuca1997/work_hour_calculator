import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/logic/work_calculator.dart';
import 'package:work_hour_calculator/models/day_mode.dart';
import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/models/work_settings.dart';
import 'package:work_hour_calculator/providers/providers.dart';
import 'package:work_hour_calculator/utils/date_utils.dart';
import 'package:work_hour_calculator/utils/formatters.dart';

class WorkedSummaryCard extends ConsumerWidget {
  const WorkedSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final resultAsync = ref.watch(selectedDayResultProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final optionsAsync = ref.watch(dayOptionsProvider(day));

    final settings = settingsAsync.valueOrNull;
    final options = optionsAsync.valueOrNull;
    final mode = (settings != null && options != null)
        ? dayModeFor(options, settings, day)
        : DayMode.normal;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.schedule),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Totale lavorato',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  resultAsync.when(
                    loading: () => const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    error: (e, _) => const Text('Errore',
                        style: TextStyle(color: Colors.red)),
                    data: (result) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${formatDuration(result.worked)} / ${formatDuration(result.expected)}'),
                        const SizedBox(height: 4),
                        ..._buildStatusLines(ref, day, result, mode, settings,
                            options),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildStatusLines(
    WidgetRef ref,
    DateTime day,
    DayResult result,
    DayMode mode,
    WorkSettings? settings,
    DayOptions? options,
  ) {
    switch (mode) {
      case DayMode.holiday:
        return const [
          Text('Giorno di ferie attivo',
              style: TextStyle(color: Colors.blue)),
        ];
      case DayMode.smartWorking:
        return const [
          Text('Smart Working attivo',
              style: TextStyle(color: Colors.blue)),
        ];
      case DayMode.nonWorkingDay:
        return const [
          Text('Giorno non lavorativo',
              style: TextStyle(color: Colors.grey)),
        ];
      case DayMode.normal:
        final allPunches = ref.watch(punchesProvider).valueOrNull ?? [];
        final dayPunches =
            allPunches.where((p) => isSameDay(p.timestamp, day)).toList();
        final hasOpen = dayPunches.isNotEmpty &&
            dayPunches.last.type == PunchType.entrata;

        return [
          if (result.remaining > Duration.zero)
            Text('Rimanente: ${formatDuration(result.remaining)}',
                style: TextStyle(color: Colors.blue.shade700)),
          if (result.excess > Duration.zero)
            Text('Straordinario: +${formatDuration(result.excess)}',
                style: TextStyle(color: Colors.purple.shade700)),
          if (result.remaining == Duration.zero &&
              result.excess == Duration.zero)
            const Text('Giornata completata ✓',
                style: TextStyle(color: Colors.green)),
          if (hasOpen) ...[
            const Text('Timbratura aperta',
                style: TextStyle(color: Colors.orange)),
            if (result.suggestedExitTime != null)
              Text(
                'Uscita suggerita: ${formatTime(result.suggestedExitTime!)}',
                style: TextStyle(
                    color: Colors.teal.shade700,
                    fontWeight: FontWeight.w600),
              ),
          ],
          if (result.lunchDeduction > Duration.zero)
            Text(
                'Deduzione pausa pranzo: -${formatDuration(result.lunchDeduction)}',
                style: TextStyle(color: Colors.red.shade400)),
          if (result.lunchDeduction == Duration.zero &&
              result.breaksTaken > Duration.zero)
            Text('Pausa pranzo: ${formatDuration(result.breaksTaken)}',
                style: TextStyle(color: Colors.grey.shade600)),
        ];
    }
  }
}
