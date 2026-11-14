import 'package:material_ui/material_ui.dart';

import '../../util/date_format.dart';
import 'widgets/timeline_grid.dart';

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({super.key});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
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

  @override
  Widget build(BuildContext context) {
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
          if (_selectedDay != null)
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
        ],
      ),
      // Keyed by day so each day starts at its own sensible scroll position.
      body: TimelineGrid(key: ValueKey(day), day: day),
    );
  }
}
