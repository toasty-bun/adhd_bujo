import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/database.dart';
import '../../../providers/collection_providers.dart';
import '../../../util/habit_days.dart';
import 'weekday_chips.dart';

/// Which days a habit runs on, with a way to change them.
class HabitScheduleRow extends ConsumerWidget {
  const HabitScheduleRow({super.key, required this.collection});

  final Collection collection;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final chosen = await showDialog<Set<int>>(
      context: context,
      builder: (context) =>
          _ScheduleDialog(initial: maskToWeekdays(collection.habitWeekdays)),
    );
    if (chosen == null) return;
    await ref
        .read(collectionRepositoryProvider)
        .setHabitWeekdays(collection.id, chosen);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 4, 4),
      child: Row(
        children: [
          const Icon(Icons.repeat),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Repeats: ${describeHabitDays(collection.habitWeekdays)}',
            ),
          ),
          IconButton(
            key: const Key('editHabitDays'),
            icon: const Icon(Icons.edit),
            tooltip: 'Change days',
            onPressed: () => _edit(context, ref),
          ),
        ],
      ),
    );
  }
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({required this.initial});

  final Set<int> initial;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  late var _days = widget.initial;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Repeat on'),
      content: WeekdayChips(
        selected: _days,
        onChanged: (days) => setState(() => _days = days),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _days),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
