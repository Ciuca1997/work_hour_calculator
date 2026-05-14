import 'package:flutter/material.dart';
import 'package:work_hour_calculator/day_options_storage_service.dart';
import 'package:work_hour_calculator/punch.dart';
import 'package:work_hour_calculator/punch_storage_service.dart';
import 'package:work_hour_calculator/settings_storage_service.dart';

class _DayStats {
  final DateTime date;
  final Duration worked;
  final Duration expected;
  final bool smartWorking;
  final DateTime? firstEntry;
  final DateTime? lastExit;

  _DayStats({
    required this.date,
    required this.worked,
    required this.expected,
    required this.smartWorking,
    this.firstEntry,
    this.lastExit,
  });

  Duration get difference => worked - expected;
}

class _WeekStats {
  final DateTime weekStart;
  final DateTime weekEnd;
  final Duration totalWorked;
  final Duration totalExpected;
  final Duration difference;
  final List<_DayStats> days;

  _WeekStats({
    required this.weekStart,
    required this.weekEnd,
    required this.totalWorked,
    required this.totalExpected,
    required this.difference,
    required this.days,
  });
}

class _MonthStats {
  final int year;
  final int month;
  final Duration totalWorked;
  final Duration totalExpected;
  final Duration difference;
  final int daysWorked;
  final int daysExpected;

