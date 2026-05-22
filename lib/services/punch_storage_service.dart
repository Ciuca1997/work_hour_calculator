import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:work_hour_calculator/models/punch.dart';

class PunchStorageService {
  static const String _storageKey = 'punches';

  Future<List<Punch>> getPunches() async {
    final prefs = await SharedPreferences.getInstance();
    return _loadFrom(prefs);
  }

  Future<List<Punch>> _loadFrom(SharedPreferences prefs) async {
    final rawData = prefs.getString(_storageKey);
    if (rawData == null) return [];
    final List<dynamic> decoded = jsonDecode(rawData);
    return decoded
        .map((item) => Punch.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> _saveTo(SharedPreferences prefs, List<Punch> punches) async {
    await prefs.setString(
      _storageKey,
      jsonEncode(punches.map((p) => p.toJson()).toList()),
    );
  }

  Future<void> savePunch(Punch punch) async {
    final prefs = await SharedPreferences.getInstance();
    final punches = await _loadFrom(prefs);
    punches.add(punch);
    await _saveTo(prefs, punches);
  }

  Future<void> deletePunch(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final punches = await _loadFrom(prefs);
    punches.removeWhere((p) => p.id == id);
    await _saveTo(prefs, punches);
  }

  Future<void> updatePunch(Punch updated) async {
    final prefs = await SharedPreferences.getInstance();
    final punches = await _loadFrom(prefs);
    final index = punches.indexWhere((p) => p.id == updated.id);
    if (index == -1) return;
    punches[index] = updated;
    await _saveTo(prefs, punches);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  String exportToCsv(List<Punch> punches) {
    final buffer = StringBuffer();
    // UTF-8 BOM so Excel opens it correctly without garbled characters.
    buffer.write('﻿');
    buffer.writeln('ID;Tipo;Data;Ora;Note');
    for (final punch in punches) {
      final ts = punch.timestamp;
      final date =
          '${ts.day.toString().padLeft(2, '0')}/${ts.month.toString().padLeft(2, '0')}/${ts.year}';
      final time =
          '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}';
      final tipo = punch.type == PunchType.entrata ? 'Entrata' : 'Uscita';
      final note = _escapeCsvField(punch.note ?? '');
      buffer.writeln('${punch.id};$tipo;$date;$time;$note');
    }
    return buffer.toString();
  }

  static String _escapeCsvField(String value) {
    if (value.contains(';') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  List<Punch> parseCsv(String csvContent) {
    // Strip UTF-8 BOM if present.
    final content = csvContent.startsWith('﻿')
        ? csvContent.substring(1)
        : csvContent;

    final lines = const LineSplitter().convert(content);
    if (lines.isEmpty) return [];

    final header = lines.first;
    // Detect separator: new format uses ';', legacy used ','.
    final separator = header.contains(';') ? ';' : ',';
    final isNewFormat = separator == ';';

    final dataLines = lines.skip(1).where((line) => line.trim().isNotEmpty);

    final punches = <Punch>[];
    for (final line in dataLines) {
      final fields = _parseCsvLine(line, separator: separator);
      if (fields.length < 3) continue;

      try {
        final DateTime timestamp;
        PunchType type;

        if (isNewFormat) {
          // New format: ID;Tipo;Data(dd/MM/yyyy);Ora(HH:mm);Note
          if (fields.length < 4) continue;
          final parts = fields[2].split('/');
          final timeParts = fields[3].split(':');
          timestamp = DateTime(
            int.parse(parts[2]),
            int.parse(parts[1]),
            int.parse(parts[0]),
            int.parse(timeParts[0]),
            int.parse(timeParts[1]),
          );
          type = fields[1].toLowerCase() == 'entrata'
              ? PunchType.entrata
              : PunchType.uscita;
        } else {
          // Legacy format: id,type(name),timestamp(ISO),note
          timestamp = DateTime.parse(fields[2]);
          type = PunchType.values.firstWhere(
            (e) => e.name == fields[1],
            orElse: () => PunchType.entrata,
          );
        }

        punches.add(Punch(
          id: fields[0],
          type: type,
          timestamp: timestamp,
          note: fields.length > (isNewFormat ? 4 : 3) &&
                  fields[isNewFormat ? 4 : 3].isNotEmpty
              ? fields[isNewFormat ? 4 : 3]
              : null,
        ));
      } catch (_) {
        continue;
      }
    }
    return punches;
  }

  List<String> _parseCsvLine(String line, {String separator = ','}) {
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
        } else if (line.startsWith(separator, i)) {
          fields.add(current.toString());
          current = StringBuffer();
          i += separator.length - 1;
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
      punches = await _loadFrom(prefs);
      final existingIds = punches.map((p) => p.id).toSet();
      for (final punch in newPunches) {
        if (!existingIds.contains(punch.id)) {
          punches.add(punch);
        }
      }
    }
    await _saveTo(prefs, punches);
  }
}
