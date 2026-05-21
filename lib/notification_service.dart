import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static const _exitNotificationId = 1;
  static const _punchReminderNotificationId = 2;
  static const _channelId = 'exit_reminder';
  static const _channelName = 'Promemoria uscita';
  static const _punchChannelId = 'punch_reminder';
  static const _punchChannelName = 'Promemoria timbratura';

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    final tzName = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(tzName));

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    _initialized = true;
  }

  /// Returns true if the app already has notification permission.
  static Future<bool> areNotificationsEnabled() async {
    final impl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await impl?.areNotificationsEnabled() ?? false;
  }

  /// Requests notification permission. Returns true if granted.
  static Future<bool> requestPermission() async {
    final impl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await impl?.requestNotificationsPermission() ?? false;
  }


  /// Schedules (or reschedules) the exit reminder for today.
  /// [exitTime] is the suggested exit time; [anticipationMinutes] is how many
  /// minutes before [exitTime] the notification should fire (0 = at exact time).
  /// Cancels any existing reminder if [exitTime] is null or already passed.
  static Future<void> scheduleExitReminder({
    required DateTime? exitTime,
    required int anticipationMinutes,
  }) async {
    await cancelExitReminder();
    if (exitTime == null) return;

    final notifyAt = exitTime.subtract(Duration(minutes: anticipationMinutes));
    if (notifyAt.isBefore(DateTime.now())) return;

    final h = exitTime.hour.toString().padLeft(2, '0');
    final m = exitTime.minute.toString().padLeft(2, '0');
    final body = anticipationMinutes > 0
        ? 'Uscita prevista alle $h:$m (tra $anticipationMinutes min)'
        : 'Puoi timbrare l\'uscita adesso ($h:$m)';

    await _plugin.zonedSchedule(
      _exitNotificationId,
      'Promemoria uscita',
      body,
      tz.TZDateTime.from(notifyAt, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> cancelExitReminder() async {
    await _plugin.cancel(_exitNotificationId);
  }

  /// Schedules a punch reminder for [notifyAt].
  /// Fires if the user hasn't clocked in by that time.
  /// Cancels any existing reminder if [notifyAt] is null or already passed.
  static Future<void> schedulePunchReminder({
    required DateTime? notifyAt,
  }) async {
    await cancelPunchReminder();
    if (notifyAt == null) return;
    if (notifyAt.isBefore(DateTime.now())) return;

    await _plugin.zonedSchedule(
      _punchReminderNotificationId,
      'Promemoria timbratura',
      'Non hai ancora timbrato l\'entrata',
      tz.TZDateTime.from(notifyAt, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _punchChannelId,
          _punchChannelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> cancelPunchReminder() async {
    await _plugin.cancel(_punchReminderNotificationId);
  }
}