  _MonthStats({
    required this.year,
    required this.month,
    required this.totalWorked,
    required this.totalExpected,
    required this.difference,
    required this.daysWorked,
    required this.daysExpected,
  });
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen>
    with SingleTickerProviderStateMixin {
  final PunchStorageService _punchService = PunchStorageService();
  final SettingsStorageService _settingsService = SettingsStorageService();
  final DayOptionsStorageService _dayOptionsService =
      DayOptionsStorageService();

  late final TabController _tabController;
  List<_WeekStats> _weeks = [];
  List<_MonthStats> _months = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadStats();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  DateTime _weekStart(DateTime date) {
    final d = _dateOnly(date);
    return DateTime(d.year, d.month, d.day - (d.weekday - 1));
  }

  Future<void> _loadStats() async {
    final punches = await _punchService.getPunches();
    final settings = await _settingsService.getSettings();

    if (punches.isEmpty) {
      if (!mounted) return;
      setState(() {
        _weeks = [];
        _months = [];
        _isLoading = false;
      });
      return;
    }

    punches.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final firstDay = _dateOnly(punches.first.timestamp);
    final today = _dateOnly(DateTime.now());

    final Map<DateTime, List<Punch>> punchesByDay = {};
    for (final punch in punches) {
      final day = _dateOnly(punch.timestamp);
      punchesByDay.putIfAbsent(day, () => []).add(punch);
    }

    // Build weeks
    final List<_WeekStats> weeks = [];
    var currentWeekStart = _weekStart(firstDay);

    while (!currentWeekStart.isAfter(today)) {
      final weekEnd = DateTime(
        currentWeekStart.year,
        currentWeekStart.month,
        currentWeekStart.day + 6,
      );

      Duration totalWorked = Duration.zero;
      Duration totalExpected = Duration.zero;
      final List<_DayStats> days = [];

      for (int i = 0; i < 7; i++) {
        final day = DateTime(
          currentWeekStart.year,
          currentWeekStart.month,
          currentWeekStart.day + i,
        );

        final dayPunches = punchesByDay[day] ?? [];
        final dayOptions = await _dayOptionsService.getOptionsForDay(
          day,
          settings: settings,
        );

        if (dayOptions.holiday) continue;

        final expected = settings.isWorkingDay(day)
            ? settings.workDurationFor(day)
            : Duration.zero;

        if (settings.isWorkingDay(day)) {
          totalExpected += expected;
        }

        if (day.isAfter(today)) continue;

        Duration worked;
        DateTime? firstEntry;
        DateTime? lastExit;

        if (dayOptions.smartWorking && settings.isWorkingDay(day)) {
          worked = settings.workDurationFor(day);
        } else {
          final sorted = List<Punch>.from(dayPunches)
            ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

          worked = _calculateWorkedForPunches(sorted);

          if (dayOptions.lunchBreakEnabled && !dayOptions.smartWorking) {
            final breaksTaken = _calculateBreaksForPunches(sorted);
            final minLunch = Duration(minutes: settings.minLunchBreakMinutes);
            if (breaksTaken < minLunch) {
              final deduction = minLunch - breaksTaken;
              worked = worked - deduction;
              if (worked.isNegative) worked = Duration.zero;
            }
          }

          if (sorted.isNotEmpty) {
            final entries =
                sorted.where((p) => p.type == PunchType.entrata).toList();
            final exits =
                sorted.where((p) => p.type == PunchType.uscita).toList();
            if (entries.isNotEmpty) firstEntry = entries.first.timestamp;
            if (exits.isNotEmpty) lastExit = exits.last.timestamp;
          }
        }

        totalWorked += worked;

        days.add(_DayStats(
          date: day,
          worked: worked,
          expected: expected,
          smartWorking: dayOptions.smartWorking,
          firstEntry: firstEntry,
          lastExit: lastExit,
        ));
      }

      if (totalWorked > Duration.zero || totalExpected > Duration.zero) {
        weeks.add(_WeekStats(
          weekStart: currentWeekStart,
          weekEnd: weekEnd,
          totalWorked: totalWorked,
          totalExpected: totalExpected,
          difference: totalWorked - totalExpected,
          days: days,
        ));
      }

      currentWeekStart = DateTime(
        currentWeekStart.year,
        currentWeekStart.month,
        currentWeekStart.day + 7,
      );
    }

    // Build monthly stats
    final List<_MonthStats> months = [];
    var currentMonth = DateTime(firstDay.year, firstDay.month);

    while (!currentMonth.isAfter(today)) {
      final nextMonth = DateTime(currentMonth.year, currentMonth.month + 1);

      Duration totalWorked = Duration.zero;
      Duration totalExpected = Duration.zero;
      int daysWorked = 0;
      int daysExpected = 0;

      var d = currentMonth;
      while (d.isBefore(nextMonth)) {
        final dayOpts = await _dayOptionsService.getOptionsForDay(
          d,
          settings: settings,
        );
        if (!dayOpts.holiday && settings.isWorkingDay(d)) {
          totalExpected += settings.workDurationFor(d);
          daysExpected++;
        }
        d = DateTime(d.year, d.month, d.day + 1);
      }

      d = currentMonth;
      while (d.isBefore(nextMonth) && !d.isAfter(today)) {
        final dayPunches = punchesByDay[d] ?? [];
        final dayOptions = await _dayOptionsService.getOptionsForDay(
          d,
          settings: settings,
        );

        if (dayOptions.holiday) {
          d = DateTime(d.year, d.month, d.day + 1);
          continue;
        }

        Duration worked;
        if (dayOptions.smartWorking && settings.isWorkingDay(d)) {
          worked = settings.workDurationFor(d);
        } else {
          worked = _calculateWorkedForPunches(dayPunches);
          if (dayOptions.lunchBreakEnabled && !dayOptions.smartWorking) {
            final breaksTaken = _calculateBreaksForPunches(dayPunches);
            final minLunch = Duration(minutes: settings.minLunchBreakMinutes);
            if (breaksTaken < minLunch) {
              final deduction = minLunch - breaksTaken;
              worked = worked - deduction;
              if (worked.isNegative) worked = Duration.zero;
            }
          }
        }

        totalWorked += worked;
        if (worked > Duration.zero) daysWorked++;

        d = DateTime(d.year, d.month, d.day + 1);
      }

      if (totalWorked > Duration.zero || totalExpected > Duration.zero) {
        months.add(_MonthStats(
          year: currentMonth.year,
          month: currentMonth.month,
          totalWorked: totalWorked,
          totalExpected: totalExpected,
          difference: totalWorked - totalExpected,
          daysWorked: daysWorked,
          daysExpected: daysExpected,
        ));
      }

      currentMonth = nextMonth;
    }

    if (!mounted) return;
    setState(() {
      _weeks = weeks.reversed.toList();
      _months = months.reversed.toList();
      _isLoading = false;
    });
  }

  Duration _calculateWorkedForPunches(List<Punch> punches) {
    punches.sort((a, b) => a.timestamp.compareTo(b.timestamp));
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

  Duration _calculateBreaksForPunches(List<Punch> punches) {
    punches.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    Duration total = Duration.zero;

    for (int i = 0; i < punches.length - 1; i++) {
      if (punches[i].type == PunchType.uscita &&
          punches[i + 1].type == PunchType.entrata) {
        total += punches[i + 1].timestamp.difference(punches[i].timestamp);
      }
    }

    return total;
  }

  String _formatDuration(Duration duration) {
    final negative = duration.isNegative;
    final abs = duration.abs();
    final hours = abs.inHours;
    final minutes = abs.inMinutes.remainder(60);
    final formatted = '${hours}h ${minutes.toString().padLeft(2, '0')}m';
    return negative ? '-$formatted' : formatted;
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  String _formatTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  static const _shortDayNames = {
    1: 'Lun',
    2: 'Mar',
    3: 'Mer',
    4: 'Gio',
    5: 'Ven',
    6: 'Sab',
    7: 'Dom',
  };

  static const _monthNames = {
    1: 'Gennaio',
    2: 'Febbraio',
    3: 'Marzo',
    4: 'Aprile',
    5: 'Maggio',
    6: 'Giugno',
    7: 'Luglio',
    8: 'Agosto',
    9: 'Settembre',
    10: 'Ottobre',
    11: 'Novembre',
    12: 'Dicembre',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistiche'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Settimanale'),
            Tab(text: 'Mensile'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildWeeklyTab(),
                _buildMonthlyTab(),
              ],
            ),
    );
  }

