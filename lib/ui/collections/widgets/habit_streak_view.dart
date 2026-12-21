import 'package:material_ui/material_ui.dart';

import '../../../util/date_format.dart';
import '../../../util/habit_streak.dart';

class HabitStreakView extends StatelessWidget {
  const HabitStreakView({super.key, required this.stats});

  final HabitStreakStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = dateOnly(DateTime.now());

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_fire_department,
                color: stats.currentStreak > 0
                    ? Colors.orange
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                '${stats.currentStreak} day${stats.currentStreak == 1 ? '' : 's'}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(width: 16),
              Text(
                'Best: ${stats.longestStreak}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: stats.recentHistory.entries.map((entry) {
              final day = entry.key;
              final done = entry.value;
              final isToday = isSameDay(day, today);
              // A day off: faded, so a gap in the grid isn't read as a miss.
              final dayOff = !done && stats.recentScheduled[day] == false;
              return Container(
                key: ValueKey('habitDay_${day.toIso8601String()}'),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: done
                      ? scheme.primary
                      : dayOff
                      ? scheme.surfaceContainerLow
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                  border: isToday
                      ? Border.all(color: scheme.primary, width: 2)
                      : null,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
