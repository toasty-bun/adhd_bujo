import 'package:adhd_bujo/ui/common/day_rollover_refresher.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('refreshes shortly after midnight and keeps doing so',
      (tester) async {
    var calls = 0;
    final start = DateTime(2026, 11, 14, 23, 59);
    await tester.pumpWidget(
      DayRolloverRefresher(
        clock: () => start,
        onNewDay: () async => calls++,
        child: const SizedBox(),
      ),
    );

    await tester.pump(const Duration(seconds: 30));
    expect(calls, 0);

    await tester.pump(const Duration(seconds: 40));
    expect(calls, 1);

    // The following midnight is scheduled as well (clock is fixed in the
    // test, so it is another minute-and-a-second away).
    await tester.pump(const Duration(seconds: 61));
    expect(calls, 2);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('refreshes when the app is resumed', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      DayRolloverRefresher(
        onNewDay: () async => calls++,
        child: const SizedBox(),
      ),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(calls, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls, 1);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failing refresh does not throw', (tester) async {
    await tester.pumpWidget(
      DayRolloverRefresher(
        onNewDay: () async => throw StateError('boom'),
        child: const SizedBox(),
      ),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
  });
}
