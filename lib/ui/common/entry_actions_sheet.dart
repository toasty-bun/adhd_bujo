import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import 'entry_actions.dart';

/// Shows the quick-action sheet for [entry] and returns the action the user
/// picked, or null if they dismissed it without choosing one. Applying the
/// action is left to the caller (via [applyEntryAction]) so callers can react
/// to what happened, e.g. popping a detail screen after a delete.
Future<EntryAction?> showEntryActionsSheet(BuildContext context, Entry entry) {
  return showModalBottomSheet<EntryAction>(
    context: context,
    builder: (context) {
      return SafeArea(
        child: Wrap(
          children: [
            ListTile(
              title: Text(
                entry.status == EntryStatus.done ? 'Mark open' : 'Mark done',
              ),
              onTap: () => Navigator.pop(context, EntryAction.toggleStatus),
            ),
            if (canMigrateToToday(entry))
              ListTile(
                title: const Text('Move to today'),
                onTap: () => Navigator.pop(context, EntryAction.migrate),
              ),
            if (canMoveToDay(entry))
              ListTile(
                title: const Text('Move to another day…'),
                onTap: () => Navigator.pop(context, EntryAction.moveToDay),
              ),
            ListTile(
              title: const Text('Drop'),
              onTap: () => Navigator.pop(context, EntryAction.drop),
            ),
            ListTile(
              title: const Text('Delete'),
              onTap: () => Navigator.pop(context, EntryAction.delete),
            ),
          ],
        ),
      );
    },
  );
}
