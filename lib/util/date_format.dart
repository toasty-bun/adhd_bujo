const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _monthAbbreviations = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// How far [day] is from [today] in whole calendar days (negative if past).
/// Counted on dates alone, so a daylight saving change can't skew it.
int daysFrom(DateTime today, DateTime day) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

/// A short, human way to name [day] relative to [today] (default: now):
/// Yesterday, Today, Tomorrow, a weekday within the last or next six days,
/// otherwise a date such as "Nov 3" (with the year if it isn't this one).
String formatRelativeDay(DateTime day, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final diff = daysFrom(now, day);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  if (diff.abs() <= 6) return _weekdayNames[day.weekday - 1];

  final date = '${_monthAbbreviations[day.month - 1]} ${day.day}';
  return day.year == now.year ? date : '$date, ${day.year}';
}

/// A compact range of days, such as "Dec 21 \u2013 27", "Dec 28 \u2013 Jan 3"
/// or "Dec 28 \u2013 Jan 3, 2027". The year appears only when the range isn't
/// in the current one.
String formatDayRange(DateTime first, DateTime last, {DateTime? today}) {
  final year = (today ?? DateTime.now()).year;
  final start = '${_monthAbbreviations[first.month - 1]} ${first.day}';
  final end = first.month == last.month && first.year == last.year
      ? '${last.day}'
      : '${_monthAbbreviations[last.month - 1]} ${last.day}';
  final range = '$start \u2013 $end';
  return first.year == year && last.year == year ? range : '$range, ${last.year}';
}

/// "From yesterday", "From Friday", "From Nov 3": where a carried-over task
/// came from.
String formatFromDay(DateTime day, {DateTime? today}) {
  final label = formatRelativeDay(day, today: today);
  return 'From ${label == 'Yesterday' ? 'yesterday' : label}';
}

DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String formatHeaderDate(DateTime date) {
  final weekday = _weekdayNames[date.weekday - 1];
  final month = _monthNames[date.month - 1];
  return '$weekday, $month ${date.day}';
}

String formatTime(DateTime time) {
  final hour24 = time.hour;
  final hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  final period = hour24 < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

String formatHourLabel(int hour) {
  final hourOfDay = hour % 24;
  final display = hourOfDay % 12 == 0 ? 12 : hourOfDay % 12;
  final period = hourOfDay < 12 ? 'AM' : 'PM';
  return '$display $period';
}
