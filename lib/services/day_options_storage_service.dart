import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:work_hour_calculator/models/day_options.dart';
import 'package:work_hour_calculator/models/work_settings.dart';

class DayOptionsStorageService {
  static const String _storageKey = 'day_options';

  String _dateKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<Map<String, DayOptions>> _loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final rawData = prefs.getString(_storageKey);

    if (rawData == null) return {};

    final decoded = jsonDecode(rawData) as Map<String, dynamic>;
    return decoded.map(
      (key, value) =>
          MapEntry(key, DayOptions.fromJson(value as Map<String, dynamic>)),
    );
  }

  Future<DayOptions> getOptionsForDay(DateTime date, {WorkSettings? settings}) async {
    final all = await _loadAll();
    final saved = all[_dateKey(date)];
    if (saved != null) return saved;

    final lunchDefault = settings?.lunchBreakDefaultFor(date) ?? true;
    return DayOptions(lunchBreakEnabled: lunchDefault);
  }

  Future<void> saveOptionsForDay(DateTime date, DayOptions options) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _loadAll();
    all[_dateKey(date)] = options;

    final encoded = jsonEncode(
      all.map((key, value) => MapEntry(key, value.toJson())),
    );
    await prefs.setString(_storageKey, encoded);
  }
}
