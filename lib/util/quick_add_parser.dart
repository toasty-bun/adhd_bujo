import 'date_format.dart';

/// What quick add made of a line of text.
class QuickAddParse {
  const QuickAddParse({required this.content, this.day, this.time});

  /// The text to keep, with any day or time words taken out.
  final String content;

  /// The day it was for (date only), if the text named one or implied one by
  /// giving a time.
  final DateTime? day;

  /// The day and time of day, if the text gave a time.
  final DateTime? time;

  bool get hasSchedule => day != null;

  /// How to show what was understood: "Tomorrow \u00b7 3:00 PM", "Friday".
  String describe({DateTime? today}) {
    final d = day;
    if (d == null) return '';
    final label = formatRelativeDay(d, today: today);
    final t = time;
    return t == null ? label : '$label \u00b7 ${formatTime(t)}';
  }
}

const _weekdays = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

const _weekdayAbbreviations = {
  'mon': 1,
  'tue': 2,
  'tues': 2,
  'wed': 3,
  'thu': 4,
  'thur': 4,
  'thurs': 4,
  'fri': 5,
  'sat': 6,
  'sun': 7,
};

const _months = {
  'january': 1,
  'jan': 1,
  'february': 2,
  'feb': 2,
  'march': 3,
  'mar': 3,
  'april': 4,
  'apr': 4,
  'may': 5,
  'june': 6,
  'jun': 6,
  'july': 7,
  'jul': 7,
  'august': 8,
  'aug': 8,
  'september': 9,
  'sept': 9,
  'sep': 9,
  'october': 10,
  'oct': 10,
  'november': 11,
  'nov': 11,
  'december': 12,
  'dec': 12,
};

final _ampmTime = RegExp(
  r'\b(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s?([ap])\.?m\b\.?',
  caseSensitive: false,
);
final _clockTime = RegExp(
  r'\b(?:at\s+)?([01]?\d|2[0-3]):([0-5]\d)\b',
  caseSensitive: false,
);
final _noon = RegExp(r'\b(?:at\s+)?noon\b', caseSensitive: false);

// Not when it's possessive: "tomorrow's meeting" is a name, not a day.
final _today = RegExp(r"\btoday\b(?!['\u2019])", caseSensitive: false);
final _tomorrow = RegExp(
  r"\b(?:tomorrow|tmrw)\b(?!['\u2019])",
  caseSensitive: false,
);
final _inDays = RegExp(
  r'\bin\s+(\d{1,3})\s+(day|days|week|weeks)\b',
  caseSensitive: false,
);
final _weekday = RegExp(
  r'\b(?:(?:on|next)\s+)?(' + _weekdays.join('|') + r')\b',
  caseSensitive: false,
);
// Short weekday names are ordinary words too ("sun cream"), so they only count
// after "on".
final _weekdayShort = RegExp(
  r'\bon\s+(' + _weekdayAbbreviations.keys.join('|') + r')\b',
  caseSensitive: false,
);
final _monthDay = RegExp(
  r'\b(?:on\s+)?(' +
      (_months.keys.toList()..sort((a, b) => b.length - a.length)).join('|') +
      r')\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b',
  caseSensitive: false,
);

class _Found<T> {
  const _Found(this.start, this.end, this.value);

  final int start;
  final int end;
  final T value;
}

/// Reads a day and/or time out of [input], so "call mum tomorrow at 3pm"
/// becomes "call mum" for tomorrow at 3 PM.
///
/// Understood: times (3pm, 3:30 pm, 15:00, noon), "today", "tomorrow",
/// weekdays (friday, on fri, next monday), "in 3 days / 2 weeks" and dates
/// like "dec 25". A weekday means its next occurrence.
///
/// A time without a day means [defaultDay] if that is another day than today
/// (the day being viewed), otherwise today if the time is still ahead and
/// tomorrow if it has passed. If nothing is understood, or removing it would
/// leave nothing, the input comes back untouched.
QuickAddParse parseQuickAdd(
  String input, {
  required DateTime now,
  DateTime? defaultDay,
}) {
  final text = input.trim();
  final today = dateOnly(now);

  final time = _findTime(text);
  var day = _findDay(text, today);

  // "May 5 pm" could be either; the time wins.
  if (time != null &&
      day != null &&
      time.start < day.end &&
      day.start < time.end) {
    day = null;
  }
  if (time == null && day == null) return QuickAddParse(content: text);

  final content = _tidy(text, [
    if (time != null) (time.start, time.end),
    if (day != null) (day.start, day.end),
  ]);
  if (content.isEmpty) return QuickAddParse(content: text);

  DateTime resolvedDay;
  if (day != null) {
    resolvedDay = day.value;
  } else {
    final viewed = defaultDay == null ? today : dateOnly(defaultDay);
    final (hour, minute) = time!.value;
    if (!isSameDay(viewed, today)) {
      resolvedDay = viewed;
    } else {
      final todayAt = DateTime(
        today.year,
        today.month,
        today.day,
        hour,
        minute,
      );
      resolvedDay = todayAt.isAfter(now)
          ? today
          : DateTime(today.year, today.month, today.day + 1);
    }
  }

  final at = time == null
      ? null
      : DateTime(
          resolvedDay.year,
          resolvedDay.month,
          resolvedDay.day,
          time.value.$1,
          time.value.$2,
        );
  return QuickAddParse(content: content, day: resolvedDay, time: at);
}

