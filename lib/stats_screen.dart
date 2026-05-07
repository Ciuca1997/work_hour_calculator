import 'package:flutter/material.dart';
import 'package:work_hour_calculator/day_options_storage_service.dart';
import 'package:work_hour_calculator/punch.dart';
import 'package:work_hour_calculator/punch_storage_service.dart';
import 'package:work_hour_calculator/settings_storage_service.dart';

class _WeekStats {
  final DateTime weekStart;
  final DateTime weekEnd;
  final Duration totalWorked;
  final Duration totalExpected;
  final Duration difference;
  final Map<DateTime, Duration> dailyWorked;

  _WeekStats({
    required this.weekStart,
    required this.weekEnd,
    required this.totalWorked,
    required this.totalExpected,
    required this.difference,
    required this.dailyWorked,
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

  /// Monday of the week containing [date].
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

    // Find all weeks that have punches
    final firstDay = _dateOnly(punches.first.timestamp);
    final today = _dateOnly(DateTime.now());

    final Map<DateTime, List<Punch>> punchesByDay = {};
    for (final punch in punches) {
      final day = _dateOnly(punch.timestamp);
      punchesByDay.putIfAbsent(day, () => []).add(punch);
    }

    // Build weeks from first punch's week to current week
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
      final Map<DateTime, Duration> dailyWorked = {};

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

        // Skip holiday days
        if (dayOptions.holiday) {
          if (day.isAfter(today)) continue;
          continue;
        }

        // Calculate worked duration for this day
        Duration worked;
        if (dayOptions.smartWorking && settings.isWorkingDay(day)) {
          worked = settings.workDurationFor(day);
        } else {
          worked = _calculateWorkedForPunches(dayPunches);
          if (dayOptions.lunchBreakEnabled && !dayOptions.smartWorking) {
            final breaksTaken = _calculateBreaksForPunches(dayPunches);
            final minLunch =
                Duration(minutes: settings.minLunchBreakMinutes);
            if (breaksTaken < minLunch) {
              final deduction = minLunch - breaksTaken;
              worked = worked - deduction;
              if (worked.isNegative) worked = Duration.zero;
            }
          }
        }

        if (settings.isWorkingDay(day)) {
          totalExpected += settings.workDurationFor(day);
        }

        if (day.isAfter(today)) continue;
        totalWorked += worked;
        if (worked > Duration.zero) {
          dailyWorked[day] = worked;
        }
      }

      // Only add weeks that have some data (either worked or expected)
      if (totalWorked > Duration.zero || totalExpected > Duration.zero) {
        weeks.add(_WeekStats(
          weekStart: currentWeekStart,
          weekEnd: weekEnd,
          totalWorked: totalWorked,
          totalExpected: totalExpected,
          difference: totalWorked - totalExpected,
          dailyWorked: dailyWorked,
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

      // Calculate expected for the full month (excluding holidays)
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

      // Calculate worked only up to today (excluding holidays)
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
        if (worked > Duration.zero) {
          daysWorked++;
        }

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
              style: TextStyle(
                color: diffColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        children: [
          if (week.dailyWorked.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                children: _buildDailyRows(week),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildDailyRows(_WeekStats week) {
    final rows = <Widget>[];

    for (int i = 0; i < 7; i++) {
      final day = DateTime(
        week.weekStart.year,
        week.weekStart.month,
        week.weekStart.day + i,
      );
      final worked = week.dailyWorked[day];
      if (worked == null) continue;

      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_shortDayNames[day.weekday]} ${_formatDate(day)}',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              Text(
                _formatDuration(worked),
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      );
    }

    return rows;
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
