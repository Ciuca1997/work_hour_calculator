import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:work_hour_calculator/punch.dart';

class PunchStorageService {
  static const String _storageKey = 'punches';

    Future<List<Punch>> getPunches() async {
    final prefs = await SharedPreferences.getInstance();
    final rawData = prefs.getString(_storageKey);

    if (rawData == null) {
      return [];
    }

    final List<dynamic> decoded = jsonDecode(rawData);

    return decoded
        .map((item) => Punch.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> savePunch(Punch punch) async {
    final prefs = await SharedPreferences.getInstance();

    final punches = await getPunches();
    punches.add(punch);

    final encoded = jsonEncode(
      punches.map((punch) => punch.toJson()).toList(),
    );

    await prefs.setString(_storageKey, encoded);
  }

  Future<void> deletePunch(String id) async {
    final prefs = await SharedPreferences.getInstance();

    final punches = await getPunches();
    punches.removeWhere((punch) => punch.id == id);

    final encoded = jsonEncode(
      punches.map((punch) => punch.toJson()).toList(),
    );

    await prefs.setString(_storageKey, encoded);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }
}
