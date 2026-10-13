import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/providers/providers.dart';
import 'package:work_hour_calculator/utils/date_utils.dart';
import 'package:work_hour_calculator/utils/formatters.dart';
import 'package:work_hour_calculator/utils/time_validation.dart';
import 'package:work_hour_calculator/widgets/wheel_time_picker.dart';

class PunchActionButtons extends ConsumerWidget {
  const PunchActionButtons({super.key});

  PunchType _nextPunchType(List<Punch> dayPunches) {
    if (dayPunches.isEmpty) return PunchType.entrata;
    return dayPunches.last.type == PunchType.entrata
        ? PunchType.uscita
        : PunchType.entrata;
  }

  Future<void> _savePunch(
    BuildContext context,
    WidgetRef ref,
    DateTime timestamp,
    List<Punch> dayPunches,
  ) async {
    final type = _nextPunchType(dayPunches);
    final punch = Punch(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      timestamp: timestamp,
    );
    await ref.read(punchesProvider.notifier).add(punch);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(type == PunchType.entrata
          ? 'Timbratura di entrata registrata'
          : 'Timbratura di uscita registrata'),
    ));
  }

  Future<void> _registerPunch(
    BuildContext context,
    WidgetRef ref, {
    required List<Punch> dayPunches,
    required bool isToday,
  }) async {
    final minTime = minimumAllowedTime(dayPunches);
    final maxTime = isToday ? TimeOfDay.now() : null;

    if (!hasAnyValidTime(minTime, maxTime)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(maxTime == null
            ? 'Non ci sono orari validi disponibili'
            : 'Non puoi aggiungere una timbratura: l\'ultima è già alle ${formatTimeOfDay(maxTime)} o dopo.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    final suggested = getSuggestedTime(
        minTime: minTime, maxTime: maxTime, isToday: isToday);
    final day = ref.read(selectedDayProvider);
    final selected = await showWheelTimePicker(
      context: context,
      initialTime: suggested,
      minTime: minTime,
      maxTime: maxTime,
      dateLabel: formatDate(day),
    );
    if (selected == null) return;
    if (!context.mounted) return;

    if (!isTimeValid(selected, minTime, maxTime)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(timeValidationMessage(selected, minTime, maxTime) ??
            'Orario non valido'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    final timestamp = DateTime(
        day.year, day.month, day.day, selected.hour, selected.minute);
    await _savePunch(context, ref, timestamp, dayPunches);
  }

  Future<void> _quickRegisterPunch(
    BuildContext context,
    WidgetRef ref,
    List<Punch> dayPunches,
  ) async {
    await _savePunch(context, ref, DateTime.now(), dayPunches);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final allPunches = ref.watch(punchesProvider).valueOrNull ?? [];
    final dayPunches =
        allPunches.where((p) => isSameDay(p.timestamp, day)).toList();
    final isToday = isSameDay(day, DateTime.now());

    final minTime = minimumAllowedTime(dayPunches);
    final maxTime = isToday ? TimeOfDay.now() : null;
    final hasValidTime = hasAnyValidTime(minTime, maxTime);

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
                      context,
                      ref,
                      dayPunches: dayPunches,
                      isToday: isToday,
                    )
                : null,
            icon: Icon(icon),
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: const TextStyle(fontSize: 18))),
            style: buttonStyle,
          ),
        ),
        if (isToday && hasValidTime) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: () => _quickRegisterPunch(context, ref, dayPunches),
              icon: Icon(icon),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: _LiveTimeLabel(type: type),
              ),
              style: buttonStyle,
            ),
          ),
        ],
        if (!hasValidTime)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Non ci sono orari validi disponibili per aggiungere una nuova timbratura.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.red.shade700, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

/// Label that displays the current time and refreshes once per second.
///
/// Isolated as its own widget so the per-second [setState] only rebuilds the
/// button label, not the entire home screen.
class _LiveTimeLabel extends StatefulWidget {
  final PunchType type;

  const _LiveTimeLabel({required this.type});

  @override
  State<_LiveTimeLabel> createState() => _LiveTimeLabelState();
}

class _LiveTimeLabelState extends State<_LiveTimeLabel> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = TimeOfDay.now();
    final h = now.hour.toString().padLeft(2, '0');
    final m = now.minute.toString().padLeft(2, '0');
    final t = widget.type == PunchType.entrata ? 'Entrata' : 'Uscita';
    return Text('Timbratura rapida ($t - $h:$m)',
        style: const TextStyle(fontSize: 18));
  }
}
