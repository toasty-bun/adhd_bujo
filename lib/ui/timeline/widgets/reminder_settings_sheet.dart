import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../providers/notification_providers.dart';
import '../../../providers/settings_providers.dart';
import '../../../services/entry_reminders.dart';

String _leadLabel(int minutes) {
  if (minutes == 0) return 'At the time';
  if (minutes < 60) return '$minutes min before';
  return '1 hour before';
}

Future<void> showReminderSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _ReminderSettingsSheet(),
  );
}

/// Whether and how early to be reminded about entries that have a time.
class _ReminderSettingsSheet extends ConsumerStatefulWidget {
  const _ReminderSettingsSheet();

  @override
  ConsumerState<_ReminderSettingsSheet> createState() =>
      _ReminderSettingsSheetState();
}

class _ReminderSettingsSheetState
    extends ConsumerState<_ReminderSettingsSheet> {
  var _notificationsBlocked = false;

  Future<void> _setEnabled(bool enabled) async {
    await ref.read(entryReminderSettingsProvider.notifier).setEnabled(enabled);
    if (enabled) {
      // Turning it on is the user asking for reminders, so ask now.
      final granted = await ref
          .read(notificationServiceProvider)
          .requestPermission();
      if (mounted) setState(() => _notificationsBlocked = !granted);
    }
    await ref.read(entryReminderSyncProvider).resync();
  }

  Future<void> _setLead(int minutes) async {
    await ref
        .read(entryReminderSettingsProvider.notifier)
        .setLeadMinutes(minutes);
    await ref.read(entryReminderSyncProvider).resync();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings =
        ref.watch(entryReminderSettingsProvider).value ??
        const EntryReminderSettings();

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reminders', style: theme.textTheme.titleMedium),
          SwitchListTile(
            key: const Key('entryRemindersSwitch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Remind me about timed entries'),
            subtitle: const Text(
              'For open tasks, events and notes that have a time.',
            ),
            value: settings.enabled,
            onChanged: _setEnabled,
          ),
          if (_notificationsBlocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Notifications are turned off for this app. Turn them on in '
                'your system settings to get reminders.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          Text('How early', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final minutes in entryReminderLeadOptions)
                ChoiceChip(
                  key: Key('entryReminderLead_$minutes'),
                  label: Text(_leadLabel(minutes)),
                  selected: settings.leadMinutes == minutes,
                  onSelected: settings.enabled ? (_) => _setLead(minutes) : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
