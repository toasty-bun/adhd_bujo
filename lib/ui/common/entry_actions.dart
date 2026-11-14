import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/repositories/entry_repository.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';

enum EntryAction { toggleStatus, migrate, moveToDay, drop, delete }

/// Whether [entry] can be moved to another day: only entries still open, since
/// done, migrated and dropped ones are a record of what happened.
bool canMoveToDay(Entry entry) => entry.status == EntryStatus.open;

Future<void> applyEntryAction(
  BuildContext context,
  WidgetRef ref,
  Entry entry,
  EntryAction action,
) async {
  final repo = ref.read(entryRepositoryProvider);
  switch (action) {
    case EntryAction.toggleStatus:
      await repo.updateStatus(
        entry.id,
        entry.status == EntryStatus.done
            ? EntryStatus.open
            : EntryStatus.done,
      );
    case EntryAction.migrate:
      await repo.migrateEntry(entry.id);
    case EntryAction.moveToDay:
      await _moveToDay(context, repo, entry);
    case EntryAction.drop:
      await repo.updateStatus(entry.id, EntryStatus.dropped);
    case EntryAction.delete:
      await repo.deleteEntry(entry.id);
  }
}

Future<void> _moveToDay(
  BuildContext context,
  EntryRepository repo,
  Entry entry,
) async {
  // The entry's tile may leave the screen once it moves, so don't rely on
  // this context after the awaits below.
  final messenger = ScaffoldMessenger.maybeOf(context);
  final today = dateOnly(DateTime.now());

  final picked = await showDatePicker(
    context: context,
    helpText: 'Move to',
    initialDate: today.add(const Duration(days: 1)),
    firstDate: today,
    lastDate: DateTime(today.year + 5),
  );
  if (picked == null) return;

  await repo.moveToDay(entry.id, picked);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('Moved to ${formatHeaderDate(picked)}')));
}
