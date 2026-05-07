import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:work_hour_calculator/punch.dart';
import 'package:work_hour_calculator/punch_storage_service.dart';
import 'history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PunchStorageService _storageService = PunchStorageService();

  List<Punch> _allPunches = [];
  bool _isLoading = true;

  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    _selectedDay = _dateOnly(DateTime.now());
    _loadPunches();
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
    return DateTime(
      dateTime.year,
      dateTime.month,
      dateTime.day,
    );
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

  String get _quickPunchButtonText{
    String time = "${TimeOfDay.now().hour}:${TimeOfDay.now().minute}";
    return"Timbratura rapida(${_nextPunchType == PunchType.entrata ? "Entrata" : "Uscita"} - $time)";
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

    return TimeOfDay(
      hour: now.hour,
      minute: now.minute,
    );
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
    );

    if (selectedDate == null) {
      return;
    }

    setState(() {
      _selectedDay = _dateOnly(selectedDate);
    });
  }

  void _goToPreviousDay() {
    setState(() {
      _selectedDay = _dateOnly(
        _selectedDay.subtract(const Duration(days: 1)),
      );
    });
  }

  void _goToNextDay() {
    final today = _dateOnly(DateTime.now());
    final nextDay = _dateOnly(
      _selectedDay.add(const Duration(days: 1)),
    );

    if (nextDay.isAfter(today)) {
      return;
    }

    setState(() {
      _selectedDay = nextDay;
    });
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

    final punch = Punch(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: _nextPunchType,
      timestamp: selectedDateTime,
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

  Future<void> _quickRegisterPunch() async{
    final selectedDateTime = DateTime.now();

    final punch = Punch(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: _nextPunchType,
      timestamp: selectedDateTime,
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
  }) async {
    int selectedHour = initialTime.hour;
    int selectedMinute = initialTime.minute;

    return showModalBottomSheet<TimeOfDay>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final selectedTime = TimeOfDay(
              hour: selectedHour,
              minute: selectedMinute,
            );

            final isValid = _isTimeValid(
              selectedTime: selectedTime,
              minTime: minTime,
              maxTime: maxTime,
            );

            final validationMessage = _getTimeValidationMessage(
              selectedTime: selectedTime,
              minTime: minTime,
              maxTime: maxTime,
            );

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
                    Text(
                      'Seleziona orario',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatDate(_selectedDay),
                      style: TextStyle(
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 180,
                      child: Row(
                        children: [
                          Expanded(
                            child: CupertinoPicker(
                              scrollController: FixedExtentScrollController(
                                initialItem: selectedHour,
                              ),
                              itemExtent: 44,
                              onSelectedItemChanged: (value) {
                                setModalState(() {
                                  selectedHour = value;
                                });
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
                                initialItem: selectedMinute,
                              ),
                              itemExtent: 44,
                              onSelectedItemChanged: (value) {
                                setModalState(() {
                                  selectedMinute = value;
                                });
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
                    if (validationMessage != null)
                      Text(
                        validationMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isValid ? Colors.grey.shade600 : Colors.red,
                          fontWeight:
                              isValid ? FontWeight.normal : FontWeight.w600,
                        ),
                      ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                            },
                            child: const Text('Annulla'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isValid
                                ? () {
                                    Navigator.of(context).pop(
                                      TimeOfDay(
                                        hour: selectedHour,
                                        minute: selectedMinute,
                                      ),
                                    );
                                  }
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
          },
        );
      },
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

      final nextMinute = lastPunchDateTime.add(
        const Duration(minutes: 1),
      );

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
        _timeOfDayToMinutes(suggestedTime) >
            _timeOfDayToMinutes(maxTime)) {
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

    return total;
  }

  bool get _hasOpenPunch {
    final lastPunch = _lastPunchOfSelectedDay;
    return lastPunch != null && lastPunch.type == PunchType.entrata;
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
    final dailyPunches = _selectedDayPunches;
    final workedDuration = _calculateWorkedDuration();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Timbrature Badge'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const HistoryScreen(),
                ),
              );

              await _loadPunches();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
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
                                    const Text(
                                      'Giorno selezionato',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _formatDate(_selectedDay),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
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
                  ),
                  const SizedBox(height: 16),
                  Card(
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
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(_formatDuration(workedDuration)),
                                if (_hasOpenPunch)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Timbratura aperta',
                                      style: TextStyle(
                                        color: Colors.orange,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: _hasAnyValidTimeAvailable
                          ? _registerPunch
                          : null,
                      icon: Icon(_buttonIcon),
                      label: Text(
                        _buttonText,
                        style: const TextStyle(fontSize: 18),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _buttonColor,
                        disabledBackgroundColor: Colors.grey.shade300,
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: _hasAnyValidTimeAvailable
                          ? _quickRegisterPunch
                          : null,
                      icon: Icon(_buttonIcon),
                      label: Text(
                        _quickPunchButtonText,
                        style: const TextStyle(fontSize: 18),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _buttonColor,
                        disabledBackgroundColor: Colors.grey.shade300,
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  if (!_hasAnyValidTimeAvailable)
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
                  Expanded(
                    child: dailyPunches.isEmpty
                        ? const Center(
                            child: Text(
                              'Nessuna timbratura per questo giorno',
                            ),
                          )
                        : ListView.separated(
                            itemCount: dailyPunches.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final punch = dailyPunches[index];
                              final isEntry =
                                  punch.type == PunchType.entrata;

                              return ListTile(
                                leading: Icon(
                                  isEntry ? Icons.login : Icons.logout,
                                  color: isEntry ? Colors.green : Colors.red,
                                ),
                                title: Text(
                                  isEntry ? 'Entrata' : 'Uscita',
                                ),
                                subtitle: Text(
                                  _formatTime(punch.timestamp),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _deletePunch(punch.id),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}