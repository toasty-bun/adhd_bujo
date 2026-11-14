import 'package:material_ui/material_ui.dart';

import '../../util/date_format.dart';
import 'widgets/timeline_grid.dart';

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({super.key});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  var _day = dateOnly(DateTime.now());

  void _shiftDay(int delta) {
    setState(() => _day = _day.add(Duration(days: delta)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Previous day',
          onPressed: () => _shiftDay(-1),
        ),
        title: Text(formatHeaderDate(_day)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next day',
            onPressed: () => _shiftDay(1),
          ),
        ],
      ),
      body: TimelineGrid(day: _day),
    );
  }
}
