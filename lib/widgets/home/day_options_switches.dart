import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/providers/providers.dart';

class DayOptionsSwitches extends ConsumerWidget {
  const DayOptionsSwitches({super.key});

  Future<void> _setSmartWorking(
      WidgetRef ref, DateTime day, bool value, DayOptions current) async {
    final updated = value
        ? current.copyWith(smartWorking: true, lunchBreakEnabled: false)
        : current.copyWith(smartWorking: false);
    await ref.read(dayOptionsProvider(day).notifier).save(updated);
  }

  Future<void> _setLunchBreak(
      WidgetRef ref, DateTime day, bool value, DayOptions current) async {
    await ref
        .read(dayOptionsProvider(day).notifier)
        .save(current.copyWith(lunchBreakEnabled: value));
  }

  Future<void> _setHoliday(
      WidgetRef ref, DateTime day, bool value, DayOptions current) async {
    await ref
        .read(dayOptionsProvider(day).notifier)
        .save(current.copyWith(holiday: value));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final optionsAsync = ref.watch(dayOptionsProvider(day));
    final options = optionsAsync.valueOrNull;
    if (options == null) return const SizedBox.shrink();

    final List<String> active = [];
    if (options.holiday) active.add('Festivo');
    if (options.smartWorking) active.add('Smart Working');
    if (options.lunchBreakEnabled &&
        !options.smartWorking &&
        !options.holiday) {
      active.add('Pausa pranzo');
    }
    final subtitle =
        active.isEmpty ? 'Nessuna opzione attiva' : active.join(' • ');

    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.tune),
        title: const Text('Opzioni giornata'),
        subtitle: Text(subtitle,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        children: [
          SwitchListTile(
            title: const Text('Festivo / Ferie'),
            subtitle: const Text('Escludi questo giorno dai calcoli'),
            secondary: const Icon(Icons.beach_access),
            value: options.holiday,
            onChanged: (v) => _setHoliday(ref, day, v, options),
          ),
          SwitchListTile(
            title: const Text('Smart Working'),
            subtitle:
                const Text('Imposta automaticamente le ore lavorative'),
            secondary: const Icon(Icons.home_work),
            value: options.smartWorking,
            onChanged: options.holiday
                ? null
                : (v) => _setSmartWorking(ref, day, v, options),
          ),
          SwitchListTile(
            title: const Text('Pausa pranzo'),
            subtitle: Text(options.smartWorking
                ? 'Disabilitata in smart working'
                : 'Includi la pausa pranzo nel calcolo'),
            secondary: const Icon(Icons.restaurant),
            value: options.lunchBreakEnabled,
            onChanged: options.smartWorking || options.holiday
                ? null
                : (v) => _setLunchBreak(ref, day, v, options),
          ),
        ],
      ),
    );
  }
}
