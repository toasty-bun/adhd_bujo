import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database.dart';
import '../../providers/entry_providers.dart';
import '../../providers/selected_day_provider.dart';
import '../../util/date_format.dart';
import '../common/day_entries.dart';
import '../edit_entry/edit_entry_screen.dart';

/// How many entries a day shows before "more".
const _maxRowsPerDay = 5;

/// Seven days at a glance, starting today, to look ahead and plan.
///
/// Tapping a day opens it on Today; the plus on a day adds something to it
/// without leaving the week.
class WeekScreen extends ConsumerStatefulWidget {
  const WeekScreen({super.key, this.onOpenDay});

  /// Called after a day has been chosen, so the app can switch to Today.
  final VoidCallback? onOpenDay;

  @override
  ConsumerState<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends ConsumerState<WeekScreen> {
  /// First day shown, or null to follow today.
  DateTime? _start;

  DateTime get _today => dateOnly(DateTime.now());
  DateTime get _first => _start ?? _today;

  void _shift(int days) {
    final moved = _first.add(Duration(days: days));
    setState(() => _start = isSameDay(moved, _today) ? null : moved);
  }

  void _openDay(DateTime day) {
    ref.read(selectedDayProvider.notifier).select(day);
    widget.onOpenDay?.call();
  }

  @override
  Widget build(BuildContext context) {
    final first = _first;
    final days = [
      for (var i = 0; i < 7; i++) DateTime(first.year, first.month, first.day + i),
    ];
    final selected = effectiveDay(ref.watch(selectedDayProvider));
    final entriesAsync = ref.watch(allEntriesProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Previous week',
          onPressed: () => _shift(-7),
        ),
        title: Text(formatDayRange(days.first, days.last)),
        centerTitle: true,
        actions: [
          if (_start != null)
            IconButton(
              icon: const Icon(Icons.today),
              tooltip: 'Jump to this week',
              onPressed: () => setState(() => _start = null),
            ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next week',
            onPressed: () => _shift(7),
          ),
        ],
      ),
      body: entriesAsync.when(
        data: (entries) => ListView(
          children: [
            for (final day in days)
              _DaySection(
                key: Key('weekDay_${day.year}-${day.month}-${day.day}'),
                day: day,
                today: _today,
                isSelected: isSameDay(day, selected),
                entries: entriesForDayView(
                  entries,
                  day,
                  isToday: isSameDay(day, _today),
                ),
                onOpen: () => _openDay(day),
              ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text('Error: $error')),
      ),
    );
  }
}

class _DaySection extends ConsumerWidget {
  const _DaySection({
    super.key,
    required this.day,
    required this.today,
    required this.isSelected,
    required this.entries,
    required this.onOpen,
  });

  final DateTime day;
  final DateTime today;
  final bool isSelected;

  /// This day's entries, chosen by [entriesForDayView].
  final List<Entry> entries;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final groups = groupDayEntries(entries);
    final ordered = [...groups.scheduled, ...groups.anytime];
    final shown = ordered.take(_maxRowsPerDay).toList();
    final hidden = ordered.length - shown.length;

    final relative = formatRelativeDay(day, today: today);
    final isNear = relative == 'Today' ||
        relative == 'Tomorrow' ||
        relative == 'Yesterday';

    return Container(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            width: 3,
            color: isSelected ? theme.colorScheme.primary : Colors.transparent,
          ),
          bottom: BorderSide(color: theme.dividerColor),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.only(left: 13, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: formatHeaderDate(day),
                            style: theme.textTheme.titleSmall,
                          ),
                          if (isNear)
                            TextSpan(
                              text: '  $relative',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    key: Key('weekAdd_${day.year}-${day.month}-${day.day}'),
                    icon: const Icon(Icons.add),
                    tooltip: 'Add to ${formatHeaderDate(day)}',
                    onPressed: () => _showAddSheet(context, ref, day),
                  ),
                ],
              ),
            ),
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'Nothing planned',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final entry in shown) _EntryRow(entry: entry),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: InkWell(
                onTap: onOpen,
                child: Text(
                  '+ $hidden more',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            )
          else if (shown.isNotEmpty)
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final Entry entry;

  IconData get _icon {
    switch (entry.status) {
      case EntryStatus.done:
        return Icons.check;
      case EntryStatus.dropped:
        return Icons.close;
      case EntryStatus.migrated:
        return Icons.arrow_forward;
      case EntryStatus.open:
        return switch (entry.type) {
          EntryType.task => Icons.fiber_manual_record,
          EntryType.event => Icons.circle_outlined,
          EntryType.note => Icons.remove,
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final struck =
        entry.status == EntryStatus.done || entry.status == EntryStatus.dropped;
    final muted = theme.colorScheme.onSurfaceVariant;
    final time = entry.timestamp;

    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EditEntryScreen(entry: entry)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 68,
              child: Text(
                time == null ? '' : formatTime(time),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
            Icon(_icon, size: 12, color: muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                entry.content,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  decoration: struck ? TextDecoration.lineThrough : null,
                  color: struck ? muted : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showAddSheet(BuildContext context, WidgetRef ref, DateTime day) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _AddToDaySheet(day: day),
  );
}

class _AddToDaySheet extends ConsumerStatefulWidget {
  const _AddToDaySheet({required this.day});

  final DateTime day;

  @override
  ConsumerState<_AddToDaySheet> createState() => _AddToDaySheetState();
}

class _AddToDaySheetState extends ConsumerState<_AddToDaySheet> {
  final _controller = TextEditingController();
  var _type = EntryType.task;

  static const _labels = {
    EntryType.task: 'Task',
    EntryType.event: 'Event',
    EntryType.note: 'Note',
  };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _controller.text.trim();
    if (content.isEmpty) return;

    await ref
        .read(entryRepositoryProvider)
        .createEntry(content: content, type: _type, plannedDate: widget.day);

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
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
          Text(
            'Add to ${formatHeaderDate(widget.day)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('weekAddField'),
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'What is it?'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          SegmentedButton<EntryType>(
            segments: [
              for (final type in EntryType.values)
                ButtonSegment(value: type, label: Text(_labels[type]!)),
            ],
            selected: {_type},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _type = selection.first),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: const Text('Add')),
        ],
      ),
    );
  }
}
