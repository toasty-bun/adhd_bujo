import 'dart:async';

import 'package:flutter/widgets.dart';

/// Calls [onNewDay] whenever the app returns to the foreground and shortly
/// after each local midnight while it stays open, so daily work (like habit
/// generation) doesn't wait for the next cold start.
class DayRolloverRefresher extends StatefulWidget {
  const DayRolloverRefresher({
    super.key,
    required this.onNewDay,
    required this.child,
    this.clock = DateTime.now,
  });

  final Future<void> Function() onNewDay;
  final Widget child;
  final DateTime Function() clock;

  @override
  State<DayRolloverRefresher> createState() => _DayRolloverRefresherState();
}

class _DayRolloverRefresherState extends State<DayRolloverRefresher>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleNextMidnight();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      // The device clock or time zone may have changed while backgrounded.
      _scheduleNextMidnight();
    }
  }

  void _scheduleNextMidnight() {
    _timer?.cancel();
    final now = widget.clock();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    // A second of slack so we land safely on the new day.
    _timer = Timer(nextMidnight.difference(now) + const Duration(seconds: 1), () {
      _refresh();
      _scheduleNextMidnight();
    });
  }

  void _refresh() {
    // Errors must not escape a timer/lifecycle callback.
    unawaited(widget.onNewDay().catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
