import 'package:material_ui/material_ui.dart';

import '../../../util/habit_days.dart';

/// Seven chips, Monday to Sunday, for choosing the days a habit runs on.
/// At least one day always stays chosen: a habit that never runs isn't one.
class WeekdayChips extends StatelessWidget {
  const WeekdayChips({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (var day = 1; day <= 7; day++)
          FilterChip(
            key: Key('habitDay_$day'),
            label: Text(weekdayAbbreviation(day)),
            selected: selected.contains(day),
            showCheckmark: false,
            onSelected: (on) {
              final next = {...selected};
              if (on) {
                next.add(day);
              } else if (next.length > 1) {
                next.remove(day);
              }
              onChanged(next);
            },
          ),
      ],
    );
  }
}
