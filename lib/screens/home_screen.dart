import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:work_hour_calculator/models/day_mode.dart';
import 'package:work_hour_calculator/providers/providers.dart';
import 'package:work_hour_calculator/utils/date_utils.dart';
import 'package:work_hour_calculator/widgets/home/day_options_switches.dart';
import 'package:work_hour_calculator/widgets/home/day_selector.dart';
import 'package:work_hour_calculator/widgets/home/home_drawer.dart';
import 'package:work_hour_calculator/widgets/home/punch_action_buttons.dart';
import 'package:work_hour_calculator/widgets/home/punch_list.dart';
import 'package:work_hour_calculator/widgets/home/worked_summary_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _csvChannel =
      MethodChannel('com.ciucaloni.workhourcalculator/csv_import');

  @override
  void initState() {
    super.initState();

    // Avanza il selectedDay al primo giorno lavorativo disponibile (oggi o
    // il più recente passato), poi controlla se l'app è stata aperta tramite
    // un intent CSV.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = await ref.read(settingsProvider.future);
      var day = dateOnly(DateTime.now());
      while (!settings.isWorkingDay(day)) {
        day = dateOnly(day.subtract(const Duration(days: 1)));
      }
      ref.read(selectedDayProvider.notifier).state = day;
      _checkOpenedFile();
    });

    // Mantieni in sync le notifiche al variare di punches/settings/options.
    ref.listenManual(exitNotificationSchedulerProvider, (_, _) {});
    ref.listenManual(punchReminderSchedulerProvider, (_, _) {});
  }

  // ── CSV intent ──────────────────────────────────────────────────────────────

  Future<void> _checkOpenedFile() async {
    try {
      final String? content =
          await _csvChannel.invokeMethod('getOpenedFile');
      if (content == null || !mounted) return;

      final punches = ref.read(punchStorageProvider).parseCsv(content);
      if (punches.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Nessuna timbratura trovata nel file')),
        );
        return;
      }

      if (!mounted) return;
      final action = await _showImportDialog(punches.length);
      if (action == null) return;

      await ref
          .read(punchesProvider.notifier)
          .importPunches(punches, replace: action == 'replace');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(action == 'replace'
            ? '${punches.length} timbrature importate (sostituite)'
            : 'Timbrature unite con successo'),
      ));
    } on PlatformException {
      // Nessun file aperto via intent.
    }
  }

  Future<String?> _showImportDialog(int count) {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Importa timbrature'),
        content: Text('Trovate $count timbrature.\nCosa vuoi fare?'),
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
  }

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(selectedDayProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final punchesAsync = ref.watch(punchesProvider);
    final optionsAsync = ref.watch(dayOptionsProvider(day));

    final isLoading = settingsAsync is AsyncLoading ||
        punchesAsync is AsyncLoading ||
        optionsAsync is AsyncLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Timbrature Badge')),
      drawer: const HomeDrawer(),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : settingsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Errore: $e')),
              data: (settings) => punchesAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Errore: $e')),
                data: (_) => optionsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Errore: $e')),
                  data: (options) {
                    final mode = dayModeFor(options, settings, day);
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const DaySelector(),
                          const SizedBox(height: 12),
                          Expanded(
                            child: ListView(
                              children: [
                                const DayOptionsSwitches(),
                                const SizedBox(height: 12),
                                const WorkedSummaryCard(),
                                if (mode == DayMode.normal) ...[
                                  const PunchActionButtons(),
                                  const SizedBox(height: 20),
                                  const PunchList(),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
    );
  }
}
