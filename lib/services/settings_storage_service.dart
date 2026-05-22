import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:work_hour_calculator/models/work_settings.dart';

class SettingsStorageService {
  static const String _storageKey = 'work_settings';

  Future<WorkSettings> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final rawData = prefs.getString(_storageKey);

    if (rawData == null) {
      return const WorkSettings();
    }

    final decoded = jsonDecode(rawData) as Map<String, dynamic>;
    return WorkSettings.fromJson(decoded);
  }

  Future<void> saveSettings(WorkSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(settings.toJson());
    await prefs.setString(_storageKey, encoded);
  }
}
