import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:work_hour_calculator/providers/providers.dart';

class DataScreen extends ConsumerWidget {
  const DataScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dati')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Esportazione',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Esporta tutte le timbrature in formato CSV per backup o condivisione.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _exportPunches(context, ref),
              icon: const Icon(Icons.upload_file),
              label: const Text('Esporta CSV'),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'Importazione',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Importa timbrature da un file CSV. Puoi scegliere se unire o sostituire i dati esistenti.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _importPunches(context, ref),
              icon: const Icon(Icons.download),
              label: const Text('Importa CSV'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportPunches(BuildContext context, WidgetRef ref) async {
    final punches = ref.read(punchesProvider).valueOrNull ?? [];
    if (punches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nessuna timbratura da esportare')),
      );
      return;
    }
    final csv = ref.read(punchStorageProvider).exportToCsv(punches);
    final now = DateTime.now();
    final ts =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
        '_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File('${Directory.systemTemp.path}/timbrature_$ts.csv');
    await file.writeAsString(csv);
    await Share.shareXFiles([XFile(file.path)]);
  }

  Future<void> _importPunches(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
    if (result == null || result.files.isEmpty) return;

    final content = await File(result.files.single.path!).readAsString();
    final punches = ref.read(punchStorageProvider).parseCsv(content);

    if (punches.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nessuna timbratura trovata nel file')),
      );
      return;
    }

    if (!context.mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Importa timbrature'),
        content: Text('Trovate ${punches.length} timbrature.\nCosa vuoi fare?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'merge'),
              child: const Text('Unisci')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'replace'),
              child: const Text('Sostituisci')),
        ],
      ),
    );
    if (action == null) return;

    await ref
        .read(punchesProvider.notifier)
        .importPunches(punches, replace: action == 'replace');

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(action == 'replace'
          ? '${punches.length} timbrature importate (sostituite)'
          : 'Timbrature unite con successo'),
    ));
  }
}
