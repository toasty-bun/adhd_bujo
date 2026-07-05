import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/entry_providers.dart';

enum EntryAction { toggleStatus, migrate, drop, delete }

Future<void> applyEntryAction(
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
    case EntryAction.drop:
      await repo.updateStatus(entry.id, EntryStatus.dropped);
    case EntryAction.delete:
      await repo.deleteEntry(entry.id);
  }
}
