import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/models/work_settings.dart';
import 'package:work_hour_calculator/providers/providers.dart';
import 'package:work_hour_calculator/logic/work_calculator.dart';
import 'package:work_hour_calculator/widgets/calendar_picker.dart';
import 'package:work_hour_calculator/screens/data_screen.dart';
import 'package:work_hour_calculator/screens/history_screen.dart';
import 'package:work_hour_calculator/screens/settings_screen.dart';
import 'package:work_hour_calculator/screens/stats_screen.dart';

enum _DayMode { holiday, smartWorking, nonWorkingDay, normal }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _csvChannel =
      MethodChannel('com.ciucaloni.workhourcalculator/csv_import');

  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();

    // Avanza il selectedDay al primo giorno lavorativo disponibile
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = await ref.read(settingsProvider.future);
      var day = _dateOnly(DateTime.now());
      while (!settings.isWorkingDay(day)) {
        day = _dateOnly(day.subtract(const Duration(days: 1)));
      }
      ref.read(selectedDayProvider.notifier).state = day;
      _checkOpenedFile();
    });

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final selected = ref.read(selectedDayProvider);
      if (_isSameDay(selected, DateTime.now())) setState(() {});
    });

    // Keep the exit notification in sync whenever punches/settings change.
    ref.listenManual(exitNotificationSchedulerProvider, (prev, next) {});
    // Keep the punch reminder in sync.
    ref.listenManual(punchReminderSchedulerProvider, (prev, next) {});
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  // ── CSV intent ──────────────────────────────────────────────────────────────

  Future<void> _checkOpenedFile() async {
    try {
      final String? content =
          await _csvChannel.invokeMethod('getOpenedFile');
      if (content == null || !mounted) return;

      final punches =
          ref.read(punchStorageProvider).parseCsv(content);
      if (punches.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Nessuna timbratura trovata nel file')),
        );
        return;
      }

      if (!mounted) return;
      final action = await _showImportDialog(punches.length);
      if (action == null) return;

      await ref
          .read(punchesProvider.notifier)
          .importPunches(punches, replace: action == 'replace');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(action == 'replace'
            ? '${punches.length} timbrature importate (sostituite)'
            : 'Timbrature unite con successo'),
      ));
    } on PlatformException {
      // Nessun file aperto via intent
    }
  }

  Future<String?> _showImportDialog(int count) {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Importa timbrature'),
        content: Text('Trovate $count timbrature.\nCosa vuoi fare?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'merge'),
              child: const Text('Unisci')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'replace'),
              child: const Text('Sostituisci')),
        ],
      ),
    );
  }

  // ── Day navigation ──────────────────────────────────────────────────────────

  void _goToPreviousDay(WorkSettings settings) {
    var day = _dateOnly(
        ref.read(selectedDayProvider).subtract(const Duration(days: 1)));
    while (!settings.isWorkingDay(day)) {
      day = _dateOnly(day.subtract(const Duration(days: 1)));
    }
    ref.read(selectedDayProvider.notifier).state = day;
  }

  void _goToNextDay(WorkSettings settings) {
    final today = _dateOnly(DateTime.now());
    var next = _dateOnly(
        ref.read(selectedDayProvider).add(const Duration(days: 1)));
    while (!settings.isWorkingDay(next) && !next.isAfter(today)) {
      next = _dateOnly(next.add(const Duration(days: 1)));
    }
    if (next.isAfter(today)) return;
    ref.read(selectedDayProvider.notifier).state = next;
  }

  Future<void> _selectDay(WorkSettings settings) async {
    final today = _dateOnly(DateTime.now());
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
    ref.read(selectedDayProvider.notifier).state = _dateOnly(selected);
  }

  // ── Punch actions ───────────────────────────────────────────────────────────

  Future<void> _registerPunch({
    required List<Punch> dayPunches,
    required bool isToday,
  }) async {
    final minTime = _minimumAllowedTime(dayPunches);
    final maxTime = isToday ? TimeOfDay.now() : null;

    if (!_hasAnyValidTime(minTime, maxTime)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(maxTime == null
            ? 'Non ci sono orari validi disponibili'
            : 'Non puoi aggiungere una timbratura: l\'ultima è già alle ${_formatTimeOfDay(maxTime)} o dopo.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    final suggested = _getSuggestedTime(
        minTime: minTime, maxTime: maxTime, isToday: isToday);
    final selected = await _showWheelTimePicker(
        initialTime: suggested, minTime: minTime, maxTime: maxTime);
    if (selected == null) return;

    if (!_isTimeValid(selected, minTime, maxTime)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_timeValidationMessage(selected, minTime, maxTime) ??
            'Orario non valido'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    final day = ref.read(selectedDayProvider);
    final timestamp = DateTime(
        day.year, day.month, day.day, selected.hour, selected.minute);
    await _savePunch(timestamp, dayPunches);
  }

  Future<void> _quickRegisterPunch(List<Punch> dayPunches) async {
    await _savePunch(DateTime.now(), dayPunches);
  }

  Future<void> _savePunch(
      DateTime timestamp, List<Punch> dayPunches) async {
    final type = _nextPunchType(dayPunches);
    final punch = Punch(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      timestamp: timestamp,
    );
    await ref.read(punchesProvider.notifier).add(punch);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(type == PunchType.entrata
          ? 'Timbratura di entrata registrata'
          : 'Timbratura di uscita registrata'),
    ));
  }

  Future<void> _deletePunch(String id) async {
    await ref.read(punchesProvider.notifier).delete(id);
  }

  Future<void> _editPunch(Punch punch, List<Punch> dayPunches) async {
    final index = dayPunches.indexOf(punch);
    final isToday = _isSameDay(punch.timestamp, DateTime.now());

    final TimeOfDay? minTime = index > 0
        ? TimeOfDay(
            hour: dayPunches[index - 1].timestamp.hour,
            minute: dayPunches[index - 1].timestamp.minute)
        : null;

    final TimeOfDay? maxTime = index < dayPunches.length - 1
        ? TimeOfDay(
            hour: dayPunches[index + 1].timestamp.hour,
            minute: dayPunches[index + 1].timestamp.minute)
        : isToday
            ? TimeOfDay.now()
            : null;

    final current = TimeOfDay(
        hour: punch.timestamp.hour, minute: punch.timestamp.minute);

    final selected = await _showWheelTimePicker(
      initialTime: current,
      minTime: minTime,
      maxTime: maxTime,
    );
    if (selected == null) return;

    final day = ref.read(selectedDayProvider);
    final newTimestamp = DateTime(
        day.year, day.month, day.day, selected.hour, selected.minute);

    final updated = Punch(
        id: punch.id, type: punch.type, timestamp: newTimestamp, note: punch.note);

    await ref.read(punchesProvider.notifier).editPunch(updated);
  }

  // ── Day options ─────────────────────────────────────────────────────────────

  Future<void> _setSmartWorking(bool value, DayOptions current) async {
    final day = ref.read(selectedDayProvider);
    final updated = value
        ? current.copyWith(smartWorking: true, lunchBreakEnabled: false)
        : current.copyWith(smartWorking: false);
    await ref.read(dayOptionsProvider(day).notifier).save(updated);
  }

  Future<void> _setLunchBreak(bool value, DayOptions current) async {
    final day = ref.read(selectedDayProvider);
    await ref
        .read(dayOptionsProvider(day).notifier)
        .save(current.copyWith(lunchBreakEnabled: value));
  }

  Future<void> _setHoliday(bool value, DayOptions current) async {
    final day = ref.read(selectedDayProvider);
    final updated = current.copyWith(holiday: value);
    await ref.read(dayOptionsProvider(day).notifier).save(updated);
  }

  // ── Time helpers ────────────────────────────────────────────────────────────

  PunchType _nextPunchType(List<Punch> dayPunches) {
    if (dayPunches.isEmpty) return PunchType.entrata;
    return dayPunches.last.type == PunchType.entrata
        ? PunchType.uscita
        : PunchType.entrata;
  }

  TimeOfDay? _minimumAllowedTime(List<Punch> dayPunches) {
    if (dayPunches.isEmpty) return null;
    final last = dayPunches.last;
    return TimeOfDay(
        hour: last.timestamp.hour, minute: last.timestamp.minute);
  }

  bool _hasAnyValidTime(TimeOfDay? min, TimeOfDay? max) {
    if (min == null || max == null) return true;
    return _toMinutes(min) < _toMinutes(max);
  }

  TimeOfDay _getSuggestedTime({
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
    required bool isToday,
  }) {
    TimeOfDay t;
    if (minTime != null && _toMinutes(minTime) >= _toMinutes(TimeOfDay.now())) {
      final next = DateTime.now()
          .copyWith(hour: minTime.hour, minute: minTime.minute)
          .add(const Duration(minutes: 1));
      t = TimeOfDay(hour: next.hour, minute: next.minute);
    } else if (isToday) {
      t = TimeOfDay.now();
    } else {
      t = const TimeOfDay(hour: 9, minute: 0);
    }
    if (maxTime != null && _toMinutes(t) > _toMinutes(maxTime)) t = maxTime;
    return t;
  }

  bool _isTimeValid(TimeOfDay t, TimeOfDay? min, TimeOfDay? max) {
    if (min != null && _toMinutes(t) <= _toMinutes(min)) return false;
    if (max != null && _toMinutes(t) > _toMinutes(max)) return false;
    return true;
  }

  String? _timeValidationMessage(
      TimeOfDay t, TimeOfDay? min, TimeOfDay? max) {
    if (min != null && _toMinutes(t) <= _toMinutes(min)) {
      return 'L\'orario deve essere successivo all\'ultima timbratura: ${_formatTimeOfDay(min)}';
    }
    if (max != null && _toMinutes(t) > _toMinutes(max)) {
      return 'Per oggi non puoi inserire un orario successivo all\'ora attuale: ${_formatTimeOfDay(max)}';
    }
    return null;
  }

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<TimeOfDay?> _showWheelTimePicker({
    required TimeOfDay initialTime,
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) {
    final day = ref.read(selectedDayProvider);
    return showModalBottomSheet<TimeOfDay>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WheelTimePicker(
        initialTime: initialTime,
        minTime: minTime,
        maxTime: maxTime,
        dateLabel: _formatDate(day),
        isTimeValid: _isTimeValid,
        getTimeValidationMessage: _timeValidationMessage,
      ),
    );
  }

  // ── Format helpers ──────────────────────────────────────────────────────────

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  String _formatTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  String _formatTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  String _dayName(int weekday) {
    const names = {
      1: 'Lunedì', 2: 'Martedì', 3: 'Mercoledì', 4: 'Giovedì',
      5: 'Venerdì', 6: 'Sabato', 7: 'Domenica',
    };
    return names[weekday] ?? '';
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(selectedDayProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final punchesAsync = ref.watch(punchesProvider);
    final optionsAsync = ref.watch(dayOptionsProvider(day));
    final resultAsync = ref.watch(selectedDayResultProvider);

    final isLoading = settingsAsync is AsyncLoading ||
        punchesAsync is AsyncLoading ||
        optionsAsync is AsyncLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Timbrature Badge')),
      drawer: _buildDrawer(),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : settingsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Errore: $e')),
              data: (settings) => punchesAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Errore: $e')),
                data: (allPunches) => optionsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Errore: $e')),
                  data: (options) {
                    final dayPunches = allPunches
                        .where((p) => _isSameDay(p.timestamp, day))
                        .toList();
                    final isToday = _isSameDay(day, DateTime.now());
                    final canGoNext =
                        _dateOnly(day).isBefore(_dateOnly(DateTime.now()));
                    final dayMode = _dayMode(options, settings, day);

                    return _buildBody(
                      day: day,
                      settings: settings,
                      options: options,
                      dayPunches: dayPunches,
                      resultAsync: resultAsync,
                      isToday: isToday,
                      canGoNext: canGoNext,
                      dayMode: dayMode,
                    );
                  },
                ),
              ),
            ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Colors.blueGrey),
            child: Text('Timbrature Badge',
                style: TextStyle(color: Colors.white, fontSize: 24)),
          ),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Impostazioni'),
            onTap: () async {
              Navigator.of(context).pop();
              await Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
              ref.invalidate(settingsProvider);
              ref.invalidate(punchesProvider);
            },
          ),
          ListTile(
            leading: const Icon(Icons.bar_chart),
            title: const Text('Statistiche'),
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const StatsScreen()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Storico'),
            onTap: () async {
              Navigator.of(context).pop();
              await Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
              ref.invalidate(punchesProvider);
            },
          ),
          ListTile(
            leading: const Icon(Icons.import_export),
            title: const Text('Dati'),
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const DataScreen()));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required DateTime day,
    required WorkSettings settings,
    required DayOptions options,
    required List<Punch> dayPunches,
    required AsyncValue<DayResult> resultAsync,
    required bool isToday,
    required bool canGoNext,
    required _DayMode dayMode,
  }) {
    final minTime = _minimumAllowedTime(dayPunches);
    final maxTime = isToday ? TimeOfDay.now() : null;
    final hasValidTime = _hasAnyValidTime(minTime, maxTime);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _buildDaySelector(
              day: day,
              settings: settings,
              canGoNext: canGoNext,
              isToday: isToday),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              children: [
                _buildSwitches(options),
                const SizedBox(height: 12),
                _buildWorkedCard(resultAsync, dayMode),
                if (dayMode == _DayMode.normal) ...[
                  _buildActionButtons(
                    dayPunches: dayPunches,
                    isToday: isToday,
                    hasValidTime: hasValidTime,
                    options: options,
                  ),
                  if (!hasValidTime)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Non ci sono orari validi disponibili per aggiungere una nuova timbratura.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.red.shade700, fontSize: 13),
                      ),
                    ),
                ],
                const SizedBox(height: 20),
                _buildPunchList(dayPunches, dayMode),
              ],
            ),
          ),
        ],
      ),
    );
  }

  DateTime _nearestWorkingDay(WorkSettings settings) {
    var day = _dateOnly(DateTime.now());
    while (!settings.isWorkingDay(day)) {
      day = _dateOnly(day.subtract(const Duration(days: 1)));
    }
    return day;
  }

  void _goToToday(WorkSettings settings) {
    ref.read(selectedDayProvider.notifier).state =
        _nearestWorkingDay(settings);
  }

  Widget _buildDaySelector({
    required DateTime day,
    required WorkSettings settings,
    required bool canGoNext,
    required bool isToday,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => _goToPreviousDay(settings),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => _selectDay(settings),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Text(_dayName(day.weekday),
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.grey)),
                          const SizedBox(height: 4),
                          Text(_formatDate(day),
                              style: Theme.of(context).textTheme.titleLarge),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: canGoNext ? () => _goToNextDay(settings) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Builder(builder: (context) {
              final target = _nearestWorkingDay(settings);
              if (day == target) return const SizedBox.shrink();
              final isActuallyToday = _isSameDay(target, DateTime.now());
              final label = isActuallyToday
                  ? 'Torna ad oggi'
                  : 'Torna a ${_dayName(target.weekday)} ${_formatDate(target)}';
              return Column(
                children: [
                  const Divider(height: 1),
                  TextButton.icon(
                    onPressed: () => _goToToday(settings),
                    icon: const Icon(Icons.today, size: 16),
                    label: Text(label),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitches(DayOptions options) {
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
            style:
                TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        children: [
          SwitchListTile(
            title: const Text('Festivo / Ferie'),
            subtitle: const Text('Escludi questo giorno dai calcoli'),
            secondary: const Icon(Icons.beach_access),
            value: options.holiday,
            onChanged: (v) => _setHoliday(v, options),
          ),
          SwitchListTile(
            title: const Text('Smart Working'),
            subtitle:
                const Text('Imposta automaticamente le ore lavorative'),
            secondary: const Icon(Icons.home_work),
            value: options.smartWorking,
            onChanged: options.holiday
                ? null
                : (v) => _setSmartWorking(v, options),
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
                : (v) => _setLunchBreak(v, options),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkedCard(
      AsyncValue<DayResult> resultAsync, _DayMode dayMode) {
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
                    loading: () =>
                        const SizedBox(height: 16, width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                    error: (e, _) =>
                        Text('Errore', style: TextStyle(color: Colors.red)),
                    data: (result) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${_formatDuration(result.worked)} / ${_formatDuration(result.expected)}'),
                        const SizedBox(height: 4),
                        ..._buildStatusLines(result, dayMode),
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

  List<Widget> _buildStatusLines(DayResult result, _DayMode dayMode) {
    switch (dayMode) {
      case _DayMode.holiday:
        return [
          const Text('Giorno di ferie attivo',
              style: TextStyle(color: Colors.blue))
        ];
      case _DayMode.smartWorking:
        return [
          const Text('Smart Working attivo',
              style: TextStyle(color: Colors.blue))
        ];
      case _DayMode.nonWorkingDay:
        return [
          const Text('Giorno non lavorativo',
              style: TextStyle(color: Colors.grey))
        ];
      case _DayMode.normal:
        final day = ref.read(selectedDayProvider);
        final allPunches = ref.read(punchesProvider).valueOrNull ?? [];
        final dayPunches =
            allPunches.where((p) => _isSameDay(p.timestamp, day)).toList();
        final hasOpen = dayPunches.isNotEmpty &&
            dayPunches.last.type == PunchType.entrata;

        return [
          if (result.remaining > Duration.zero)
            Text('Rimanente: ${_formatDuration(result.remaining)}',
                style: TextStyle(color: Colors.blue.shade700)),
          if (result.excess > Duration.zero)
            Text('Straordinario: +${_formatDuration(result.excess)}',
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
                'Uscita suggerita: ${_formatTime(result.suggestedExitTime!)}',
                style: TextStyle(
                    color: Colors.teal.shade700,
                    fontWeight: FontWeight.w600),
              ),
          ],
          if (result.lunchDeduction > Duration.zero)
            Text(
                'Deduzione pausa pranzo: -${_formatDuration(result.lunchDeduction)}',
                style: TextStyle(color: Colors.red.shade400)),
          if (result.lunchDeduction == Duration.zero &&
              result.breaksTaken > Duration.zero)
            Text('Pausa pranzo: ${_formatDuration(result.breaksTaken)}',
                style: TextStyle(color: Colors.grey.shade600)),
        ];
    }
  }

  Widget _buildActionButtons({
    required List<Punch> dayPunches,
    required bool isToday,
    required bool hasValidTime,
    required DayOptions options,
  }) {
    final type = _nextPunchType(dayPunches);
    final color = type == PunchType.entrata ? Colors.green : Colors.red;
    final icon = type == PunchType.entrata ? Icons.login : Icons.logout;
    final label =
        type == PunchType.entrata ? 'Aggiungi Entrata' : 'Aggiungi Uscita';

    final buttonStyle = ElevatedButton.styleFrom(
      backgroundColor: color,
      disabledBackgroundColor: Colors.grey.shade300,
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.grey.shade600,
    );

    return Column(
      children: [
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            onPressed: hasValidTime
                ? () => _registerPunch(
                    dayPunches: dayPunches, isToday: isToday)
                : null,
            icon: Icon(icon),
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child:
                    Text(label, style: const TextStyle(fontSize: 18))),
            style: buttonStyle,
          ),
        ),
        if (isToday && hasValidTime) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: () => _quickRegisterPunch(dayPunches),
              icon: Icon(icon),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Builder(builder: (_) {
                  final now = TimeOfDay.now();
                  final h = now.hour.toString().padLeft(2, '0');
                  final m = now.minute.toString().padLeft(2, '0');
                  final t =
                      type == PunchType.entrata ? 'Entrata' : 'Uscita';
                  return Text('Timbratura rapida ($t - $h:$m)',
                      style: const TextStyle(fontSize: 18));
                }),
              ),
              style: buttonStyle,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPunchList(List<Punch> dayPunches, _DayMode dayMode) {
    if (dayMode != _DayMode.normal) return const SizedBox.shrink();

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
              subtitle: Text(_formatTime(punch.timestamp)),
              onTap: () => _editPunch(punch, dayPunches),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deletePunch(punch.id),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ── Pure helpers ────────────────────────────────────────────────────────────

  _DayMode _dayMode(
      DayOptions options, WorkSettings settings, DateTime day) {
    if (options.holiday) return _DayMode.holiday;
    if (options.smartWorking) return _DayMode.smartWorking;
    if (!settings.isWorkingDay(day)) return _DayMode.nonWorkingDay;
    return _DayMode.normal;
  }

  static DateTime _dateOnly(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day);

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

// ── WheelTimePicker ───────────────────────────────────────────────────────────

class _WheelTimePicker extends StatefulWidget {
  final TimeOfDay initialTime;
  final TimeOfDay? minTime;
  final TimeOfDay? maxTime;
  final String dateLabel;
  final bool Function(TimeOfDay, TimeOfDay?, TimeOfDay?) isTimeValid;
  final String? Function(TimeOfDay, TimeOfDay?, TimeOfDay?)
      getTimeValidationMessage;

  const _WheelTimePicker({
    required this.initialTime,
    required this.minTime,
    required this.maxTime,
    required this.dateLabel,
    required this.isTimeValid,
    required this.getTimeValidationMessage,
  });

  @override
  State<_WheelTimePicker> createState() => _WheelTimePickerState();
}

class _WheelTimePickerState extends State<_WheelTimePicker> {
  late int _selectedHour = widget.initialTime.hour;
  late int _selectedMinute = widget.initialTime.minute;

  TimeOfDay get _selectedTime =>
      TimeOfDay(hour: _selectedHour, minute: _selectedMinute);

  bool get _isValid =>
      widget.isTimeValid(_selectedTime, widget.minTime, widget.maxTime);

  String? get _validationMessage => widget.getTimeValidationMessage(
      _selectedTime, widget.minTime, widget.maxTime);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 20),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Seleziona orario',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 6),
            Text(widget.dateLabel,
                style: TextStyle(color: Colors.grey.shade600)),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: Row(
                children: [
                  Expanded(
                    child: CupertinoPicker(
                      scrollController:
                          FixedExtentScrollController(initialItem: _selectedHour),
                      itemExtent: 44,
                      onSelectedItemChanged: (v) =>
                          setState(() => _selectedHour = v),
                      children: List.generate(
                        24,
                        (i) => Center(
                            child: Text(i.toString().padLeft(2, '0'),
                                style: const TextStyle(fontSize: 24))),
                      ),
                    ),
                  ),
                  const Text(':',
                      style: TextStyle(
                          fontSize: 28, fontWeight: FontWeight.bold)),
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: FixedExtentScrollController(
                          initialItem: _selectedMinute),
                      itemExtent: 44,
                      onSelectedItemChanged: (v) =>
                          setState(() => _selectedMinute = v),
                      children: List.generate(
                        60,
                        (i) => Center(
                            child: Text(i.toString().padLeft(2, '0'),
                                style: const TextStyle(fontSize: 24))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_validationMessage != null)
              Text(
                _validationMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _isValid ? Colors.grey.shade600 : Colors.red,
                  fontWeight:
                      _isValid ? FontWeight.normal : FontWeight.w600,
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annulla'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isValid
                        ? () => Navigator.of(context).pop(_selectedTime)
                        : null,
                    child: const Text('Conferma'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
