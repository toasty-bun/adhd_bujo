import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../data/repositories/entry_repository.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import 'day_entries.dart';

enum EntryAction { toggleStatus, migrate, moveToDay, drop, delete }

/// Whether [entry] can be moved to another day: only entries still open, since
/// done, migrated and dropped ones are a record of what happened.
bool canMoveToDay(Entry entry) => entry.status == EntryStatus.open;

/// Whether "move to today" makes sense: an open entry that isn't already on
/// today.
bool canMigrateToToday(Entry entry, {DateTime? now}) =>
    entry.status == EntryStatus.open &&
    !isSameDay(entryDay(entry), now ?? DateTime.now());

/// Shows [message] with an Undo button that runs [onUndo]. Meant for actions
/// that are quick to do and easy to do by accident, so they need no
/// confirmation dialog but can be taken back.
void showUndoSnackBar(
  ScaffoldMessengerState? messenger,
  String message,
  Future<void> Function() onUndo,
) {
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, maxLines: 1, overflow: TextOverflow.ellipsis),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            try {
              await onUndo();
            } catch (_) {
              // The data changed underneath (say, already restored): nothing
              // sensible to undo, and nothing worth alarming anyone about.
            }
          },
        ),
      ),
    );
}

String _quoted(Entry entry) => '\u201c${entry.content}\u201d';

Future<void> applyEntryAction(
  BuildContext context,
  WidgetRef ref,
  Entry entry,
  EntryAction action,
) async {
  final repo = ref.read(entryRepositoryProvider);
  // The entry's tile (or its whole screen) may be gone by the time an action
  // finishes, so take the messenger now rather than using this context later.
  final messenger = ScaffoldMessenger.maybeOf(context);
  switch (action) {
    case EntryAction.toggleStatus:
      await repo.updateStatus(
        entry.id,
        entry.status == EntryStatus.done
            ? EntryStatus.open
            : EntryStatus.done,
      );
    case EntryAction.migrate:
      final copyId = await repo.migrateEntry(entry.id);
      showUndoSnackBar(
        messenger,
        'Moved ${_quoted(entry)} to today',
        () => repo.undoMigration(
          originalId: entry.id,
          copyId: copyId,
          originalStatus: entry.status,
        ),
      );
    case EntryAction.moveToDay:
      await _moveToDay(context, repo, entry);
    case EntryAction.drop:
      await repo.updateStatus(entry.id, EntryStatus.dropped);
      showUndoSnackBar(
        messenger,
        'Dropped ${_quoted(entry)}',
        () => repo.updateStatus(entry.id, entry.status),
      );
    case EntryAction.delete:
      await repo.deleteEntry(entry.id);
      showUndoSnackBar(
        messenger,
        'Deleted ${_quoted(entry)}',
        () => repo.restoreEntry(entry),
      );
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
