import 'package:flutter_test/flutter_test.dart';
import 'package:work_hour_calculator/models/work_settings.dart';

void main() {
  final monday = DateTime(2024, 1, 15);    // weekday == 1
  final friday = DateTime(2024, 1, 19);    // weekday == 5
  final saturday = DateTime(2024, 1, 20);  // weekday == 6

  group('WorkSettings.isWorkingDay', () {
    test('lunedì è lavorativo nei default', () {
      expect(const WorkSettings().isWorkingDay(monday), isTrue);
    });

    test('sabato non è lavorativo nei default', () {
      expect(const WorkSettings().isWorkingDay(saturday), isFalse);
    });

    test('rispetta giorni lavorativi personalizzati', () {
      final s = WorkSettings(workingDays: {6, 7});
      expect(s.isWorkingDay(saturday), isTrue);
      expect(s.isWorkingDay(monday), isFalse);
    });
  });

  group('WorkSettings.workMinutesFor', () {
    test('lunedì → 480 minuti nei default', () {
      expect(const WorkSettings().workMinutesFor(monday), 480);
    });

    test('venerdì → 360 minuti nei default', () {
      expect(const WorkSettings().workMinutesFor(friday), 360);
    });

    test('sabato → 0 (non presente nella mappa)', () {
      expect(const WorkSettings().workMinutesFor(saturday), 0);
    });
  });

  group('WorkSettings.lunchBreakDefaultFor', () {
    test('lunedì → true nei default', () {
      expect(const WorkSettings().lunchBreakDefaultFor(monday), isTrue);
    });

    test('sabato → true (fallback)', () {
      expect(const WorkSettings().lunchBreakDefaultFor(saturday), isTrue);
    });

    test('rispetta configurazione personalizzata', () {
      final s = WorkSettings(
        lunchBreakDefaultPerDay: {1: false, 2: true},
      );
      expect(s.lunchBreakDefaultFor(monday), isFalse);
    });
  });

  group('WorkSettings.copyWith', () {
    test('cambia minLunchBreakMinutes, il resto rimane uguale', () {
      const original = WorkSettings();
      final copy = original.copyWith(minLunchBreakMinutes: 45);
      expect(copy.minLunchBreakMinutes, 45);
      expect(copy.workingDays, original.workingDays);
      expect(copy.workMinutesPerDay, original.workMinutesPerDay);
    });

    test('imposta workStartMinutes da null a valore', () {
      const original = WorkSettings();
      final copy = original.copyWith(workStartMinutes: 480);
      expect(copy.workStartMinutes, 480);
    });

    test('azzera workStartMinutes passando null esplicitamente', () {
      final original = WorkSettings(workStartMinutes: 480);
      final copy = original.copyWith(workStartMinutes: null);
      expect(copy.workStartMinutes, isNull);
    });

    test('senza argomenti produce una copia identica', () {
      const original = WorkSettings(workStartMinutes: 540);
      final copy = original.copyWith();
      expect(copy.workStartMinutes, 540);
      expect(copy.minLunchBreakMinutes, original.minLunchBreakMinutes);
      expect(copy.punchReminderEnabled, original.punchReminderEnabled);
    });

    test('disabilita punchReminderEnabled', () {
      final original = WorkSettings(punchReminderEnabled: true);
      final copy = original.copyWith(punchReminderEnabled: false);
      expect(copy.punchReminderEnabled, isFalse);
    });
  });

  group('WorkSettings toJson / fromJson', () {
    test('round-trip con valori default', () {
      const original = WorkSettings();
      final restored = WorkSettings.fromJson(original.toJson());
      expect(restored.workingDays, original.workingDays);
      expect(restored.workMinutesPerDay, original.workMinutesPerDay);
      expect(restored.minLunchBreakMinutes, original.minLunchBreakMinutes);
      expect(restored.workStartMinutes, isNull);
      expect(restored.exitNotificationEnabled, isFalse);
      expect(restored.punchReminderEnabled, isFalse);
      expect(restored.punchReminderDelayMinutes, 30);
    });

    test('round-trip con workStartMinutes impostato', () {
      final original = WorkSettings(workStartMinutes: 510);
      final restored = WorkSettings.fromJson(original.toJson());
      expect(restored.workStartMinutes, 510);
    });

    test('workStartMinutes assente nel JSON → null', () {
      final json = const WorkSettings().toJson()..remove('workStartMinutes');
      final restored = WorkSettings.fromJson(json);
      expect(restored.workStartMinutes, isNull);
    });

    test('campi mancanti nel JSON usano i valori di default', () {
      final restored = WorkSettings.fromJson({});
      expect(restored.workingDays, {1, 2, 3, 4, 5});
      expect(restored.minLunchBreakMinutes, 30);
      expect(restored.exitNotificationEnabled, isFalse);
      expect(restored.punchReminderEnabled, isFalse);
      expect(restored.punchReminderDelayMinutes, 30);
    });

    test('round-trip con notifiche abilitate', () {
      final original = WorkSettings(
        exitNotificationEnabled: true,
        exitNotificationAnticipationMinutes: 15,
        punchReminderEnabled: true,
        punchReminderDelayMinutes: 60,
      );
      final restored = WorkSettings.fromJson(original.toJson());
      expect(restored.exitNotificationEnabled, isTrue);
      expect(restored.exitNotificationAnticipationMinutes, 15);
      expect(restored.punchReminderEnabled, isTrue);
      expect(restored.punchReminderDelayMinutes, 60);
    });
  });
}
