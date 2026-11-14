import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database.dart';
import '../../../providers/collection_providers.dart';
import '../../../util/date_format.dart';

class HabitReminderRow extends ConsumerWidget {
  const HabitReminderRow({super.key, required this.collection});

  final Collection collection;

  Future<void> _pickAndSetReminder(BuildContext context, WidgetRef ref) async {
    final minutes = collection.reminderMinutesSinceMidnight;
    final initial = minutes != null
        ? TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60)
        : TimeOfDay.now();

    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !context.mounted) return;

    final success = await ref
        .read(collectionRepositoryProvider)
        .setReminder(collection.id, hour: picked.hour, minute: picked.minute);

    if (!success && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enable notifications in system settings to use reminders.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final minutes = collection.reminderMinutesSinceMidnight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: minutes == null
          ? OutlinedButton.icon(
              onPressed: () => _pickAndSetReminder(context, ref),
              icon: const Icon(Icons.notifications_outlined),
              label: const Text('Set reminder'),
            )
          : Row(
              children: [
                const Icon(Icons.notifications_active_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Reminder at ${formatTime(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60))}',
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit),
                  tooltip: 'Change reminder time',
                  onPressed: () => _pickAndSetReminder(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.notifications_off_outlined),
                  tooltip: 'Remove reminder',
                  onPressed: () => ref
                      .read(collectionRepositoryProvider)
                      .clearReminder(collection.id),
                ),
              ],
            ),
    );
  }
}
