import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/punch.dart';
import 'package:work_hour_calculator/providers/providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  String _formatTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final punchesAsync = ref.watch(punchesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Storico timbrature')),
      body: punchesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Errore: $e')),
        data: (punches) {
          final sorted = [...punches]
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

          if (sorted.isEmpty) {
            return const Center(child: Text('Nessuna timbratura registrata'));
          }

          return ListView.separated(
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final punch = sorted[index];
              final isEntry = punch.type == PunchType.entrata;
              return ListTile(
                leading: Icon(
                  isEntry ? Icons.login : Icons.logout,
                  color: isEntry ? Colors.green : Colors.red,
                ),
                title: Text(isEntry ? 'Entrata' : 'Uscita'),
                subtitle: Text(
                  '${_formatDate(punch.timestamp)} alle ${_formatTime(punch.timestamp)}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () =>
                      ref.read(punchesProvider.notifier).delete(punch.id),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
