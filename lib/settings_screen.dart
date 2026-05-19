import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/providers.dart';
import 'package:work_hour_calculator/work_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _dayNames = {
    1: 'Lunedì', 2: 'Martedì', 3: 'Mercoledì', 4: 'Giovedì',
    5: 'Venerdì', 6: 'Sabato', 7: 'Domenica',
  };

  String _formatMinutes(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Impostazioni')),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Errore: $e')),
        data: (settings) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildWorkingDaysSection(context, ref, settings),
            const SizedBox(height: 24),
            _buildLunchBreakSection(context, ref, settings),
          ],
        ),
      ),
    );
  }

  // ── Working days ────────────────────────────────────────────────────────────

  Widget _buildWorkingDaysSection(
      BuildContext context, WidgetRef ref, WorkSettings settings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Giorni lavorativi e ore',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            ElevatedButton(
              onPressed: () => _editAllDays(context, ref, settings),
              child: const Icon(Icons.settings),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Seleziona i giorni lavorativi e imposta le ore per ciascuno',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        const SizedBox(height: 12),
        ...List.generate(7, (i) {
          final weekday = i + 1;
          final isWorking = settings.workingDays.contains(weekday);
          final minutes = settings.workMinutesPerDay[weekday] ?? 0;
          final lunchDefault =
              settings.lunchBreakDefaultPerDay[weekday] ?? true;
          return Card(
            child: ListTile(
              leading: Checkbox(
                value: isWorking,
                onChanged: (_) =>
                    _toggleWorkingDay(context, ref, settings, weekday),
              ),
              title: Text(_dayNames[weekday]!),
              subtitle: isWorking
                  ? Text(
                      '${_formatMinutes(minutes)} • Pranzo: ${lunchDefault ? 'Sì' : 'No'}')
                  : null,
              trailing: isWorking
                  ? IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () =>
                          _editDayHours(context, ref, settings, weekday),
                    )
                  : null,
              onTap: () =>
                  _toggleWorkingDay(context, ref, settings, weekday),
            ),
          );
        }),
      ],
    );
  }

  void _toggleWorkingDay(BuildContext context, WidgetRef ref,
      WorkSettings settings, int weekday) {
    final days = Set<int>.from(settings.workingDays);
    if (days.contains(weekday)) {
      if (days.length <= 1) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Devi avere almeno un giorno lavorativo'),
          backgroundColor: Colors.red,
        ));
        return;
      }
      final minutes = Map<int, int>.from(settings.workMinutesPerDay)
        ..remove(weekday);
      final lunch =
          Map<int, bool>.from(settings.lunchBreakDefaultPerDay)
            ..remove(weekday);
      days.remove(weekday);
      ref.read(settingsProvider.notifier).save(settings.copyWith(
            workingDays: days,
            workMinutesPerDay: minutes,
            lunchBreakDefaultPerDay: lunch,
          ));
    } else {
      days.add(weekday);
      final minutes = Map<int, int>.from(settings.workMinutesPerDay)
        ..[weekday] = 480;
      final lunch =
          Map<int, bool>.from(settings.lunchBreakDefaultPerDay)
            ..[weekday] = true;
      ref.read(settingsProvider.notifier).save(settings.copyWith(
            workingDays: days,
            workMinutesPerDay: minutes,
            lunchBreakDefaultPerDay: lunch,
          ));
    }
  }

  Future<void> _editDayHours(BuildContext context, WidgetRef ref,
      WorkSettings settings, int weekday) async {
    final currentMinutes = settings.workMinutesPerDay[weekday] ?? 480;
    final result = await showDialog<({int minutes, bool lunchEnabled})>(
      context: context,
      builder: (_) => _HoursPickerDialog(
        dayName: _dayNames[weekday]!,
        initialHours: currentMinutes ~/ 60,
        initialMinutes: currentMinutes % 60,
        initialLunchEnabled:
            settings.lunchBreakDefaultPerDay[weekday] ?? true,
        minLunchBreakMinutes: settings.minLunchBreakMinutes,
      ),
    );
    if (result == null) return;
    final minutes = Map<int, int>.from(settings.workMinutesPerDay)
      ..[weekday] = result.minutes;
    final lunch =
        Map<int, bool>.from(settings.lunchBreakDefaultPerDay)
          ..[weekday] = result.lunchEnabled;
    ref.read(settingsProvider.notifier).save(settings.copyWith(
          workMinutesPerDay: minutes,
          lunchBreakDefaultPerDay: lunch,
        ));
  }

  Future<void> _editAllDays(BuildContext context, WidgetRef ref,
      WorkSettings settings) async {
    final result = await showDialog<({int minutes, bool lunchEnabled})>(
      context: context,
      builder: (_) => _HoursPickerDialog(
        dayName: 'Tutti i giorni',
        initialHours: 8,
        initialMinutes: 0,
        initialLunchEnabled: true,
        minLunchBreakMinutes: settings.minLunchBreakMinutes,
      ),
    );
    if (result == null) return;
    final minutes = Map<int, int>.from(settings.workMinutesPerDay);
    final lunch = Map<int, bool>.from(settings.lunchBreakDefaultPerDay);
    for (final d in settings.workingDays) {
      minutes[d] = result.minutes;
      lunch[d] = result.lunchEnabled;
    }
    ref.read(settingsProvider.notifier).save(settings.copyWith(
          workMinutesPerDay: minutes,
          lunchBreakDefaultPerDay: lunch,
        ));
  }

  // ── Lunch break ─────────────────────────────────────────────────────────────

  Widget _buildLunchBreakSection(
      BuildContext context, WidgetRef ref, WorkSettings settings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pausa pranzo',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'Imposta la durata minima e massima della pausa pranzo',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Minimo'),
                    Text(_formatMinutes(settings.minLunchBreakMinutes),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                Slider(
                  value: settings.minLunchBreakMinutes.toDouble(),
                  min: 0,
                  max: 120,
                  divisions: 24,
                  label: _formatMinutes(settings.minLunchBreakMinutes),
                  onChanged: (v) => ref
                      .read(settingsProvider.notifier)
                      .save(settings.copyWith(
                          minLunchBreakMinutes: v.round())),
                  onChangeEnd: (_) {},
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

}

// ── HoursPickerDialog ─────────────────────────────────────────────────────────

class _HoursPickerDialog extends StatefulWidget {
  final String dayName;
  final int initialHours;
  final int initialMinutes;
  final bool initialLunchEnabled;
  final int minLunchBreakMinutes;

  const _HoursPickerDialog({
    required this.dayName,
    required this.initialHours,
    required this.initialMinutes,
    required this.initialLunchEnabled,
    required this.minLunchBreakMinutes,
  });

  @override
  State<_HoursPickerDialog> createState() => _HoursPickerDialogState();
}

class _HoursPickerDialogState extends State<_HoursPickerDialog> {
  late int _hours = widget.initialHours;
  late int _minutes = widget.initialMinutes;
  late bool _lunchEnabled = widget.initialLunchEnabled;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text('Ore lavorative - ${widget.dayName}'),
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 340),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _spinnerColumn(
                  label: 'Ore',
                  value: _hours,
                  onDecrement:
                      _hours > 0 ? () => setState(() => _hours--) : null,
                  onIncrement:
                      _hours < 12 ? () => setState(() => _hours++) : null,
                ),
                const SizedBox(width: 6),
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text(':', style: TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 6),
                _spinnerColumn(
                  label: 'Minuti',
                  value: _minutes,
                  onDecrement: _minutes >= 15
                      ? () => setState(() => _minutes -= 15)
                      : null,
                  onIncrement: _minutes <= 45
                      ? () => setState(() => _minutes += 15)
                      : null,
                ),
              ],
            ),
            const Divider(height: 24),
            SwitchListTile(
              title: const Text('Pausa pranzo'),
              subtitle:
                  const Text('Abilita di default per questo giorno'),
              secondary: const Icon(Icons.restaurant),
              value: _lunchEnabled,
              onChanged: (v) => setState(() => _lunchEnabled = v),
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        ElevatedButton(
          onPressed: _onConfirm,
          child: const Text('Conferma'),
        ),
      ],
    );
  }

  Widget _spinnerColumn({
    required String label,
    required int value,
    required VoidCallback? onDecrement,
    required VoidCallback? onIncrement,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _iconButton(Icons.remove, onDecrement),
            SizedBox(
              width: 32,
              child: Text('$value',
                  style: const TextStyle(fontSize: 24),
                  textAlign: TextAlign.center),
            ),
            _iconButton(Icons.add, onIncrement),
          ],
        ),
      ],
    );
  }

  Widget _iconButton(IconData icon, VoidCallback? onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon),
        ),
      ),
    );
  }

  void _onConfirm() {
    final total = _hours * 60 + _minutes;
    if (total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:
            Text('Le ore lavorative devono essere maggiori di 0'),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (_lunchEnabled && total <= widget.minLunchBreakMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Le ore lavorative devono essere maggiori della pausa pranzo minima (${widget.minLunchBreakMinutes} min)',
        ),
        backgroundColor: Colors.red,
      ));
      return;
    }
    Navigator.of(context)
        .pop((minutes: total, lunchEnabled: _lunchEnabled));
  }
}
