import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/models/work_settings.dart';
import 'package:work_hour_calculator/services/day_options_storage_service.dart';
import 'package:work_hour_calculator/services/notification_service.dart';
import 'package:work_hour_calculator/services/punch_storage_service.dart';
import 'package:work_hour_calculator/services/settings_storage_service.dart';
import 'package:work_hour_calculator/logic/work_calculator.dart';

// ── Services ─────────────────────────────────────────────────────────────────

final punchStorageProvider = Provider<PunchStorageService>(
  (_) => PunchStorageService(),
);

final settingsStorageProvider = Provider<SettingsStorageService>(
  (_) => SettingsStorageService(),
);

final dayOptionsStorageProvider = Provider<DayOptionsStorageService>(
  (_) => DayOptionsStorageService(),
);

// ── Settings ──────────────────────────────────────────────────────────────────

class SettingsNotifier extends AsyncNotifier<WorkSettings> {
  @override
  Future<WorkSettings> build() =>
      ref.read(settingsStorageProvider).getSettings();

  Future<void> save(WorkSettings settings) async {
    state = AsyncData(settings);
    await ref.read(settingsStorageProvider).saveSettings(settings);
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, WorkSettings>(SettingsNotifier.new);

// ── Punches ───────────────────────────────────────────────────────────────────

class PunchesNotifier extends AsyncNotifier<List<Punch>> {
  @override
  Future<List<Punch>> build() async {
    final punches = await ref.read(punchStorageProvider).getPunches();
    punches.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return punches;
  }

  Future<void> add(Punch punch) async {
    await ref.read(punchStorageProvider).savePunch(punch);
    ref.invalidateSelf();
  }

  Future<void> delete(String id) async {
    await ref.read(punchStorageProvider).deletePunch(id);
    ref.invalidateSelf();
  }

  Future<void> editPunch(Punch updated) async {
    await ref.read(punchStorageProvider).updatePunch(updated);
    ref.invalidateSelf();
  }

  Future<void> importPunches(List<Punch> punches, {bool replace = false}) async {
    await ref
        .read(punchStorageProvider)
        .importPunches(punches, replace: replace);
    ref.invalidateSelf();
  }

  Future<void> reload() async {
    ref.invalidateSelf();
  }
}

final punchesProvider =
    AsyncNotifierProvider<PunchesNotifier, List<Punch>>(PunchesNotifier.new);

// ── Selected day ──────────────────────────────────────────────────────────────

final selectedDayProvider = StateProvider<DateTime>((ref) {
  return _dateOnly(DateTime.now());
});

// ── Day options ───────────────────────────────────────────────────────────────

class DayOptionsNotifier
    extends FamilyAsyncNotifier<DayOptions, DateTime> {
  @override
  Future<DayOptions> build(DateTime date) async {
    final settings = await ref.watch(settingsProvider.future);
    return ref
        .read(dayOptionsStorageProvider)
        .getOptionsForDay(date, settings: settings);
  }

  Future<void> save(DayOptions options) async {
    final date = arg;
    state = AsyncData(options);
    await ref.read(dayOptionsStorageProvider).saveOptionsForDay(date, options);
  }
}

final dayOptionsProvider = AsyncNotifierProviderFamily<DayOptionsNotifier,
    DayOptions, DateTime>(DayOptionsNotifier.new);

// ── Day result (derived) ──────────────────────────────────────────────────────

final selectedDayResultProvider = Provider<AsyncValue<DayResult>>((ref) {
  final day = ref.watch(selectedDayProvider);
  final punchesAsync = ref.watch(punchesProvider);
  final settingsAsync = ref.watch(settingsProvider);
  final optionsAsync = ref.watch(dayOptionsProvider(day));

  if (punchesAsync is AsyncError<List<Punch>>) {
    return AsyncError(punchesAsync.error, punchesAsync.stackTrace);
  }
  if (settingsAsync is AsyncError<WorkSettings>) {
    return AsyncError(settingsAsync.error, settingsAsync.stackTrace);
  }
  if (optionsAsync is AsyncError<DayOptions>) {
    return AsyncError(optionsAsync.error, optionsAsync.stackTrace);
  }
  if (!punchesAsync.hasValue || !settingsAsync.hasValue || !optionsAsync.hasValue) {
    return const AsyncLoading();
  }

  final punches = punchesAsync.requireValue;
  final settings = settingsAsync.requireValue;
  final options = optionsAsync.requireValue;

  final dayPunches =
      punches.where((p) => _isSameDay(p.timestamp, day)).toList();

  return AsyncData(WorkCalculator.calculateDay(
    punches: dayPunches,
    date: day,
    options: options,
    settings: settings,
  ));
});

// ── Exit notification scheduler ───────────────────────────────────────────────

final exitNotificationSchedulerProvider = Provider<void>((ref) {
  final today = _dateOnly(DateTime.now());
  final settingsAsync = ref.watch(settingsProvider);
  final punchesAsync = ref.watch(punchesProvider);
  final optionsAsync = ref.watch(dayOptionsProvider(today));

  if (!settingsAsync.hasValue || !punchesAsync.hasValue || !optionsAsync.hasValue) {
    return;
  }

  final settings = settingsAsync.requireValue;

  if (!settings.exitNotificationEnabled) {
    NotificationService.cancelExitReminder();
    return;
  }

  final punches = punchesAsync.requireValue;
  final options = optionsAsync.requireValue;
  final todayPunches =
      punches.where((p) => _isSameDay(p.timestamp, today)).toList();

  final result = WorkCalculator.calculateDay(
    punches: todayPunches,
    date: today,
    options: options,
    settings: settings,
  );

  NotificationService.scheduleExitReminder(
    exitTime: result.suggestedExitTime,
    anticipationMinutes: settings.exitNotificationAnticipationMinutes,
  );
});

// ── Punch reminder scheduler ──────────────────────────────────────────────────

final punchReminderSchedulerProvider = Provider<void>((ref) {
  final today = _dateOnly(DateTime.now());
  final settingsAsync = ref.watch(settingsProvider);
  final punchesAsync = ref.watch(punchesProvider);
  final optionsAsync = ref.watch(dayOptionsProvider(today));

  if (!settingsAsync.hasValue || !punchesAsync.hasValue || !optionsAsync.hasValue) return;

  final settings = settingsAsync.requireValue;
  final options = optionsAsync.requireValue;

  if (!settings.punchReminderEnabled || settings.workStartMinutes == null) {
    NotificationService.cancelPunchReminder();
    return;
  }

  final punches = punchesAsync.requireValue;
  final todayPunches =
      punches.where((p) => _isSameDay(p.timestamp, today)).toList();
  final hasEntryToday = todayPunches.any((p) => p.type == PunchType.entrata);

  final baseMinutes = settings.workStartMinutes!;
  final delay = settings.punchReminderDelayMinutes;
  final now = DateTime.now();

  DateTime? notifyAt;

  if (!hasEntryToday &&
      settings.isWorkingDay(today) &&
      !options.holiday &&
      !options.smartWorking) {
    final candidate = today.add(Duration(minutes: baseMinutes + delay));
    if (candidate.isAfter(now)) {
      notifyAt = candidate;
    }
  }

  if (notifyAt == null) {
    for (int i = 1; i <= 7; i++) {
      final nextDay = today.add(Duration(days: i));
      if (settings.isWorkingDay(nextDay)) {
        notifyAt = nextDay.add(Duration(minutes: baseMinutes + delay));
        break;
      }
    }
  }

  NotificationService.schedulePunchReminder(notifyAt: notifyAt);
});

// ── Helpers ───────────────────────────────────────────────────────────────────

DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