  Widget _buildWeeklyTab() {
    if (_weeks.isEmpty) {
      return const Center(child: Text('Nessun dato disponibile'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _weeks.length,
      itemBuilder: (context, index) => _buildWeekCard(_weeks[index]),
    );
  }

  Widget _buildMonthlyTab() {
    if (_months.isEmpty) {
      return const Center(child: Text('Nessun dato disponibile'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _months.length,
      itemBuilder: (context, index) => _buildMonthCard(_months[index]),
    );
  }

  Widget _buildWeekCard(_WeekStats week) {
    Color diffColor;
    String diffLabel;
    if (week.difference > Duration.zero) {
      diffColor = Colors.purple.shade700;
      diffLabel = 'Straordinario: +${_formatDuration(week.difference)}';
    } else if (week.difference < Duration.zero) {
      diffColor = Colors.red.shade700;
      diffLabel = 'Mancante: ${_formatDuration(week.difference)}';
    } else {
      diffColor = Colors.green;
      diffLabel = 'In pari ✓';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          '${_formatDate(week.weekStart)} - ${_formatDate(week.weekEnd)}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${_formatDuration(week.totalWorked)} / ${_formatDuration(week.totalExpected)}',
            ),
            const SizedBox(height: 2),
            Text(
              diffLabel,
              style: TextStyle(color: diffColor, fontWeight: FontWeight.w600),
            ),
            Builder(builder: (_) {
              final totalExceeded = week.days.fold(
                Duration.zero,
                (sum, d) => d.difference > Duration.zero ? sum + d.difference : sum,
              );
              if (totalExceeded <= Duration.zero) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Eccedenze totali: +${_formatDuration(totalExceeded)}',
                  style: TextStyle(color: Colors.purple.shade400, fontSize: 12),
                ),
              );
            }),
          ],
        ),
        children: [
          if (week.days.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                children: week.days.map(_buildDayCard).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDayCard(_DayStats day) {
    final diff = day.difference;
    Color diffColor;
    String diffLabel;
    if (diff > Duration.zero) {
      diffColor = Colors.purple.shade700;
      diffLabel = '+${_formatDuration(diff)}';
    } else if (diff < Duration.zero) {
      diffColor = Colors.red.shade700;
      diffLabel = _formatDuration(diff);
    } else {
      diffColor = Colors.green;
      diffLabel = '✓';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '${_shortDayNames[day.date.weekday]} ${_formatDate(day.date)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (day.smartWorking) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Smart',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.blue.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  diffLabel,
                  style: TextStyle(
                      color: diffColor, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _infoChip(
                  Icons.timer_outlined,
                  '${_formatDuration(day.worked)} / ${_formatDuration(day.expected)}',
                ),
                if (day.firstEntry != null) ...[
                  const SizedBox(width: 8),
                  _infoChip(
                    Icons.login,
                    _formatTime(day.firstEntry!),
                    iconColor: Colors.green,
                  ),
                ],
                if (day.lastExit != null) ...[
                  const SizedBox(width: 8),
                  _infoChip(
                    Icons.logout,
                    _formatTime(day.lastExit!),
                    iconColor: Colors.red,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String label, {Color? iconColor}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: iconColor ?? Colors.grey.shade600),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),
      ],
    );
  }

  Widget _buildMonthCard(_MonthStats month) {
    Color diffColor;
    String diffLabel;
    if (month.difference > Duration.zero) {
      diffColor = Colors.purple.shade700;
      diffLabel = 'Straordinario: +${_formatDuration(month.difference)}';
    } else if (month.difference < Duration.zero) {
      diffColor = Colors.red.shade700;
      diffLabel = 'Mancante: ${_formatDuration(month.difference)}';
    } else {
      diffColor = Colors.green;
      diffLabel = 'In pari ✓';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_monthNames[month.month]} ${month.year}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_formatDuration(month.totalWorked)} / ${_formatDuration(month.totalExpected)}',
            ),
            const SizedBox(height: 4),
            Text(
              'Giorni lavorati: ${month.daysWorked} / ${month.daysExpected}',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 4),
            Text(
              diffLabel,
              style: TextStyle(color: diffColor, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
