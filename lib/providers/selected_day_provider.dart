import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../util/date_format.dart';

/// The day the app is looking at, shared by Today, Timeline and Week so
/// switching between them stays on the same day.
///
/// Null means "follow the current day", so a view left on today moves on by
/// itself past midnight. Any other value is a specific date (date only).
class SelectedDayNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  /// Looks at [day]. Choosing today goes back to following it.
  void select(DateTime day) {
    final picked = dateOnly(day);
    state = isSameDay(picked, DateTime.now()) ? null : picked;
  }

  void jumpToToday() => state = null;
}

final selectedDayProvider = NotifierProvider<SelectedDayNotifier, DateTime?>(
  SelectedDayNotifier.new,
);

/// The date the app is on right now, given the [selected] day.
DateTime effectiveDay(DateTime? selected, {DateTime? now}) =>
    selected ?? dateOnly(now ?? DateTime.now());