_Found<(int, int)>? _findTime(String text) {
  final ampm = _ampmTime.firstMatch(text);
  if (ampm != null) {
    final hour12 = int.parse(ampm[1]!);
    final minute = int.parse(ampm[2] ?? '0');
    if (hour12 >= 1 && hour12 <= 12 && minute <= 59) {
      final pm = ampm[3]!.toLowerCase() == 'p';
      final hour = hour12 % 12 + (pm ? 12 : 0);
      return _Found(ampm.start, ampm.end, (hour, minute));
    }
  }

  final clock = _clockTime.firstMatch(text);
  if (clock != null) {
    return _Found(clock.start, clock.end, (
      int.parse(clock[1]!),
      int.parse(clock[2]!),
    ));
  }

  final noon = _noon.firstMatch(text);
  if (noon != null) return _Found(noon.start, noon.end, (12, 0));
  return null;
}

_Found<DateTime>? _findDay(String text, DateTime today) {
  DateTime plus(int days) =>
      DateTime(today.year, today.month, today.day + days);

  final todayMatch = _today.firstMatch(text);
  if (todayMatch != null) {
    return _Found(todayMatch.start, todayMatch.end, today);
  }

  final tomorrow = _tomorrow.firstMatch(text);
  if (tomorrow != null) return _Found(tomorrow.start, tomorrow.end, plus(1));

  final inDays = _inDays.firstMatch(text);
  if (inDays != null) {
    final n = int.parse(inDays[1]!);
    final weeks = inDays[2]!.toLowerCase().startsWith('w');
    if (n >= 1) {
      return _Found(inDays.start, inDays.end, plus(weeks ? n * 7 : n));
    }
  }

  DateTime nextWeekday(int weekday) {
    var ahead = (weekday - today.weekday + 7) % 7;
    if (ahead == 0) ahead = 7;
    return plus(ahead);
  }

  final weekday = _weekday.firstMatch(text);
  if (weekday != null) {
    final index = _weekdays.indexOf(weekday[1]!.toLowerCase()) + 1;
    return _Found(weekday.start, weekday.end, nextWeekday(index));
  }
  final short = _weekdayShort.firstMatch(text);
  if (short != null) {
    return _Found(
      short.start,
      short.end,
      nextWeekday(_weekdayAbbreviations[short[1]!.toLowerCase()]!),
    );
  }

  final monthDay = _monthDay.firstMatch(text);
  if (monthDay != null) {
    final month = _months[monthDay[1]!.toLowerCase()]!;
    final dayOfMonth = int.parse(monthDay[2]!);
    var date = DateTime(today.year, month, dayOfMonth);
    final real = date.month == month && date.day == dayOfMonth;
    if (real && dayOfMonth >= 1) {
      if (date.isBefore(today)) {
        date = DateTime(today.year + 1, month, dayOfMonth);
      }
      return _Found(monthDay.start, monthDay.end, date);
    }
  }
  return null;
}

/// [text] without the given (start, end) spans, spaces tidied and any
/// connecting "at/on/for/by" left dangling at either end removed.
String _tidy(String text, List<(int, int)> spans) {
  final sorted = [...spans]..sort((a, b) => b.$1.compareTo(a.$1));
  var out = text;
  for (final (start, end) in sorted) {
    out = '${out.substring(0, start)} ${out.substring(end)}';
  }
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  out = out.replaceAll(RegExp(r'^[,;:\-\u2013\s]+|[,;:\-\u2013\s]+$'), '');
  out = out.replaceAll(
    RegExp(r'\s+(?:at|on|for|by)$', caseSensitive: false),
    '',
  );
  out = out.replaceAll(
    RegExp(r'^(?:at|on|for|by)\s+', caseSensitive: false),
    '',
  );
  return out.trim();
}
