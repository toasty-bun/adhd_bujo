/// Which days of the week a habit runs on.
///
/// Weekdays are numbered as in [DateTime]: Monday is 1, Sunday is 7. A habit
/// is stored as a bitmask (bit 0 is Monday), with null meaning every day, so
/// every habit made before schedules existed keeps running daily.
library;

const everyWeekday = {1, 2, 3, 4, 5, 6, 7};

const _weekdayAbbreviations = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The bitmask to store for [days], or null for every day. Days outside 1-7
/// are ignored; an empty set also means every day, since a habit that never
/// runs isn't one.
int? weekdaysToMask(Set<int>? days) {
  final valid = {
    for (final d in days ?? const <int>{})
      if (d >= 1 && d <= 7) d,
  };
  if (valid.isEmpty || valid.length == 7) return null;
  return valid.fold<int>(0, (mask, d) => mask | (1 << (d - 1)));
}

/// The weekdays a stored [mask] stands for.
Set<int> maskToWeekdays(int? mask) {
  if (mask == null || mask == 0) return everyWeekday;
  return {
    for (var d = 1; d <= 7; d++)
      if (mask & (1 << (d - 1)) != 0) d,
  };
}

/// Whether a habit with this [mask] runs on [weekday] (1 = Monday).
bool habitRunsOn(int? mask, int weekday) =>
    maskToWeekdays(mask).contains(weekday);

/// "Every day", "Weekdays", "Weekends" or "Mon \u00b7 Wed \u00b7 Fri".
String describeHabitDays(int? mask) {
  final days = maskToWeekdays(mask);
  if (days.length == 7) return 'Every day';
  if (days.length == 5 && !days.contains(6) && !days.contains(7)) {
    return 'Weekdays';
  }
  if (days.length == 2 && days.contains(6) && days.contains(7)) {
    return 'Weekends';
  }
  return [
    for (final d in days.toList()..sort()) _weekdayAbbreviations[d - 1],
  ].join(' \u00b7 ');
}

String weekdayAbbreviation(int weekday) => _weekdayAbbreviations[weekday - 1];
