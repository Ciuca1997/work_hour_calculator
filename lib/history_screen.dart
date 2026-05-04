import 'package:flutter/material.dart';
import 'package:work_hour_calculator/punch.dart';
import 'package:work_hour_calculator/punch_storage_service.dart';


class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final PunchStorageService _storageService = PunchStorageService();

  List<Punch> _punches = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPunches();
  }

  Future<void> _loadPunches() async {
    final punches = await _storageService.getPunches();

    punches.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    setState(() {
      _punches = punches;
      _isLoading = false;
    });
  }

  Future<void> _deletePunch(String id) async {
    await _storageService.deletePunch(id);
    await _loadPunches();
  }

  String _formatDate(DateTime dateTime) {
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final year = dateTime.year.toString();

    return '$day/$month/$year';
  }

  String _formatTime(DateTime dateTime) {
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storico timbrature'),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : _punches.isEmpty
              ? const Center(
                  child: Text('Nessuna timbratura registrata'),
                )
              : ListView.separated(
                  itemCount: _punches.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final punch = _punches[index];

                    final isEntry = punch.type == PunchType.entrata;

                    return ListTile(
                      leading: Icon(
                        isEntry ? Icons.login : Icons.logout,
                        color: isEntry ? Colors.green : Colors.red,
                      ),
                      title: Text(
                        isEntry ? 'Entrata' : 'Uscita',
                      ),
                      subtitle: Text(
                        '${_formatDate(punch.timestamp)} alle ${_formatTime(punch.timestamp)}',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _deletePunch(punch.id),
                      ),
                    );
                  },
                ),
    );
  }
}