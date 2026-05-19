import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:work_hour_calculator/punch_storage_service.dart';
import 'package:work_hour_calculator/settings_storage_service.dart';
import 'package:work_hour_calculator/work_settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsStorageService _storageService = SettingsStorageService();
  final PunchStorageService _punchStorageService = PunchStorageService();

  WorkSettings _settings = const WorkSettings();
  bool _isLoading = true;

  static const _dayNames = {
    1: 'Lunedì',
    2: 'Martedì',
    3: 'Mercoledì',
    4: 'Giovedì',
    5: 'Venerdì',
    6: 'Sabato',
    7: 'Domenica',
  };

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await _storageService.getSettings();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _isLoading = false;
    });
  }

  Future<void> _saveSettings() async {
    await _storageService.saveSettings(_settings);
  }

  void _toggleWorkingDay(int weekday) {
    setState(() {
      final days = Set<int>.from(_settings.workingDays);
      if (days.contains(weekday)) {
        if (days.length <= 1) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Devi avere almeno un giorno lavorativo'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        days.remove(weekday);
        final minutes = Map<int, int>.from(_settings.workMinutesPerDay);
        minutes.remove(weekday);
        final lunchDefaults = Map<int, bool>.from(
          _settings.lunchBreakDefaultPerDay,
        );
        lunchDefaults.remove(weekday);
        _settings = _settings.copyWith(
          workingDays: days,
          workMinutesPerDay: minutes,
          lunchBreakDefaultPerDay: lunchDefaults,
        );
      } else {
        days.add(weekday);
        final minutes = Map<int, int>.from(_settings.workMinutesPerDay);
        minutes[weekday] = 480;
        final lunchDefaults = Map<int, bool>.from(
          _settings.lunchBreakDefaultPerDay,
        );
        lunchDefaults[weekday] = true;
        _settings = _settings.copyWith(
          workingDays: days,
          workMinutesPerDay: minutes,
          lunchBreakDefaultPerDay: lunchDefaults,
        );
      }
    });
    _saveSettings();
  }

  Future<void> _editDayHours(int weekday) async {
    final currentMinutes = _settings.workMinutesPerDay[weekday] ?? 480;
    final hours = currentMinutes ~/ 60;
    final minutes = currentMinutes % 60;
    final lunchDefault = _settings.lunchBreakDefaultPerDay[weekday] ?? true;

    final result = await showDialog<({int minutes, bool lunchEnabled})>(
      context: context,
      builder: (context) => _HoursPickerDialog(
        dayName: _dayNames[weekday]!,
        initialHours: hours,
        initialMinutes: minutes,
        initialLunchEnabled: lunchDefault,
        minLunchBreakMinutes: _settings.minLunchBreakMinutes,
      ),
    );

    if (result != null) {
      setState(() {
        final map = Map<int, int>.from(_settings.workMinutesPerDay);
        map[weekday] = result.minutes;
        final lunchDefaults = Map<int, bool>.from(
          _settings.lunchBreakDefaultPerDay,
        );
        lunchDefaults[weekday] = result.lunchEnabled;
        _settings = _settings.copyWith(
          workMinutesPerDay: map,
          lunchBreakDefaultPerDay: lunchDefaults,
        );
      });
      _saveSettings();
    }
  }

  Future<void> _aditAllEnabledDayHours() async {
    final result = await showDialog<({int minutes, bool lunchEnabled})>(
      context: context,
      builder: (context) => _HoursPickerDialog(
        dayName: "Tutti i giorni",
        initialHours: 8,
        initialMinutes: 0,
        initialLunchEnabled: true,
        minLunchBreakMinutes: _settings.minLunchBreakMinutes,
      ),
    );

    if (result != null) {
      setState(() {
        final map = Map<int, int>.from(_settings.workMinutesPerDay);
        final lunchDefaults = Map<int, bool>.from(
          _settings.lunchBreakDefaultPerDay,
        );
        for (var weekday in _settings.workingDays) {
          map[weekday] = result.minutes;
          lunchDefaults[weekday] = result.lunchEnabled;
        }
        _settings = _settings.copyWith(
          workMinutesPerDay: map,
          lunchBreakDefaultPerDay: lunchDefaults,
        );
      });
      _saveSettings();
    }
  }

  String _formatMinutes(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  Future<void> _exportPunches() async {
    final punches = await _punchStorageService.getPunches();
    if (punches.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nessuna timbratura da esportare')),
      );
      return;
    }

    final csv = _punchStorageService.exportToCsv(punches);
    final tempDir = Directory.systemTemp;
    final file = File('${tempDir.path}/timbrature.csv');
    await file.writeAsString(csv);

    await Share.shareXFiles([XFile(file.path)]);
  }

  Future<void> _importPunches() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );

    if (result == null || result.files.isEmpty) return;

    final file = File(result.files.single.path!);
    final content = await file.readAsString();

    final punches = _punchStorageService.parseCsv(content);
    if (punches.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nessuna timbratura trovata nel file')),
      );
      return;
    }

    if (!mounted) return;

    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Importa timbrature'),
        content: Text(
          'Trovate ${punches.length} timbrature.\nCosa vuoi fare?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'merge'),
            child: const Text('Unisci'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'replace'),
            child: const Text('Sostituisci'),
          ),
        ],
      ),
    );

    if (action == null) return;

    await _punchStorageService.importPunches(
      punches,
      replace: action == 'replace',
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          action == 'replace'
              ? '${punches.length} timbrature importate (sostituite)'
              : 'Timbrature unite con successo',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Impostazioni'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildWorkingDaysSection(),
                const SizedBox(height: 24),
                _buildLunchBreakSection(),
                const SizedBox(height: 24),
                _buildDataSection(),
              ],
            ),
    );
  }

  Widget _buildWorkingDaysSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Giorni lavorativi e ore',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              child: Icon(Icons.settings),
              onPressed: () => _aditAllEnabledDayHours(),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Seleziona i giorni lavorativi e imposta le ore per ciascuno',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        const SizedBox(height: 12),
        ...List.generate(7, (index) {
          final weekday = index + 1;
          final isWorking = _settings.workingDays.contains(weekday);
          final minutes = _settings.workMinutesPerDay[weekday] ?? 0;
          final lunchDefault =
              _settings.lunchBreakDefaultPerDay[weekday] ?? true;

          return Card(
            child: ListTile(
              leading: Checkbox(
                value: isWorking,
                onChanged: (_) => _toggleWorkingDay(weekday),
              ),
              title: Text(_dayNames[weekday]!),
              subtitle: isWorking
                  ? Text(
                      '${_formatMinutes(minutes)} • Pranzo: ${lunchDefault ? 'Sì' : 'No'}',
                    )
                  : null,
              trailing: isWorking
                  ? IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _editDayHours(weekday),
                    )
                  : null,
              onTap: () => _toggleWorkingDay(weekday),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLunchBreakSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pausa pranzo',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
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
                    Text(
                      _formatMinutes(_settings.minLunchBreakMinutes),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Slider(
                  value: _settings.minLunchBreakMinutes.toDouble(),
                  min: 0,
                  max: _settings.maxLunchBreakMinutes.toDouble(),
                  divisions: (_settings.maxLunchBreakMinutes / 5).round(),
                  label: _formatMinutes(_settings.minLunchBreakMinutes),
                  onChanged: (value) {
                    setState(() {
                      _settings = _settings.copyWith(
                        minLunchBreakMinutes: value.round(),
                      );
                    });
                  },
                  onChangeEnd: (_) => _saveSettings(),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Massimo'),
                    Text(
                      _formatMinutes(_settings.maxLunchBreakMinutes),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Slider(
                  value: _settings.maxLunchBreakMinutes.toDouble(),
                  min: _settings.minLunchBreakMinutes.toDouble(),
                  max: 180,
                  divisions: ((180 - _settings.minLunchBreakMinutes) / 5)
                      .round()
                      .clamp(1, 36),
                  label: _formatMinutes(_settings.maxLunchBreakMinutes),
                  onChanged: (value) {
                    setState(() {
                      _settings = _settings.copyWith(
                        maxLunchBreakMinutes: value.round(),
                      );
                    });
                  },
                  onChangeEnd: (_) => _saveSettings(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDataSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dati',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'Esporta o importa le timbrature in formato CSV',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _exportPunches,
                icon: const Icon(Icons.upload_file),
                label: const Text('Esporta'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _importPunches,
                icon: const Icon(Icons.download),
                label: const Text('Importa'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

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
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Ore'),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _hours > 0
                                ? () => setState(() => _hours--)
                                : null,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.remove),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text(
                            '$_hours',
                            style: const TextStyle(fontSize: 24),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _hours < 12
                                ? () => setState(() => _hours++)
                                : null,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.add),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 6),
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text(':', style: TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 6),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Minuti'),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _minutes >= 15 
                                ? () => setState(() => _minutes -= 15)
                                : null,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.remove),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text(
                            '$_minutes',
                            style: const TextStyle(fontSize: 24),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _minutes <= 45
                                ? () => setState(() => _minutes += 15)
                                : null,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.add),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 24),
            SwitchListTile(
              title: const Text('Pausa pranzo'),
              subtitle: const Text('Abilita di default per questo giorno'),
              secondary: const Icon(Icons.restaurant),
              value: _lunchEnabled,
              onChanged: (value) => setState(() => _lunchEnabled = value),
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
          onPressed: () {
            final totalMinutes = _hours * 60 + _minutes;
            if (totalMinutes <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Le ore lavorative devono essere maggiori di 0'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
            if (_lunchEnabled && totalMinutes <= widget.minLunchBreakMinutes) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Le ore lavorative devono essere maggiori della pausa pranzo minima (${widget.minLunchBreakMinutes} min)',
                  ),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
            Navigator.of(context).pop((
              minutes: totalMinutes,
              lunchEnabled: _lunchEnabled,
            ));
          },
          child: const Text('Conferma'),
        ),
      ],
    );
  }
}
