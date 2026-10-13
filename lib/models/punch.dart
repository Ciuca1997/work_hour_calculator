import 'package:work_hour_calculator/utils/date_utils.dart';

enum PunchType {
  entrata,
  uscita,
}

class Punch {
  final String id;
  final PunchType type;
  final DateTime timestamp;
  final String? note;

  // Il timestamp è troncato al minuto: i secondi del badge non sono
  // significativi e sommando le differenze falsavano il totale di ±1 minuto.
  Punch({
    required this.id,
    required this.type,
    required DateTime timestamp,
    this.note,
  }) : timestamp = minutePrecision(timestamp);

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'timestamp': timestamp.toIso8601String(),
      'note': note,
    };
  }

  factory Punch.fromJson(Map<String, dynamic> json) {
    return Punch(
      id: json['id'],
      type: PunchType.values.firstWhere(
        (e) => e.name == json['type'],
      ),
      timestamp: DateTime.parse(json['timestamp']),
      note: json['note'],
    );
  }
}