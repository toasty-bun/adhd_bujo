import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/collection_providers.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import '../../util/habit_streak.dart';
import '../common/day_entries.dart';
import '../common/entry_actions.dart';
import '../common/quick_add_bar.dart';
import '../common/visible_entries.dart';
import '../rapid_log/widgets/entry_tile.dart';
import 'widgets/edit_collection_sheet.dart';
import 'widgets/habit_reminder_row.dart';
import 'widgets/habit_schedule_row.dart';
import 'widgets/habit_streak_view.dart';

class CollectionDetailScreen extends ConsumerWidget {
  const CollectionDetailScreen({super.key, required this.collectionId});

  final int collectionId;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete collection?'),
        content: const Text(
          'Entries in this collection will be kept but unlinked.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(collectionRepositoryProvider)
          .deleteCollection(collectionId);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collectionAsync = ref.watch(collectionByIdProvider(collectionId));
    final entriesAsync = ref.watch(entriesByCollectionProvider(collectionId));

    return Scaffold(
      appBar: AppBar(
        title: Text(collectionAsync.value?.name ?? 'Collection'),
        actions: [
          if (collectionAsync.value case final collection?)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit collection',
              onPressed: () => showEditCollectionSheet(context, collection),
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Delete collection',
            onPressed: () => _confirmDelete(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          if (collectionAsync.value?.templateType ==
              CollectionTemplateType.habit) ...[
            entriesAsync.maybeWhen(
              data: (entries) => HabitStreakView(
                stats: calculateHabitStreak(
                  entries,
                  weekdays: collectionAsync.value!.habitWeekdays,
                ),
              ),
              orElse: () => const SizedBox.shrink(),
            ),
            HabitScheduleRow(collection: collectionAsync.value!),
            HabitReminderRow(collection: collectionAsync.value!),
          ],
          Expanded(
            child: entriesAsync.when(
              data: (entries) {
                final visible = visibleEntries(entries);
                if (visible.isEmpty) {
                  return const Center(child: Text('No entries yet'));
                }
                return ListView.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = visible[index];
                    return EntryTile(
                      entry: entry,
                      contextLabel: formatRelativeDay(entryDay(entry)),
                      onAction: (action) =>
                          applyEntryAction(context, ref, entry, action),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) =>
                  Center(child: Text('Error: $error')),
            ),
          ),
          QuickAddBar(collectionId: collectionId),
        ],
      ),
    );
  }
}
