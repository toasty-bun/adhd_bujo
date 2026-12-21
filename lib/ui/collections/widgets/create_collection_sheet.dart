import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database.dart';
import '../../../providers/collection_providers.dart';
import '../../../util/habit_days.dart';
import 'weekday_chips.dart';

const _palette = <Color>[
  Color(0xFFE53935),
  Color(0xFFFB8C00),
  Color(0xFFFDD835),
  Color(0xFF43A047),
  Color(0xFF00ACC1),
  Color(0xFF1E88E5),
  Color(0xFF8E24AA),
  Color(0xFF6D4C41),
];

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
  var _color = _palette.first;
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _palette.map((color) {
              final selected = color.toARGB32() == _color.toARGB32();
              return GestureDetector(
                key: Key('paletteColor_${color.toARGB32()}'),
                onTap: () => setState(() => _color = color),
                child: CircleAvatar(
                  backgroundColor: color,
                  radius: 16,
                  child: selected
                      ? const Icon(Icons.check, color: Colors.white, size: 18)
                      : null,
                ),
              );
            }).toList(),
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
