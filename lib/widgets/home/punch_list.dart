import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/providers/providers.dart';
import 'package:work_hour_calculator/utils/date_utils.dart';
import 'package:work_hour_calculator/utils/formatters.dart';
import 'package:work_hour_calculator/widgets/wheel_time_picker.dart';

class PunchList extends ConsumerWidget {
  const PunchList({super.key});

  Future<void> _editPunch(
    BuildContext context,
    WidgetRef ref,
    Punch punch,
    List<Punch> dayPunches,
    DateTime day,
  ) async {
    final index = dayPunches.indexOf(punch);
    final isToday = isSameDay(punch.timestamp, DateTime.now());

    final TimeOfDay? minTime = index > 0
        ? TimeOfDay(
            hour: dayPunches[index - 1].timestamp.hour,
            minute: dayPunches[index - 1].timestamp.minute,
          )
        : null;

    final TimeOfDay? maxTime = index < dayPunches.length - 1
        ? TimeOfDay(
            hour: dayPunches[index + 1].timestamp.hour,
            minute: dayPunches[index + 1].timestamp.minute,
          )
        : isToday
            ? TimeOfDay.now()
            : null;

    final current = TimeOfDay(
        hour: punch.timestamp.hour, minute: punch.timestamp.minute);

    final selected = await showWheelTimePicker(
      context: context,
      initialTime: current,
      minTime: minTime,
      maxTime: maxTime,
      dateLabel: formatDate(day),
    );
    if (selected == null) return;

    final newTimestamp = DateTime(
        day.year, day.month, day.day, selected.hour, selected.minute);

    final updated = Punch(
      id: punch.id,
      type: punch.type,
      timestamp: newTimestamp,
      note: punch.note,
    );

    await ref.read(punchesProvider.notifier).editPunch(updated);
  }

  Future<void> _deletePunch(WidgetRef ref, String id) async {
    await ref.read(punchesProvider.notifier).delete(id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final allPunches = ref.watch(punchesProvider).valueOrNull ?? [];
    final dayPunches =
        allPunches.where((p) => isSameDay(p.timestamp, day)).toList();

    if (dayPunches.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text('Nessuna timbratura per questo giorno')),
      );
    }

    return Card(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Icon(Icons.list, size: 20),
                SizedBox(width: 8),
                Text('Timbrature',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
              ],
            ),
          ),
          ...dayPunches.map((punch) {
            final isEntry = punch.type == PunchType.entrata;
            return ListTile(
              leading: Icon(isEntry ? Icons.login : Icons.logout,
                  color: isEntry ? Colors.green : Colors.red),
              title: Text(isEntry ? 'Entrata' : 'Uscita'),
              subtitle: Text(formatTime(punch.timestamp)),
              onTap: () => _editPunch(context, ref, punch, dayPunches, day),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deletePunch(ref, punch.id),
              ),
            );
          }),
        ],
      ),
    );
  }
}
