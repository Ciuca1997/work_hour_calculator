import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:work_hour_calculator/utils/time_validation.dart';

/// Shows a Cupertino wheel time picker as a modal bottom sheet.
///
/// Returns the selected [TimeOfDay], or `null` if the user dismissed the sheet.
/// The Confirm button is disabled while the selected time is outside
/// `[minTime, maxTime]`.
Future<TimeOfDay?> showWheelTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  required TimeOfDay? minTime,
  required TimeOfDay? maxTime,
  required String dateLabel,
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    isScrollControlled: true,
    builder: (_) => WheelTimePicker(
      initialTime: initialTime,
      minTime: minTime,
      maxTime: maxTime,
      dateLabel: dateLabel,
    ),
  );
}

class WheelTimePicker extends StatefulWidget {
  final TimeOfDay initialTime;
  final TimeOfDay? minTime;
  final TimeOfDay? maxTime;
  final String dateLabel;

  const WheelTimePicker({
    super.key,
    required this.initialTime,
    required this.minTime,
    required this.maxTime,
    required this.dateLabel,
  });

  @override
  State<WheelTimePicker> createState() => _WheelTimePickerState();
}

class _WheelTimePickerState extends State<WheelTimePicker> {
  late int _selectedHour = widget.initialTime.hour;
  late int _selectedMinute = widget.initialTime.minute;

  TimeOfDay get _selectedTime =>
      TimeOfDay(hour: _selectedHour, minute: _selectedMinute);

  bool get _isValid =>
      isTimeValid(_selectedTime, widget.minTime, widget.maxTime);

  String? get _validationMessage =>
      timeValidationMessage(_selectedTime, widget.minTime, widget.maxTime);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 20),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Seleziona orario',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: 6),
            Text(widget.dateLabel,
                style: TextStyle(color: Colors.grey.shade600)),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: Row(
                children: [
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: FixedExtentScrollController(
                          initialItem: _selectedHour),
                      itemExtent: 44,
                      onSelectedItemChanged: (v) =>
                          setState(() => _selectedHour = v),
                      children: List.generate(
                        24,
                        (i) => Center(
                            child: Text(i.toString().padLeft(2, '0'),
                                style: const TextStyle(fontSize: 24))),
                      ),
                    ),
                  ),
                  const Text(':',
                      style:
                          TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: FixedExtentScrollController(
                          initialItem: _selectedMinute),
                      itemExtent: 44,
                      onSelectedItemChanged: (v) =>
                          setState(() => _selectedMinute = v),
                      children: List.generate(
                        60,
                        (i) => Center(
                            child: Text(i.toString().padLeft(2, '0'),
                                style: const TextStyle(fontSize: 24))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_validationMessage != null)
              Text(
                _validationMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _isValid ? Colors.grey.shade600 : Colors.red,
                  fontWeight:
                      _isValid ? FontWeight.normal : FontWeight.w600,
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annulla'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isValid
                        ? () => Navigator.of(context).pop(_selectedTime)
                        : null,
                    child: const Text('Conferma'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
