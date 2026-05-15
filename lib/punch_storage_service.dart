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

  String exportToCsv(List<Punch> punches) {
    final buffer = StringBuffer();
    buffer.writeln('id,type,timestamp,note');
    for (final punch in punches) {
      final note = punch.note?.replaceAll('"', '""') ?? '';
      buffer.writeln(
        '${punch.id},${punch.type.name},${punch.timestamp.toIso8601String()},"$note"',
      );
    }
    return buffer.toString();
  }

  List<Punch> parseCsv(String csvContent) {
    final lines = const LineSplitter().convert(csvContent);
    if (lines.isEmpty) return [];

    // Skip header row
    final dataLines = lines.skip(1).where((line) => line.trim().isNotEmpty);

    final punches = <Punch>[];
    for (final line in dataLines) {
      final fields = _parseCsvLine(line);
      if (fields.length < 3) continue;

      punches.add(Punch(
        id: fields[0],
        type: PunchType.values.firstWhere(
          (e) => e.name == fields[1],
          orElse: () => PunchType.entrata,
        ),
        timestamp: DateTime.parse(fields[2]),
        note: fields.length > 3 && fields[3].isNotEmpty ? fields[3] : null,
      ));
    }
    return punches;
  }

  List<String> _parseCsvLine(String line) {
    final fields = <String>[];
    var current = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (inQuotes) {
        if (char == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            current.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          current.write(char);
        }
      } else {
        if (char == '"') {
          inQuotes = true;
        } else if (char == ',') {
          fields.add(current.toString());
          current = StringBuffer();
        } else {
          current.write(char);
        }
      }
    }
    fields.add(current.toString());
    return fields;
  }

  Future<void> importPunches(List<Punch> newPunches, {bool replace = false}) async {
    final prefs = await SharedPreferences.getInstance();

    List<Punch> punches;
    if (replace) {
      punches = newPunches;
    } else {
      punches = await getPunches();
      final existingIds = punches.map((p) => p.id).toSet();
      for (final punch in newPunches) {
        if (!existingIds.contains(punch.id)) {
          punches.add(punch);
        }
      }
    }

    final encoded = jsonEncode(
      punches.map((punch) => punch.toJson()).toList(),
    );

    await prefs.setString(_storageKey, encoded);
  }
}
