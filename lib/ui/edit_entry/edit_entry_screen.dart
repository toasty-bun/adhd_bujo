import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers/collection_providers.dart';
import '../../providers/entry_providers.dart';
import '../../util/date_format.dart';
import '../../util/duration_options.dart';
import '../common/entry_actions.dart';
import '../common/entry_actions_sheet.dart';

enum _LeaveChoice { keepEditing, discard, save }

class EditEntryScreen extends ConsumerStatefulWidget {
  const EditEntryScreen({super.key, required this.entry});

  final Entry entry;

  @override
  ConsumerState<EditEntryScreen> createState() => _EditEntryScreenState();
}

class _EditEntryScreenState extends ConsumerState<EditEntryScreen> {
  late var _current = widget.entry;
  late final _contentController = TextEditingController(
    text: widget.entry.content,
  );
  late var _type = widget.entry.type;
  DateTime? _timestamp;
  DateTime? _plannedDate;
  int? _duration;
  int? _collectionId;

  static const _typeLabels = {
    EntryType.task: 'Task',
    EntryType.event: 'Event',
    EntryType.note: 'Note',
  };

  @override
  void initState() {
    super.initState();
    _timestamp = widget.entry.timestamp;
    _plannedDate = widget.entry.plannedDate;
    _duration = widget.entry.duration;
    _collectionId = widget.entry.collectionId;
    // Typing changes whether there is anything to lose.
    _contentController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final initial = _timestamp ?? now;

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return;

    setState(() {
      _timestamp = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _duration ??= 30;
    });
  }

  void _clearTime() => setState(() {
    // Keep the entry on the day it was scheduled for.
    final old = _timestamp;
    if (old != null) _plannedDate = dateOnly(old);
    _timestamp = null;
  });

  Future<void> _pickPlannedDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _plannedDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _plannedDate = dateOnly(picked));
  }

  /// The entry as the form currently describes it, shaped the way saving
  /// stores it.
  Entry get _pending => _current.copyWith(
    content: _contentController.text.trim(),
    type: _type,
    timestamp: Value(_timestamp),
    // A scheduled time already fixes the day, so it takes over from any
    // separately planned day.
    plannedDate: Value(_timestamp == null ? _plannedDate : null),
    duration: Value(_timestamp == null ? null : _duration),
    collectionId: Value(_collectionId),
  );

  /// Whether leaving now would throw something away.
  bool get _isDirty => _pending != _current;

  /// Stores the form. Returns false, and says why, if it can't be saved.
  Future<bool> _persist() async {
    if (_contentController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Add some text first.')));
      return false;
    }
    await ref.read(entryRepositoryProvider).updateEntry(_pending);
    return true;
  }

  Future<void> _save() async {
    if (await _persist() && mounted) Navigator.pop(context);
  }

  /// Back was pressed with unsaved changes: ask what to do with them.
  Future<void> _confirmLeave() async {
    final choice = await showDialog<_LeaveChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save your changes?'),
        content: const Text('You have changes that haven\'t been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _LeaveChoice.keepEditing),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _LeaveChoice.discard),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _LeaveChoice.save),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted) return;

    switch (choice) {
      case _LeaveChoice.save:
        await _save();
      case _LeaveChoice.discard:
        Navigator.pop(context);
      case _LeaveChoice.keepEditing || null:
        break;
    }
  }

  Future<void> _showActions() async {
    final action = await showEntryActionsSheet(context, _current);
    if (action == null || !mounted) return;

    await applyEntryAction(context, ref, _current, action);

    if (action == EntryAction.delete) {
      if (mounted) Navigator.pop(context);
      return;
    }

    final refreshed = await ref
        .read(entryRepositoryProvider)
        .getById(_current.id);
    if (refreshed == null || !mounted) return;
    setState(() {
      _current = refreshed;
      if (action == EntryAction.moveToDay) {
        // Pick up the new day so saving doesn't move the entry back.
        _timestamp = refreshed.timestamp;
        _plannedDate = refreshed.plannedDate;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final timestamp = _timestamp;
    final collectionsAsync = ref.watch(allCollectionsProvider);

    return PopScope(
      // Back (button or gesture) is held while there are unsaved changes.
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Edit entry'),
          actions: [
            IconButton(
              icon: const Icon(Icons.check),
              tooltip: 'Save',
              onPressed: _save,
            ),
            IconButton(
              icon: const Icon(Icons.more_vert),
              tooltip: 'More actions',
              onPressed: _showActions,
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('editEntryContentField'),
                controller: _contentController,
                autofocus: true,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(labelText: 'Content'),
              ),
              const SizedBox(height: 16),
              SegmentedButton<EntryType>(
                segments: EntryType.values
                    .map(
                      (type) => ButtonSegment(
                        value: type,
                        label: Text(_typeLabels[type]!),
                      ),
                    )
                    .toList(),
                selected: {_type},
                showSelectedIcon: false,
                onSelectionChanged: (selection) =>
                    setState(() => _type = selection.first),
              ),
              const SizedBox(height: 16),
              if (timestamp == null)
                OutlinedButton.icon(
                  onPressed: _pickDateTime,
                  icon: const Icon(Icons.schedule),
                  label: const Text('Add time'),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${formatHeaderDate(timestamp)} · ${formatTime(timestamp)}',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit),
                      tooltip: 'Change time',
                      onPressed: _pickDateTime,
                    ),
                    IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Remove time',
                      onPressed: _clearTime,
                    ),
                  ],
                ),
              if (timestamp == null) ...[
                const SizedBox(height: 8),
                if (_plannedDate == null)
                  OutlinedButton.icon(
                    key: const Key('planDayButton'),
                    onPressed: _pickPlannedDate,
                    icon: const Icon(Icons.event),
                    label: const Text('Plan for a day'),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Planned for ${formatHeaderDate(_plannedDate!)}',
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit),
                        tooltip: 'Change planned day',
                        onPressed: _pickPlannedDate,
                      ),
                      IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Remove planned day',
                        onPressed: () => setState(() => _plannedDate = null),
                      ),
                    ],
                  ),
              ],
              if (timestamp != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Duration'),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: _duration ?? 30,
                      items: durationOptionsFor(_duration ?? 30)
                          .map(
                            (minutes) => DropdownMenuItem(
                              value: minutes,
                              child: Text('$minutes min'),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => _duration = value);
                      },
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('Collection'),
                  const SizedBox(width: 12),
                  Expanded(
                    child: collectionsAsync.when(
                      data: (collections) => DropdownButton<int?>(
                        key: const Key('collectionDropdown'),
                        isExpanded: true,
                        value: _collectionId,
                        items: [
                          const DropdownMenuItem<int?>(
                            key: Key('collectionOption_none'),
                            value: null,
                            child: Text('None'),
                          ),
                          ...collections.map(
                            (collection) => DropdownMenuItem<int?>(
                              key: Key('collectionOption_${collection.id}'),
                              value: collection.id,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 8,
                                    backgroundColor: Color(collection.color),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(collection.name),
                                ],
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _collectionId = value),
                      ),
                      loading: () => const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      error: (error, stackTrace) => Text('Error: $error'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
