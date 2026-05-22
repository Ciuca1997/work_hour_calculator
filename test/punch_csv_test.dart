import 'package:flutter_test/flutter_test.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/services/punch_storage_service.dart';

void main() {
  final service = PunchStorageService();

  Punch entry(String id, DateTime ts) =>
      Punch(id: id, type: PunchType.entrata, timestamp: ts);

  Punch exit_(String id, DateTime ts) =>
      Punch(id: id, type: PunchType.uscita, timestamp: ts);

  group('exportToCsv', () {
    test('intestazione corretta', () {
      final csv = service.exportToCsv([]);
      // Strip BOM e \r prima del confronto
      final firstLine = csv
          .replaceAll('\r', '')
          .split('\n')
          .first
          .replaceAll('﻿', '');
      expect(firstLine, 'ID;Tipo;Data;Ora;Note');
    });

    test('lista vuota produce solo BOM + header', () {
      final csv = service.exportToCsv([]);
      final lines = csv
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList();
      expect(lines.length, 1);
    });

    test('una timbratura produce una riga dati', () {
      final ts = DateTime(2024, 3, 5, 9, 30);
      final csv = service.exportToCsv([entry('id1', ts)]);
      expect(csv, contains('id1;Entrata;05/03/2024;09:30;'));
    });

    test('uscita ha tipo "Uscita"', () {
      final ts = DateTime(2024, 3, 5, 17, 0);
      final csv = service.exportToCsv([exit_('id2', ts)]);
      expect(csv, contains('id2;Uscita;05/03/2024;17:00;'));
    });

    test('nota con punto e virgola viene quotata', () {
      final ts = DateTime(2024, 3, 5, 9, 0);
      final p = Punch(
          id: 'id3',
          type: PunchType.entrata,
          timestamp: ts,
          note: 'nota;con;punti');
      final csv = service.exportToCsv([p]);
      expect(csv, contains('"nota;con;punti"'));
    });

    test('nota con virgolette viene escaped', () {
      final ts = DateTime(2024, 3, 5, 9, 0);
      final p = Punch(
          id: 'id4',
          type: PunchType.entrata,
          timestamp: ts,
          note: 'nota "tra" virgolette');
      final csv = service.exportToCsv([p]);
      expect(csv, contains('"nota ""tra"" virgolette"'));
    });

    test('contiene BOM UTF-8', () {
      final csv = service.exportToCsv([]);
      expect(csv.codeUnitAt(0), 0xFEFF);
    });
  });

  group('parseCsv — nuovo formato (;)', () {
    test('lista vuota → nessun risultato', () {
      expect(service.parseCsv(''), isEmpty);
    });

    test('solo header → nessun risultato', () {
      expect(service.parseCsv('ID;Tipo;Data;Ora;Note'), isEmpty);
    });

    test('parse round-trip di una timbratura', () {
      final ts = DateTime(2024, 3, 5, 9, 30);
      final original = [entry('id1', ts)];
      final csv = service.exportToCsv(original);
      final parsed = service.parseCsv(csv);
      expect(parsed.length, 1);
      expect(parsed[0].id, 'id1');
      expect(parsed[0].type, PunchType.entrata);
      expect(parsed[0].timestamp, ts);
      expect(parsed[0].note, isNull);
    });

    test('parse round-trip con nota', () {
      final ts = DateTime(2024, 3, 5, 17, 0);
      final p = Punch(
          id: 'id2', type: PunchType.uscita, timestamp: ts, note: 'test');
      final parsed = service.parseCsv(service.exportToCsv([p]));
      expect(parsed[0].note, 'test');
    });

    test('parse round-trip con nota con punto e virgola', () {
      final ts = DateTime(2024, 3, 5, 9, 0);
      final p = Punch(
          id: 'id3',
          type: PunchType.entrata,
          timestamp: ts,
          note: 'a;b;c');
      final parsed = service.parseCsv(service.exportToCsv([p]));
      expect(parsed[0].note, 'a;b;c');
    });

    test('righe malformate vengono saltate', () {
      const csv = 'ID;Tipo;Data;Ora;Note\nriga_invalida\n';
      expect(service.parseCsv(csv), isEmpty);
    });
  });

  group('parseCsv — formato legacy (,)', () {
    test('parse formato vecchio con virgola e ISO timestamp', () {
      const csv = 'id,type,timestamp,note\n'
          'abc,entrata,2024-03-05T09:30:00.000,\n';
      final parsed = service.parseCsv(csv);
      expect(parsed.length, 1);
      expect(parsed[0].id, 'abc');
      expect(parsed[0].type, PunchType.entrata);
      expect(parsed[0].timestamp, DateTime(2024, 3, 5, 9, 30));
    });

    test('tipo sconosciuto nel legacy → fallback entrata', () {
      const csv = 'id,type,timestamp,note\n'
          'xyz,unknown,2024-03-05T09:30:00.000,\n';
      final parsed = service.parseCsv(csv);
      expect(parsed[0].type, PunchType.entrata);
    });
  });
}
