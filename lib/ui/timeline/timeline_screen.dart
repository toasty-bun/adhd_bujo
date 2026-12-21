import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/selected_day_provider.dart';
import '../../providers/settings_providers.dart';
import '../../util/date_format.dart';
import 'widgets/reminder_settings_sheet.dart';
import 'widgets/timeline_grid.dart';
import 'widgets/unscheduled_panel.dart';

class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({super.key});

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  DateTime get _today => dateOnly(DateTime.now());

  /// The day being viewed, shared with Today and Week.
  DateTime get _day => effectiveDay(ref.read(selectedDayProvider));

  void _select(DateTime day) =>
      ref.read(selectedDayProvider.notifier).select(day);

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(_today.year + 5),
    );
    if (picked != null) _select(picked);
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedDayProvider);
    final day = effectiveDay(selected);
    final remindersOn =
        ref.watch(entryReminderSettingsProvider).value?.enabled ?? true;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Previous day',
          onPressed: () => _select(day.subtract(const Duration(days: 1))),
        ),
        title: TextButton(
          onPressed: _pickDay,
          child: Text(
            formatHeaderDate(day),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        centerTitle: true,
        actions: [
          if (selected != null)
            IconButton(
              icon: const Icon(Icons.today),
              tooltip: 'Jump to today',
              onPressed: () => ref.read(selectedDayProvider.notifier).jumpToToday(),
            ),
          IconButton(
            icon: Icon(
              remindersOn
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
            ),
            tooltip: 'Reminders',
            onPressed: () => showReminderSettingsSheet(context),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next day',
            onPressed: () => _select(day.add(const Duration(days: 1))),
          ),
        ],
      ),
      body: Column(
        children: [
          // Past days are a record; only today and later take new times.
          if (!day.isBefore(_today)) UnscheduledPanel(day: day),
          Expanded(
            // Keyed by day so each day starts at its own scroll position.
            child: TimelineGrid(key: ValueKey(day), day: day),
          ),
        ],
      ),
    );
  }
}
