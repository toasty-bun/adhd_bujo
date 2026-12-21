import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import '../common/day_entries.dart';
import '../common/entry_actions.dart';
import '../common/quick_add_bar.dart';
import '../search/search_screen.dart';
import 'widgets/entry_tile.dart';

/// The "Today" tab: one day's log at a time, with previous/next navigation.
/// On the current day it also lists unfinished tasks from earlier days so
/// they can be migrated to today or dropped.
class RapidLogScreen extends ConsumerStatefulWidget {
  const RapidLogScreen({super.key});

  @override
  ConsumerState<RapidLogScreen> createState() => _RapidLogScreenState();
}

class _RapidLogScreenState extends ConsumerState<RapidLogScreen> {
  /// The day being viewed, or null to follow the current day (so the view
  /// moves on by itself past midnight).
  DateTime? _selectedDay;

  DateTime get _today => dateOnly(DateTime.now());
  DateTime get _day => _selectedDay ?? _today;

  void _select(DateTime day) {
    final picked = dateOnly(day);
    setState(() => _selectedDay = isSameDay(picked, _today) ? null : picked);
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(_today.year + 5),
    );
    if (picked != null) _select(picked);
  }

  Future<void> _migrateAll(List<Entry> entries) async {
    final repo = ref.read(entryRepositoryProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);

    final moved = <({Entry original, int copyId})>[];
    for (final entry in entries) {
      moved.add((original: entry, copyId: await repo.migrateEntry(entry.id)));
    }

    showUndoSnackBar(
      messenger,
      'Moved ${moved.length} ${moved.length == 1 ? 'task' : 'tasks'} to today',
      () async {
        for (final m in moved) {
          await repo.undoMigration(
            originalId: m.original.id,
            copyId: m.copyId,
            originalStatus: m.original.status,
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(allEntriesProvider);
    final isToday = _selectedDay == null;
    final day = _day;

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
          if (!isToday)
            IconButton(
              icon: const Icon(Icons.today),
              tooltip: 'Jump to today',
              onPressed: () => setState(() => _selectedDay = null),
            ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next day',
            onPressed: () => _select(day.add(const Duration(days: 1))),
          ),
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search entries',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: entriesAsync.when(
              data: (entries) => _buildList(entries, day, isToday),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) =>
                  Center(child: Text('Error: $error')),
            ),
          ),
          // Today logs entries as they happen, future days plan them ahead;
          // past days are a record and take no new entries.
          if (!day.isBefore(_today))
            QuickAddBar(plannedDate: isToday ? null : day),
        ],
      ),
    );
  }

  Widget _buildList(List<Entry> entries, DateTime day, bool isToday) {
    final dayEntries = entriesForDayView(entries, day, isToday: isToday);
    final carriedOver = isToday ? unfinishedBefore(entries, day) : <Entry>[];

    if (dayEntries.isEmpty && carriedOver.isEmpty) {
      final message = isToday
          ? 'Nothing logged yet'
          : day.isAfter(_today)
              ? 'Nothing planned for this day'
              : 'Nothing was logged this day';
      return Center(child: Text(message));
    }

    Widget tile(Entry entry) => EntryTile(
          entry: entry,
          onAction: (action) => applyEntryAction(context, ref, entry, action),
        );

    return ListView(
      children: [
        if (carriedOver.isNotEmpty) ...[
          _SectionHeader(
            title: 'Unfinished from earlier (${carriedOver.length})',
            action: TextButton(
              onPressed: () => _migrateAll(carriedOver),
              child: const Text('Migrate all to today'),
            ),
          ),
          for (final entry in carriedOver) tile(entry),
          if (dayEntries.isNotEmpty) const _SectionHeader(title: 'Today'),
        ],
        for (final entry in dayEntries) tile(entry),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
