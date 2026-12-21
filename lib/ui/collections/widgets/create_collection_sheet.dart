import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database.dart';
import '../../../providers/collection_providers.dart';
import '../../../util/habit_days.dart';
import 'collection_palette.dart';
import 'weekday_chips.dart';

Future<void> showCreateCollectionSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _CreateCollectionSheet(ref: ref),
  );
}

class _CreateCollectionSheet extends StatefulWidget {
  const _CreateCollectionSheet({required this.ref});

  final WidgetRef ref;

  @override
  State<_CreateCollectionSheet> createState() => _CreateCollectionSheetState();
}

class _CreateCollectionSheetState extends State<_CreateCollectionSheet> {
  final _controller = TextEditingController();
  var _color = collectionPalette.first;
  var _templateType = CollectionTemplateType.custom;
  var _habitDays = {...everyWeekday};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;

    await widget.ref
        .read(collectionRepositoryProvider)
        .createCollection(
          name: name,
          color: _color.toARGB32(),
          templateType: _templateType,
          habitWeekdays: _templateType == CollectionTemplateType.habit
              ? _habitDays
              : null,
        );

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
            'New collection',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('createCollectionNameField'),
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Name'),
            onSubmitted: (_) => _submit(),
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
            selected: {_templateType},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _templateType = selection.first),
          ),
          const SizedBox(height: 4),
          Text(
            describeCollectionKind(
              _templateType == CollectionTemplateType.habit,
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_templateType == CollectionTemplateType.habit) ...[
            const SizedBox(height: 12),
            Text('Repeats on', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            WeekdayChips(
              selected: _habitDays,
              onChanged: (days) => setState(() => _habitDays = days),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: const Text('Create')),
        ],
      ),
    );
  }
}
