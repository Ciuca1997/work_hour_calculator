import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/providers.dart';
import 'package:work_hour_calculator/punch.dart';
import 'package:work_hour_calculator/work_calculator.dart';

// ── Data models ───────────────────────────────────────────────────────────────

class _DayStats {
  final DateTime date;
  final Duration worked;
  final Duration expected;
  final bool smartWorking;
  final bool holiday;
  final DateTime? firstEntry;
  final DateTime? lastExit;

  const _DayStats({
    required this.date,
    required this.worked,
    required this.expected,
    required this.smartWorking,
    required this.holiday,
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

  const _WeekStats({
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

  const _MonthStats({
    required this.year,
    required this.month,
    required this.totalWorked,
    required this.totalExpected,
    required this.difference,
    required this.daysWorked,
    required this.daysExpected,
  });
}

// ── Provider for stats computation ────────────────────────────────────────────

final _statsDataProvider =
    FutureProvider<({List<_WeekStats> weeks, List<_MonthStats> months})>(
        (ref) async {
  final punches = await ref.watch(punchesProvider.future);
  final settings = await ref.watch(settingsProvider.future);
  final dayOptionsService = ref.read(dayOptionsStorageProvider);

  if (punches.isEmpty) {
    return (weeks: <_WeekStats>[], months: <_MonthStats>[]);
  }

  final sorted = [...punches]
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

  final today = _dateOnly(DateTime.now());
  final firstDay = _dateOnly(sorted.first.timestamp);

  final Map<DateTime, List<Punch>> byDay = {};
  for (final p in sorted) {
    byDay.putIfAbsent(_dateOnly(p.timestamp), () => []).add(p);
  }

  // ── weeks ──
  final weeks = <_WeekStats>[];
  var weekStart = _weekStart(firstDay);

  while (!weekStart.isAfter(today)) {
    final weekEnd =
        DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
    Duration totalWorked = Duration.zero;
    Duration totalExpected = Duration.zero;
    final days = <_DayStats>[];

    for (int i = 0; i < 7; i++) {
      final day =
          DateTime(weekStart.year, weekStart.month, weekStart.day + i);
      final opts =
          await dayOptionsService.getOptionsForDay(day, settings: settings);

      if (!settings.isWorkingDay(day)) continue;

      // Giorni festivi: li mostriamo nella lista ma non nei totali
      if (opts.holiday) {
        if (!day.isAfter(today)) {
          days.add(_DayStats(
            date: day,
            worked: Duration.zero,
            expected: Duration.zero,
            smartWorking: false,
            holiday: true,
          ));
        }
        continue;
      }

      final expected = settings.workDurationFor(day);
      totalExpected += expected;
      if (day.isAfter(today)) continue;

      final dayPunches = byDay[day] ?? [];
      final Duration worked;
      DateTime? firstEntry;
      DateTime? lastExit;

      if (opts.smartWorking) {
        worked = expected;
      } else {
        final result = WorkCalculator.calculateDay(
          punches: dayPunches,
          date: day,
          options: opts,
          settings: settings,
        );
        worked = result.worked;
        final sortedDay = [...dayPunches]
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        final entries =
            sortedDay.where((p) => p.type == PunchType.entrata).toList();
        final exits =
            sortedDay.where((p) => p.type == PunchType.uscita).toList();
        if (entries.isNotEmpty) firstEntry = entries.first.timestamp;
        if (exits.isNotEmpty) lastExit = exits.last.timestamp;
      }

      totalWorked += worked;
      days.add(_DayStats(
        date: day,
        worked: worked,
        expected: expected,
        smartWorking: opts.smartWorking,
        holiday: false,
        firstEntry: firstEntry,
        lastExit: lastExit,
      ));
    }

    if (totalWorked > Duration.zero || totalExpected > Duration.zero) {
      weeks.add(_WeekStats(
        weekStart: weekStart,
        weekEnd: weekEnd,
        totalWorked: totalWorked,
        totalExpected: totalExpected,
        difference: totalWorked - totalExpected,
        days: days,
      ));
    }

    weekStart = DateTime(
        weekStart.year, weekStart.month, weekStart.day + 7);
  }

  // ── months ──
  final months = <_MonthStats>[];
  var currentMonth = DateTime(firstDay.year, firstDay.month);

  while (!currentMonth.isAfter(today)) {
    final nextMonth =
        DateTime(currentMonth.year, currentMonth.month + 1);
    Duration totalWorked = Duration.zero;
    Duration totalExpected = Duration.zero;
    int daysWorked = 0;
    int daysExpected = 0;

    var d = currentMonth;
    while (d.isBefore(nextMonth)) {
      final opts = await dayOptionsService.getOptionsForDay(d,
          settings: settings);
      if (!opts.holiday && settings.isWorkingDay(d)) {
        totalExpected += settings.workDurationFor(d);
        daysExpected++;
      }
      d = DateTime(d.year, d.month, d.day + 1);
    }

    d = currentMonth;
    while (d.isBefore(nextMonth) && !d.isAfter(today)) {
      final opts = await dayOptionsService.getOptionsForDay(d,
          settings: settings);
      if (!opts.holiday) {
        final result = WorkCalculator.calculateDay(
          punches: byDay[d] ?? [],
          date: d,
          options: opts,
          settings: settings,
        );
        totalWorked += result.worked;
        if (result.worked > Duration.zero) daysWorked++;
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

  return (
    weeks: weeks.reversed.toList(),
    months: months.reversed.toList(),
  );
});

// ── Screen ────────────────────────────────────────────────────────────────────

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(_statsDataProvider);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Format helpers ──────────────────────────────────────────────────────────

  String _formatDuration(Duration d) {
    final negative = d.isNegative;
    final abs = d.abs();
    final h = abs.inHours;
    final m = abs.inMinutes.remainder(60);
    final s = '${h}h ${m.toString().padLeft(2, '0')}m';
    return negative ? '-$s' : s;
  }

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';

  String _formatTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  static const _shortDayNames = {
    1: 'Lun', 2: 'Mar', 3: 'Mer', 4: 'Gio',
    5: 'Ven', 6: 'Sab', 7: 'Dom',
  };

  static const _monthNames = {
    1: 'Gennaio', 2: 'Febbraio', 3: 'Marzo', 4: 'Aprile',
    5: 'Maggio', 6: 'Giugno', 7: 'Luglio', 8: 'Agosto',
    9: 'Settembre', 10: 'Ottobre', 11: 'Novembre', 12: 'Dicembre',
  };

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(_statsDataProvider);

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
      body: statsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Errore: $e')),
        data: (data) => TabBarView(
          controller: _tabController,
          children: [
            _buildWeeklyTab(data.weeks),
            _buildMonthlyTab(data.months),
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyTab(List<_WeekStats> weeks) {
    if (weeks.isEmpty) {
      return const Center(child: Text('Nessun dato disponibile'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: weeks.length,
      itemBuilder: (_, i) => _buildWeekCard(weeks[i]),
    );
  }

  Widget _buildMonthlyTab(List<_MonthStats> months) {
    if (months.isEmpty) {
      return const Center(child: Text('Nessun dato disponibile'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: months.length,
      itemBuilder: (_, i) => _buildMonthCard(months[i]),
    );
  }

  Widget _buildWeekCard(_WeekStats week) {
    final (color, label) = _diffLabel(week.difference,
        overtime: 'Straordinario', missing: 'Mancante');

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
                '${_formatDuration(week.totalWorked)} / ${_formatDuration(week.totalExpected)}'),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w600)),
            Builder(builder: (_) {
              final exceeded = week.days.fold(Duration.zero, (s, d) =>
                  d.difference > Duration.zero ? s + d.difference : s);
              if (exceeded <= Duration.zero) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Eccedenze totali ${_formatDuration(exceeded)}',
                  style: TextStyle(
                      color: Colors.purple.shade400, fontSize: 12),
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
    final (color, label) = day.holiday
        ? (Colors.blue.shade700, 'Ferie')
        : _diffLabel(day.difference);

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
                      _badge('Smart', Colors.blue),
                    ],
                    if (day.holiday) ...[
                      const SizedBox(width: 8),
                      _badge('Ferie', Colors.orange),
                    ],
                  ],
                ),
                Text(label,
                    style: TextStyle(
                        color: color, fontWeight: FontWeight.w600)),
              ],
            ),
            if (!day.holiday ||
                day.firstEntry != null ||
                day.lastExit != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  if (!day.holiday)
                    _infoChip(Icons.timer_outlined,
                        '${_formatDuration(day.worked)} / ${_formatDuration(day.expected)}'),
                  if (day.firstEntry != null) ...[
                    const SizedBox(width: 8),
                    _infoChip(Icons.login, _formatTime(day.firstEntry!),
                        iconColor: Colors.green),
                  ],
                  if (day.lastExit != null) ...[
                    const SizedBox(width: 8),
                    _infoChip(Icons.logout, _formatTime(day.lastExit!),
                        iconColor: Colors.red),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMonthCard(_MonthStats month) {
    final (color, label) = _diffLabel(month.difference,
        overtime: 'Straordinario', missing: 'Mancante');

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
                  fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
                '${_formatDuration(month.totalWorked)} / ${_formatDuration(month.totalExpected)}'),
            const SizedBox(height: 4),
            Text(
              'Giorni lavorati: ${month.daysWorked} / ${month.daysExpected}',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.shade100,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
            fontSize: 11,
            color: color.shade800,
            fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _infoChip(IconData icon, String label, {Color? iconColor}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: iconColor ?? Colors.grey.shade600),
        const SizedBox(width: 3),
        Text(label,
            style:
                TextStyle(fontSize: 13, color: Colors.grey.shade700)),
      ],
    );
  }

  // Returns (color, label) for a duration difference.
  (Color, String) _diffLabel(
    Duration diff, {
    String? overtime,
    String? missing,
  }) {
    if (diff > Duration.zero) {
      final value = _formatDuration(diff);
      return (Colors.purple.shade700,
          overtime != null ? '$overtime $value' : '+$value');
    } else if (diff < Duration.zero) {
      final value = _formatDuration(diff.abs());
      return (Colors.red.shade700,
          missing != null ? '$missing $value' : '-$value');
    } else {
      return (Colors.green, 'In pari ✓');
    }
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

DateTime _weekStart(DateTime date) {
  final d = _dateOnly(date);
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}
