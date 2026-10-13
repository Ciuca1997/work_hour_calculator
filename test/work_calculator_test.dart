import 'package:flutter_test/flutter_test.dart';
import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/logic/work_calculator.dart';
import 'package:work_hour_calculator/models/work_settings.dart';

// Default settings: Mon-Fri 8h, lunch min 30min
const _settings = WorkSettings();

Punch _entry(DateTime dt) =>
    Punch(id: '${dt.millisecondsSinceEpoch}e', type: PunchType.entrata, timestamp: dt);

Punch _exit(DateTime dt) =>
    Punch(id: '${dt.millisecondsSinceEpoch}u', type: PunchType.uscita, timestamp: dt);

DateTime _t(int h, int m) => DateTime(2024, 1, 15, h, m); // Monday

void main() {
  group('WorkCalculator.calculateWorked', () {
    test('nessuna timbratura → Duration.zero', () {
      expect(WorkCalculator.calculateWorked([]), Duration.zero);
    });

    test('entrata senza uscita → Duration.zero', () {
      expect(WorkCalculator.calculateWorked([_entry(_t(9, 0))]), Duration.zero);
    });

    test('una coppia entrata/uscita', () {
      final punches = [_entry(_t(9, 0)), _exit(_t(17, 0))];
      expect(WorkCalculator.calculateWorked(punches),
          const Duration(hours: 8));
    });

    test('due coppie entrata/uscita', () {
      final punches = [
        _entry(_t(9, 0)), _exit(_t(13, 0)),
        _entry(_t(14, 0)), _exit(_t(18, 0)),
      ];
      expect(WorkCalculator.calculateWorked(punches),
          const Duration(hours: 8));
    });

    test('tronca i secondi', () {
      final punches = [
        _entry(DateTime(2024, 1, 15, 9, 0, 0)),
        _exit(DateTime(2024, 1, 15, 17, 0, 45)),
      ];
      expect(WorkCalculator.calculateWorked(punches),
          const Duration(hours: 8));
    });

    test('i secondi sull\'entrata non sottraggono un minuto', () {
      final punches = [
        _entry(DateTime(2024, 1, 15, 9, 0, 45)),
        _exit(DateTime(2024, 1, 15, 17, 0, 10)),
      ];
      expect(WorkCalculator.calculateWorked(punches),
          const Duration(hours: 8));
    });
  });

  group('Punch', () {
    test('il timestamp viene troncato al minuto', () {
      final punch = _entry(DateTime(2024, 1, 15, 9, 30, 45, 123));
      expect(punch.timestamp, DateTime(2024, 1, 15, 9, 30));
    });
  });

  group('WorkCalculator.calculateBreaks', () {
    test('nessuna pausa se una sola coppia', () {
      final punches = [_entry(_t(9, 0)), _exit(_t(17, 0))];
      expect(WorkCalculator.calculateBreaks(punches), Duration.zero);
    });

    test('pausa di 60 minuti tra due coppie', () {
      final punches = [
        _entry(_t(9, 0)), _exit(_t(13, 0)),
        _entry(_t(14, 0)), _exit(_t(18, 0)),
      ];
      expect(WorkCalculator.calculateBreaks(punches),
          const Duration(hours: 1));
    });
  });

  group('WorkCalculator.calculateLunchDeduction', () {
    test('pausa sufficiente → nessuna deduzione', () {
      final deduction = WorkCalculator.calculateLunchDeduction(
        breaksTaken: const Duration(hours: 1),
        options: const DayOptions(lunchBreakEnabled: true),
        settings: _settings,
      );
      expect(deduction, Duration.zero);
    });

    test('pausa insufficiente → deduzione della differenza', () {
      final deduction = WorkCalculator.calculateLunchDeduction(
        breaksTaken: const Duration(minutes: 10),
        options: const DayOptions(lunchBreakEnabled: true),
        settings: _settings,
      );
      expect(deduction, const Duration(minutes: 20)); // 30 min - 10 min
    });

    test('nessuna pausa pranzo abilitata → nessuna deduzione', () {
      final deduction = WorkCalculator.calculateLunchDeduction(
        breaksTaken: Duration.zero,
        options: const DayOptions(lunchBreakEnabled: false),
        settings: _settings,
      );
      expect(deduction, Duration.zero);
    });

    test('smart working → nessuna deduzione', () {
      final deduction = WorkCalculator.calculateLunchDeduction(
        breaksTaken: Duration.zero,
        options: const DayOptions(
            lunchBreakEnabled: true, smartWorking: true),
        settings: _settings,
      );
      expect(deduction, Duration.zero);
    });
  });

  group('WorkCalculator.calculateDay', () {
    final monday = DateTime(2024, 1, 15); // lunedì

    test('giorno festivo → tutto zero', () {
      final result = WorkCalculator.calculateDay(
        punches: [_entry(_t(9, 0)), _exit(_t(17, 0))],
        date: monday,
        options: const DayOptions(holiday: true),
        settings: _settings,
      );
      expect(result.worked, Duration.zero);
      expect(result.expected, Duration.zero);
    });

    test('smart working → worked == expected', () {
      final result = WorkCalculator.calculateDay(
        punches: [],
        date: monday,
        options: const DayOptions(smartWorking: true),
        settings: _settings,
      );
      expect(result.worked, result.expected);
      expect(result.worked, const Duration(hours: 8));
    });

    test('giornata normale con pausa sufficiente', () {
      final punches = [
        _entry(_t(9, 0)), _exit(_t(13, 0)),
        _entry(_t(14, 0)), _exit(_t(18, 0)),
      ];
      final result = WorkCalculator.calculateDay(
        punches: punches,
        date: monday,
        options: const DayOptions(lunchBreakEnabled: true),
        settings: _settings,
      );
      expect(result.worked, const Duration(hours: 8));
      expect(result.lunchDeduction, Duration.zero);
      expect(result.remaining, Duration.zero);
      expect(result.excess, Duration.zero);
    });

    test('giornata normale con pausa insufficiente → deduzione', () {
      // 9:00-17:30 = 8.5h lavorato, ma pausa solo 0 min → deduzione 30min
      final punches = [_entry(_t(9, 0)), _exit(_t(17, 30))];
      final result = WorkCalculator.calculateDay(
        punches: punches,
        date: monday,
        options: const DayOptions(lunchBreakEnabled: true),
        settings: _settings,
      );
      // worked netto = 8h30m - 30m = 8h
      expect(result.worked, const Duration(hours: 8));
      expect(result.lunchDeduction, const Duration(minutes: 30));
    });

    test('rimanente calcolato correttamente', () {
      final punches = [_entry(_t(9, 0)), _exit(_t(13, 0))];
      final result = WorkCalculator.calculateDay(
        punches: punches,
        date: monday,
        options: const DayOptions(lunchBreakEnabled: false),
        settings: _settings,
      );
      expect(result.worked, const Duration(hours: 4));
      expect(result.remaining, const Duration(hours: 4));
      expect(result.excess, Duration.zero);
    });

    test('straordinario calcolato correttamente', () {
      final punches = [_entry(_t(9, 0)), _exit(_t(18, 0))];
      final result = WorkCalculator.calculateDay(
        punches: punches,
        date: monday,
        options: const DayOptions(lunchBreakEnabled: false),
        settings: _settings,
      );
      expect(result.worked, const Duration(hours: 9));
      expect(result.excess, const Duration(hours: 1));
      expect(result.remaining, Duration.zero);
    });

    test('uscita suggerita con pausa ancora da fare', () {
      // 4h lavorate, 4h mancanti, 30min pausa ancora da fare
      final punches = [
        _entry(_t(9, 0)), _exit(_t(13, 0)),
        _entry(_t(13, 0)), // aperta
      ];
      final result = WorkCalculator.calculateDay(
        punches: punches,
        date: monday,
        options: const DayOptions(lunchBreakEnabled: true),
        settings: _settings,
      );
      // L'uscita suggerita dovrebbe essere: 13:00 + 4h + 30min = 17:30
      expect(result.suggestedExitTime, isNotNull);
      expect(result.suggestedExitTime!.hour, 17);
      expect(result.suggestedExitTime!.minute, 30);
    });

    test('nessuna uscita suggerita se ultimo punch è uscita', () {
      final punches = [_entry(_t(9, 0)), _exit(_t(17, 0))];
      final result = WorkCalculator.calculateDay(
        punches: punches,
        date: monday,
        options: const DayOptions(lunchBreakEnabled: true),
        settings: _settings,
      );
      expect(result.suggestedExitTime, isNull);
    });
  });
}
