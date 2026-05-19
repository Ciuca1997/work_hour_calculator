import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:work_hour_calculator/punch.dart';
import 'package:work_hour_calculator/day_options.dart';
import 'package:work_hour_calculator/day_options_storage_service.dart';
import 'package:work_hour_calculator/punch_storage_service.dart';
import 'package:work_hour_calculator/settings_storage_service.dart';
import 'package:work_hour_calculator/work_settings.dart';
import 'history_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';

enum _DayMode { holiday, smartWorking, nonWorkingDay, normal }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PunchStorageService _storageService = PunchStorageService();
  final SettingsStorageService _settingsService = SettingsStorageService();
  final DayOptionsStorageService _dayOptionsService = DayOptionsStorageService();

  static const _csvChannel = MethodChannel('com.ciucaloni.workhourcalculator/csv_import');

  List<Punch> _allPunches = [];
  bool _isLoading = true;
  Timer? _clockTimer;
  WorkSettings _settings = const WorkSettings();
  DayOptions _dayOptions = const DayOptions();

  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();

    _loadData().then((_) {
      if (!mounted) return;
      setState(() {
        _selectedDay = _dateOnly(DateTime.now());
        while (!_settings.isWorkingDay(_selectedDay)) {
          _selectedDay = _dateOnly(_selectedDay.subtract(const Duration(days: 1)));
        }
      });
      _loadDayOptions();
      _checkOpenedFile();
    });

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isSelectedDayToday) setState(() {});
    });
  }

  Future<void> _checkOpenedFile() async {
    try {
      final String? content = await _csvChannel.invokeMethod('getOpenedFile');
      if (content == null || !mounted) return;

      final punches = _storageService.parseCsv(content);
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

      await _storageService.importPunches(
        punches,
        replace: action == 'replace',
      );

      await _loadData();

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
    } on PlatformException {
      // No file opened via intent
    }
  }

  Future<void> _loadData() async {
    await Future.wait([_loadPunches(), _loadSettings(), _loadDayOptions()]);
  }

  Future<void> _loadSettings() async {
    final settings = await _settingsService.getSettings();
    if (!mounted) return;
    setState(() {
      _settings = settings;
    });
  }

  Future<void> _loadDayOptions() async {
    final options = await _dayOptionsService.getOptionsForDay(
      _selectedDay,
      settings: _settings,
    );
    if (!mounted) return;
    setState(() {
      _dayOptions = options;
    });
  }

  Future<void> _setSmartWorking(bool value) async {
    final updated = value
        ? _dayOptions.copyWith(smartWorking: true, lunchBreakEnabled: false)
        : _dayOptions.copyWith(smartWorking: false);
    await _dayOptionsService.saveOptionsForDay(_selectedDay, updated);
    setState(() {
      _dayOptions = updated;
    });
  }

  Future<void> _setLunchBreak(bool value) async {
    final updated = _dayOptions.copyWith(lunchBreakEnabled: value);
    await _dayOptionsService.saveOptionsForDay(_selectedDay, updated);
    setState(() {
      _dayOptions = updated;
    });
  }

  Future<void> _setHoliday(bool value) async {
    final updated = _dayOptions.copyWith(holiday: value);
    if(value){
      _dayOptions.copyWith(smartWorking: false,lunchBreakEnabled: false);
    }

    await _dayOptionsService.saveOptionsForDay(_selectedDay, updated);
    setState(() {
      _dayOptions = updated;
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPunches() async {
    final punches = await _storageService.getPunches();

    punches.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    if (!mounted) return;

    setState(() {
      _allPunches = punches;
      _isLoading = false;
    });
  }

  DateTime _dateOnly(DateTime dateTime) {
    return DateTime(dateTime.year, dateTime.month, dateTime.day);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool get _isSelectedDayToday {
    return _isSameDay(_selectedDay, DateTime.now());
  }

  bool get _canGoToNextDay {
    final today = _dateOnly(DateTime.now());
    return _dateOnly(_selectedDay).isBefore(today);
  }

  List<Punch> get _selectedDayPunches {
    final punches = _allPunches.where((punch) {
      return _isSameDay(punch.timestamp, _selectedDay);
    }).toList();

    punches.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    return punches;
  }

  Punch? get _lastPunchOfSelectedDay {
    final punches = _selectedDayPunches;

    if (punches.isEmpty) {
      return null;
    }

    return punches.last;
  }

  PunchType get _nextPunchType {
    final lastPunch = _lastPunchOfSelectedDay;

    if (lastPunch == null) {
      return PunchType.entrata;
    }

    if (lastPunch.type == PunchType.entrata) {
      return PunchType.uscita;
    }

    return PunchType.entrata;
  }

  String get _buttonText {
    return _nextPunchType == PunchType.entrata
        ? 'Aggiungi Entrata'
        : 'Aggiungi Uscita';
  }

  String get _quickPunchButtonText {
    final now = TimeOfDay.now();
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    final type = _nextPunchType == PunchType.entrata ? 'Entrata' : 'Uscita';
    return 'Timbratura rapida ($type - $hour:$minute)';
  }

  IconData get _buttonIcon {
    return _nextPunchType == PunchType.entrata ? Icons.login : Icons.logout;
  }

  Color get _buttonColor {
    return _nextPunchType == PunchType.entrata ? Colors.green : Colors.red;
  }

  TimeOfDay? get _minimumAllowedTime {
    final lastPunch = _lastPunchOfSelectedDay;

    if (lastPunch == null) {
      return null;
    }

    return TimeOfDay(
      hour: lastPunch.timestamp.hour,
      minute: lastPunch.timestamp.minute,
    );
  }

  TimeOfDay? get _maximumAllowedTime {
    if (!_isSelectedDayToday) {
      return null;
    }

    final now = DateTime.now();

    return TimeOfDay(hour: now.hour, minute: now.minute);
  }

  bool get _hasAnyValidTimeAvailable {
    final minTime = _minimumAllowedTime;
    final maxTime = _maximumAllowedTime;

    if (minTime == null || maxTime == null) {
      return true;
    }

    return _timeOfDayToMinutes(minTime) < _timeOfDayToMinutes(maxTime);
  }

  Future<void> _selectDay() async {
    final today = _dateOnly(DateTime.now());

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDay.isAfter(today) ? today : _selectedDay,
      firstDate: DateTime(2020),
      lastDate: today,
      selectableDayPredicate: (date) => _settings.isWorkingDay(date),
    );

    if (selectedDate == null) {
      return;
    }

    setState(() {
      _selectedDay = _dateOnly(selectedDate);
    });
    _loadDayOptions();
  }

  void _goToPreviousDay() {
    setState(() {
      _selectedDay = _dateOnly(_selectedDay.subtract(const Duration(days: 1)));
    });
    // Skip non-working days backwards
    while (!_settings.isWorkingDay(_selectedDay)) {
      _selectedDay = _dateOnly(_selectedDay.subtract(const Duration(days: 1)));
    }
    _loadDayOptions();
  }

  void _goToNextDay() {
    final today = _dateOnly(DateTime.now());
    var nextDay = _dateOnly(_selectedDay.add(const Duration(days: 1)));

    // Skip non-working days forwards
    while (!_settings.isWorkingDay(nextDay) && !nextDay.isAfter(today)) {
      nextDay = _dateOnly(nextDay.add(const Duration(days: 1)));
    }

    if (nextDay.isAfter(today)) {
      return;
    }

    setState(() {
      _selectedDay = nextDay;
    });
    _loadDayOptions();
  }

  Future<void> _registerPunch() async {
    if (!_hasAnyValidTimeAvailable) {
      final maxTime = _maximumAllowedTime;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            maxTime == null
                ? 'Non ci sono orari validi disponibili'
                : 'Non puoi aggiungere una timbratura: l’ultima timbratura è già alle ${_formatTimeOfDay(maxTime)} o dopo.',
          ),
          backgroundColor: Colors.red,
        ),
      );

      return;
    }

    final minTime = _minimumAllowedTime;
    final maxTime = _maximumAllowedTime;

    final suggestedTime = _getSuggestedInitialTime(
      minTime: minTime,
      maxTime: maxTime,
    );

    final selectedTime = await _showWheelTimePicker(
      initialTime: suggestedTime,
      minTime: minTime,
      maxTime: maxTime,
    );

    if (selectedTime == null) {
      return;
    }

    final isValid = _isTimeValid(
      selectedTime: selectedTime,
      minTime: minTime,
      maxTime: maxTime,
    );

    if (!isValid) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _getTimeValidationMessage(
                  selectedTime: selectedTime,
                  minTime: minTime,
                  maxTime: maxTime,
                ) ??
                'Orario non valido',
          ),
          backgroundColor: Colors.red,
        ),
      );

      return;
    }

    final selectedDateTime = DateTime(
      _selectedDay.year,
      _selectedDay.month,
      _selectedDay.day,
      selectedTime.hour,
      selectedTime.minute,
    );

    await _savePunchAndNotify(selectedDateTime);
  }

  Future<void> _quickRegisterPunch() async {
    await _savePunchAndNotify(DateTime.now());
  }

  Future<void> _savePunchAndNotify(DateTime timestamp) async {
    final punch = Punch(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: _nextPunchType,
      timestamp: timestamp,
    );

    await _storageService.savePunch(punch);
    await _loadPunches();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          punch.type == PunchType.entrata
              ? 'Timbratura di entrata registrata'
              : 'Timbratura di uscita registrata',
        ),
      ),
    );
  }

  Future<TimeOfDay?> _showWheelTimePicker({
    required TimeOfDay initialTime,
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) {
    return showModalBottomSheet<TimeOfDay>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WheelTimePicker(
        initialTime: initialTime,
        minTime: minTime,
        maxTime: maxTime,
        dateLabel: _formatDate(_selectedDay),
        isTimeValid: _isTimeValid,
        getTimeValidationMessage: _getTimeValidationMessage,
      ),
    );
  }

  TimeOfDay _getSuggestedInitialTime({
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) {
    TimeOfDay suggestedTime;
    TimeOfDay actualTime = TimeOfDay.now();

    if (minTime != null && minTime.compareTo(actualTime) > 0) {
      final lastPunchDateTime = DateTime(
        _selectedDay.year,
        _selectedDay.month,
        _selectedDay.day,
        minTime.hour,
        minTime.minute,
      );

      final nextMinute = lastPunchDateTime.add(const Duration(minutes: 1));

      suggestedTime = TimeOfDay(
        hour: nextMinute.hour,
        minute: nextMinute.minute,
      );
    } else if (_isSelectedDayToday) {
      suggestedTime = TimeOfDay.now();
    } else {
      suggestedTime = const TimeOfDay(hour: 9, minute: 0);
    }

    if (maxTime != null &&
        _timeOfDayToMinutes(suggestedTime) > _timeOfDayToMinutes(maxTime)) {
      suggestedTime = maxTime;
    }

    return suggestedTime;
  }

  int _timeOfDayToMinutes(TimeOfDay time) {
    return time.hour * 60 + time.minute;
  }

  bool _isTimeAfter(TimeOfDay a, TimeOfDay b) {
    return _timeOfDayToMinutes(a) > _timeOfDayToMinutes(b);
  }

  bool _isTimeValid({
    required TimeOfDay selectedTime,
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) {
    if (minTime != null && !_isTimeAfter(selectedTime, minTime)) {
      return false;
    }

    if (maxTime != null &&
        _timeOfDayToMinutes(selectedTime) > _timeOfDayToMinutes(maxTime)) {
      return false;
    }

    return true;
  }

  String? _getTimeValidationMessage({
    required TimeOfDay selectedTime,
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) {
    if (minTime != null && !_isTimeAfter(selectedTime, minTime)) {
      return 'L’orario deve essere successivo all’ultima timbratura: ${_formatTimeOfDay(minTime)}';
    }

    if (maxTime != null &&
        _timeOfDayToMinutes(selectedTime) > _timeOfDayToMinutes(maxTime)) {
      return 'Per oggi non puoi inserire un orario successivo all’ora attuale: ${_formatTimeOfDay(maxTime)}';
    }

    if (minTime != null && maxTime != null) {
      return 'Orario valido tra ${_formatTimeOfDay(minTime)} e ${_formatTimeOfDay(maxTime)}';
    }

    if (minTime != null) {
      return 'Orario successivo a ${_formatTimeOfDay(minTime)}';
    }

    if (maxTime != null) {
      return 'Orario massimo consentito: ${_formatTimeOfDay(maxTime)}';
    }

    return null;
  }

  Duration _truncateSeconds(Duration d) {
    return Duration(minutes: d.inMinutes);
  }

  Duration _calculateWorkedDuration() {
    final punches = _selectedDayPunches;

    Duration total = Duration.zero;
    Punch? currentEntry;

    for (final punch in punches) {
      if (punch.type == PunchType.entrata) {
        currentEntry = punch;
      } else if (punch.type == PunchType.uscita && currentEntry != null) {
        total += punch.timestamp.difference(currentEntry.timestamp);
        currentEntry = null;
      }
    }

    return _truncateSeconds(total);
  }

  /// Total gap time between uscita→entrata pairs (actual break taken).
  Duration _calculateBreaksTaken() {
    final punches = _selectedDayPunches;
    Duration total = Duration.zero;

    for (int i = 0; i < punches.length - 1; i++) {
      if (punches[i].type == PunchType.uscita &&
          punches[i + 1].type == PunchType.entrata) {
        total += punches[i + 1].timestamp.difference(punches[i].timestamp);
      }
    }

    return _truncateSeconds(total);
  }

  /// When lunch break is enabled, enforce the minimum lunch deduction.
  /// If actual breaks < min lunch, deduct the difference from worked hours.
  Duration get _lunchDeduction {
    if (!_dayOptions.lunchBreakEnabled || _dayOptions.smartWorking) {
      return Duration.zero;
    }

    final minLunch = Duration(minutes: _settings.minLunchBreakMinutes);
    final breaksTaken = _calculateBreaksTaken();

    if (breaksTaken >= minLunch) {
      return Duration.zero;
    }

    return minLunch - breaksTaken;
  }

  Duration get _effectiveWorkedDuration {
    if (_dayOptions.holiday) return Duration.zero;
    if (_dayOptions.smartWorking) {
      return _expectedWorkDuration;
    }
    final worked = _calculateWorkedDuration();
    final deduction = _lunchDeduction;
    final net = worked - deduction;
    return net.isNegative ? Duration.zero : net;
  }

  Duration get _expectedWorkDuration {
    if (_dayOptions.holiday) return Duration.zero;
    return _settings.workDurationFor(_selectedDay);
  }

  Duration get _remainingDuration {
    final worked = _effectiveWorkedDuration;
    final expected = _expectedWorkDuration;
    final remaining = expected - worked;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Duration get _excessDuration {
    final worked = _effectiveWorkedDuration;
    final expected = _expectedWorkDuration;
    final excess = worked - expected;
    return excess.isNegative ? Duration.zero : excess;
  }

  bool get _isSelectedDayWorkingDay {
    return _settings.isWorkingDay(_selectedDay);
  }

  _DayMode get _dayMode {
    if (_dayOptions.holiday) return _DayMode.holiday;
    if (_dayOptions.smartWorking) return _DayMode.smartWorking;
    if (!_isSelectedDayWorkingDay) return _DayMode.nonWorkingDay;
    return _DayMode.normal;
  }

  bool get _hasOpenPunch {
    final lastPunch = _lastPunchOfSelectedDay;
    return lastPunch != null && lastPunch.type == PunchType.entrata;
  }

  /// Calculate the suggested exit time to complete the day.
  /// Returns null if there's no open punch or it's not a working day.
  DateTime? get _suggestedExitTime {
    if (!_hasOpenPunch || !_isSelectedDayWorkingDay || _dayOptions.smartWorking) {
      return null;
    }

    final lastPunch = _lastPunchOfSelectedDay!;
    final expected = _expectedWorkDuration;
    final closedWork = _calculateWorkedDuration();
    final breaksTaken = _calculateBreaksTaken();
    final needed = expected - closedWork;

    if (needed <= Duration.zero) {
      return null;
    }

    // If lunch is enabled and breaks taken so far are less than the minimum,
    // add the remaining lunch time the user still needs to take.
    Duration lunchToAdd = Duration.zero;
    if (_dayOptions.lunchBreakEnabled) {
      final minLunch = Duration(minutes: _settings.minLunchBreakMinutes);
      if (breaksTaken < minLunch) {
        lunchToAdd = minLunch - breaksTaken;
      }
    }

    return lastPunch.timestamp.add(needed + lunchToAdd);
  }

  Future<void> _deletePunch(String id) async {
    await _storageService.deletePunch(id);
    await _loadPunches();
  }

  String _formatDate(DateTime dateTime) {
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final year = dateTime.year.toString();

    return '$day/$month/$year';
  }

  String _dayName(int weekday) {
    const names = {
      1: 'Lunedì',
      2: 'Martedì',
      3: 'Mercoledì',
      4: 'Giovedì',
      5: 'Venerdì',
      6: 'Sabato',
      7: 'Domenica',
    };
    return names[weekday] ?? '';
  }

  String _formatTime(DateTime dateTime) {
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);

    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Timbrature Badge'),
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(
                color: Colors.blueGrey,
              ),
              child: Text(
                'Timbrature Badge',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Impostazioni'),
              onTap: () async {
                Navigator.of(context).pop();
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                await _loadData();
              },
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart),
              title: const Text('Statistiche'),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StatsScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Storico'),
              onTap: () async {
                Navigator.of(context).pop();
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const HistoryScreen()),
                );
                await _loadPunches();
              },
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  _buildDaySelector(),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      children: [
                        _buildSwitches(),
                        const SizedBox(height: 12),
                        _buildWorkedDurationCard(),
                        _buildActionButtons(),
                        if (!_hasAnyValidTimeAvailable && !_dayOptions.holiday && !_dayOptions.smartWorking)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Non ci sono orari validi disponibili per aggiungere una nuova timbratura.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.red.shade700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                        _buildPunchList(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDaySelector() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            IconButton(
              onPressed: _goToPreviousDay,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: InkWell(
                onTap: _selectDay,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        _dayName(_selectedDay.weekday),
                        style: const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatDate(_selectedDay),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: _canGoToNextDay ? _goToNextDay : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitches() {
    // Build a summary for the collapsed state
    final List<String> activeOptions = [];
    if (_dayOptions.holiday) activeOptions.add('Festivo');
    if (_dayOptions.smartWorking) activeOptions.add('Smart Working');
    if (_dayOptions.lunchBreakEnabled && !_dayOptions.smartWorking && !_dayOptions.holiday) {
      activeOptions.add('Pausa pranzo');
    }
    final subtitle = activeOptions.isEmpty ? 'Nessuna opzione attiva' : activeOptions.join(' • ');

    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.tune),
        title: const Text('Opzioni giornata'),
        subtitle: Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        children: [
          SwitchListTile(
            title: const Text('Festivo / Ferie'),
            subtitle: const Text('Escludi questo giorno dai calcoli'),
            secondary: const Icon(Icons.beach_access),
            value: _dayOptions.holiday,
            onChanged: (value) => _setHoliday(value),
          ),
          SwitchListTile(
            title: const Text('Smart Working'),
            subtitle: const Text('Imposta automaticamente le ore lavorative'),
            secondary: const Icon(Icons.home_work),
            value: _dayOptions.smartWorking,
            onChanged: _dayOptions.holiday
                ? null
                : (value) => _setSmartWorking(value),
          ),
          SwitchListTile(
            title: const Text('Pausa pranzo'),
            subtitle: Text(
              _dayOptions.smartWorking
                  ? 'Disabilitata in smart working'
                  : 'Includi la pausa pranzo nel calcolo',
            ),
            secondary: const Icon(Icons.restaurant),
            value: _dayOptions.lunchBreakEnabled,
            onChanged: _dayOptions.smartWorking || _dayOptions.holiday
                ? null
                : (value) => _setLunchBreak(value),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkedDurationCard() {
    final workedDuration = _effectiveWorkedDuration;
    final expected = _expectedWorkDuration;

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
                  const Text(
                    'Totale lavorato',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text('${_formatDuration(workedDuration)} / ${_formatDuration(expected)}'),
                  const SizedBox(height: 4),
                  ..._buildDayStatusLines(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildDayStatusLines() {
    switch (_dayMode) {
      case _DayMode.holiday:
        return [
          const Text('Giorno di ferie attivo', style: TextStyle(color: Colors.blue)),
        ];

      case _DayMode.smartWorking:
        return [
          const Text('Smart Working attivo', style: TextStyle(color: Colors.blue)),
        ];

      case _DayMode.nonWorkingDay:
        return [
          const Text('Giorno non lavorativo', style: TextStyle(color: Colors.grey)),
        ];

      case _DayMode.normal:
        final remaining = _remainingDuration;
        final excess = _excessDuration;
        final breaksTaken = _calculateBreaksTaken();
        return [
          if (remaining > Duration.zero)
            Text('Rimanente: ${_formatDuration(remaining)}',
                style: TextStyle(color: Colors.blue.shade700)),
          if (excess > Duration.zero)
            Text('Straordinario: +${_formatDuration(excess)}',
                style: TextStyle(color: Colors.purple.shade700)),
          if (remaining == Duration.zero && excess == Duration.zero)
            const Text('Giornata completata ✓', style: TextStyle(color: Colors.green)),
          if (_hasOpenPunch) ...[
            const Text('Timbratura aperta', style: TextStyle(color: Colors.orange)),
            if (_suggestedExitTime != null)
              Text(
                'Uscita suggerita: ${_formatTime(_suggestedExitTime!)}',
                style: TextStyle(color: Colors.teal.shade700, fontWeight: FontWeight.w600),
              ),
          ],
          if (_dayOptions.lunchBreakEnabled && _lunchDeduction > Duration.zero)
            Text('Deduzione pausa pranzo: -${_formatDuration(_lunchDeduction)}',
                style: TextStyle(color: Colors.red.shade400)),
          if (_dayOptions.lunchBreakEnabled && _lunchDeduction == Duration.zero && breaksTaken > Duration.zero)
            Text('Pausa pranzo: ${_formatDuration(breaksTaken)}',
                style: TextStyle(color: Colors.grey.shade600)),
        ];
    }
  }

  Widget _buildActionButtons() {
    if (_dayMode != _DayMode.normal) {
      return const SizedBox.shrink();
    }

    final buttonStyle = ElevatedButton.styleFrom(
      backgroundColor: _buttonColor,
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
            onPressed: _hasAnyValidTimeAvailable ? _registerPunch : null,
            icon: Icon(_buttonIcon),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_buttonText, style: const TextStyle(fontSize: 18)),
            ),
            style: buttonStyle,
          ),
        ),
        if (_isSelectedDayToday && _hasAnyValidTimeAvailable) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: _quickRegisterPunch,
              icon: Icon(_buttonIcon),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _quickPunchButtonText,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
              style: buttonStyle,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPunchList() {
    if (_dayMode != _DayMode.normal) {
      return const SizedBox.shrink();
    }

    final dailyPunches = _selectedDayPunches;

    if (dailyPunches.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('Nessuna timbratura per questo giorno'),
        ),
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
                Text(
                  'Timbrature',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ],
            ),
          ),
          ...dailyPunches.map((punch) {
            final isEntry = punch.type == PunchType.entrata;
            return ListTile(
              leading: Icon(
                isEntry ? Icons.login : Icons.logout,
                color: isEntry ? Colors.green : Colors.red,
              ),
              title: Text(isEntry ? 'Entrata' : 'Uscita'),
              subtitle: Text(_formatTime(punch.timestamp)),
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
}

class _WheelTimePicker extends StatefulWidget {
  final TimeOfDay initialTime;
  final TimeOfDay? minTime;
  final TimeOfDay? maxTime;
  final String dateLabel;
  final bool Function({
    required TimeOfDay selectedTime,
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) isTimeValid;
  final String? Function({
    required TimeOfDay selectedTime,
    required TimeOfDay? minTime,
    required TimeOfDay? maxTime,
  }) getTimeValidationMessage;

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

  bool get _isValid => widget.isTimeValid(
        selectedTime: _selectedTime,
        minTime: widget.minTime,
        maxTime: widget.maxTime,
      );

  String? get _validationMessage => widget.getTimeValidationMessage(
        selectedTime: _selectedTime,
        minTime: widget.minTime,
        maxTime: widget.maxTime,
      );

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
              child: Text(
                'Seleziona orario',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.dateLabel,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: Row(
                children: [
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: FixedExtentScrollController(
                        initialItem: _selectedHour,
                      ),
                      itemExtent: 44,
                      onSelectedItemChanged: (value) {
                        setState(() => _selectedHour = value);
                      },
                      children: List.generate(24, (index) {
                        return Center(
                          child: Text(
                            index.toString().padLeft(2, '0'),
                            style: const TextStyle(fontSize: 24),
                          ),
                        );
                      }),
                    ),
                  ),
                  const Text(
                    ':',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: FixedExtentScrollController(
                        initialItem: _selectedMinute,
                      ),
                      itemExtent: 44,
                      onSelectedItemChanged: (value) {
                        setState(() => _selectedMinute = value);
                      },
                      children: List.generate(60, (index) {
                        return Center(
                          child: Text(
                            index.toString().padLeft(2, '0'),
                            style: const TextStyle(fontSize: 24),
                          ),
                        );
                      }),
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
                  fontWeight: _isValid ? FontWeight.normal : FontWeight.w600,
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
