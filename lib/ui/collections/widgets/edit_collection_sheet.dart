import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/database.dart';
import '../../../providers/collection_providers.dart';
import '../../../util/habit_days.dart';
import 'collection_palette.dart';
import 'weekday_chips.dart';

Future<void> showEditCollectionSheet(
  BuildContext context,
  Collection collection,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _EditCollectionSheet(collection: collection),
  );
}

/// Rename a collection, give it another color, or turn a habit into a plain
/// list or the other way round.
class _EditCollectionSheet extends ConsumerStatefulWidget {
  const _EditCollectionSheet({required this.collection});

  final Collection collection;

  @override
  ConsumerState<_EditCollectionSheet> createState() =>
      _EditCollectionSheetState();
}

class _EditCollectionSheetState extends ConsumerState<_EditCollectionSheet> {
  late final _name = TextEditingController(text: widget.collection.name);
  late var _color = Color(widget.collection.color);
  late var _type = widget.collection.templateType;
  late var _days = maskToWeekdays(widget.collection.habitWeekdays);

  bool get _isHabit => _type == CollectionTemplateType.habit;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _confirmStoppingHabit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Turn this into a plain list?'),
        content: const Text(
          'It will stop adding a task each day, and its reminder and streak '
          'will go. The entries already in it stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Turn into a list'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;

    final stopsBeingHabit =
        widget.collection.templateType == CollectionTemplateType.habit &&
        !_isHabit;
    if (stopsBeingHabit && !await _confirmStoppingHabit()) return;
    if (!mounted) return;

    await ref
        .read(collectionRepositoryProvider)
        .editCollection(
          widget.collection.id,
          name: name,
          color: _color.toARGB32(),
          templateType: _type,
          habitWeekdays: _isHabit ? _days : null,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit collection', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              key: const Key('editCollectionNameField'),
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Name'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            CollectionColorPicker(
              selected: _color,
              onChanged: (color) => setState(() => _color = color),
            ),
            const SizedBox(height: 12),
            SegmentedButton<CollectionTemplateType>(
              segments: const [
                ButtonSegment(
                  value: CollectionTemplateType.habit,
                  label: Text('Habit'),
                ),
                ButtonSegment(
                  value: CollectionTemplateType.custom,
                  label: Text('Custom'),
                ),
              ],
              selected: {_type},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  setState(() => _type = selection.first),
            ),
            const SizedBox(height: 4),
            Text(
              describeCollectionKind(_isHabit),
              style: theme.textTheme.bodySmall,
            ),
            if (_isHabit) ...[
              const SizedBox(height: 12),
              Text('Repeats on', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              WeekdayChips(
                selected: _days,
                onChanged: (days) => setState(() => _days = days),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('saveCollection'),
              onPressed: _name.text.trim().isEmpty ? null : _save,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
