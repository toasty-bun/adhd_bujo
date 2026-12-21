import 'package:adhd_bujo/util/quick_add_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A Monday afternoon.
  final now = DateTime(2026, 12, 21, 14, 0);

  QuickAddParse parse(String text, {DateTime? viewing}) =>
      parseQuickAdd(text, now: now, defaultDay: viewing);

  /// The text left, and the time it was set for (or null).
  (String, DateTime?) read(String text, {DateTime? viewing}) {
    final p = parse(text, viewing: viewing);
    return (p.content, p.time);
  }

  void expectNothingUnderstood(String text) {
    final p = parse(text);
    expect(p.content, text, reason: text);
    expect(p.day, isNull, reason: text);
    expect(p.time, isNull, reason: text);
    expect(p.hasSchedule, isFalse, reason: text);
  }

  group('times', () {
    test('am and pm, with or without minutes, spaces and "at"', () {
      expect(read('Call mum 3pm'), ('Call mum', DateTime(2026, 12, 21, 15)));
      expect(read('Call mum at 3pm'), ('Call mum', DateTime(2026, 12, 21, 15)));
      expect(read('Call mum 3:30pm'), (
        'Call mum',
        DateTime(2026, 12, 21, 15, 30),
      ));
      expect(read('Call mum 3:30 PM'), (
        'Call mum',
        DateTime(2026, 12, 21, 15, 30),
      ));
      expect(read('Call mum at 3 p.m.'), (
        'Call mum',
        DateTime(2026, 12, 21, 15),
      ));
    });

    test('24-hour times', () {
      expect(read('Dentist 15:00'), ('Dentist', DateTime(2026, 12, 21, 15)));
      expect(read('Dentist at 17:45'), (
        'Dentist',
        DateTime(2026, 12, 21, 17, 45),
      ));
    });

    test('noon, and the 12 o\'clock edge cases', () {
      expect(read('Lunch noon').$2, DateTime(2026, 12, 22, 12)); // passed today
      expect(read('Lunch 12pm').$2, DateTime(2026, 12, 22, 12));
      expect(read('Night shift 12am').$2, DateTime(2026, 12, 22, 0));
      expect(read('Lunch tomorrow 12:30pm').$2, DateTime(2026, 12, 22, 12, 30));
    });

    test('a time still ahead is today, one that has passed is tomorrow', () {
      expect(read('Call 3pm').$2, DateTime(2026, 12, 21, 15));
      expect(read('Gym 7am').$2, DateTime(2026, 12, 22, 7));
      expect(read('Call 2:00pm').$2, DateTime(2026, 12, 22, 14)); // == now
    });

    test('things that merely look like times are left alone', () {
      for (final text in [
        'Meet at 25:00',
        'Read chapter 3',
        'Buy 13pm things',
        'Ratio 1:1',
        'Call 5',
        'Call at 0:75',
      ]) {
        expectNothingUnderstood(text);
      }
    });

    test('only the first time is used', () {
      expect(read('Meet 3pm or 4pm'), (
        'Meet or 4pm',
        DateTime(2026, 12, 21, 15),
      ));
    });
  });

  group('days', () {
    test('today and tomorrow', () {
      expect(parse('Pay rent today').day, DateTime(2026, 12, 21));
      expect(parse('Pay rent tomorrow').day, DateTime(2026, 12, 22));
      expect(parse('Pay rent tmrw').day, DateTime(2026, 12, 22));
      expect(parse('Pay rent tomorrow').time, isNull);
      expect(parse('Pay rent tomorrow').content, 'Pay rent');
    });

    test('a weekday is its next occurrence, never today', () {
      expect(parse('Gym friday').day, DateTime(2026, 12, 25));
      expect(parse('Gym on friday').day, DateTime(2026, 12, 25));
      expect(parse('Gym next friday').day, DateTime(2026, 12, 25));
      expect(
        parse('Review monday').day,
        DateTime(2026, 12, 28),
      ); // today is Monday
      expect(parse('Review Tuesday').day, DateTime(2026, 12, 22));
      expect(parse('Church sunday').day, DateTime(2026, 12, 27));
    });

    test('short weekday names only count after "on"', () {
      expect(parse('Gym on fri').day, DateTime(2026, 12, 25));
      expect(parse('Church on sun').day, DateTime(2026, 12, 27));
      expectNothingUnderstood('Gym fri');
      expectNothingUnderstood('Buy sun cream');
      expectNothingUnderstood('Sat nav broken');
    });

    test('in N days or weeks', () {
      expect(parse('Follow up in 3 days').day, DateTime(2026, 12, 24));
      expect(parse('Follow up in 1 day').day, DateTime(2026, 12, 22));
      expect(parse('Follow up in 2 weeks').day, DateTime(2027, 1, 4));
      expectNothingUnderstood('Follow up in 0 days');
    });

    test('a month and day, rolling to next year once it has passed', () {
      expect(parse('Party dec 25').day, DateTime(2026, 12, 25));
      expect(parse('Party December 25th').day, DateTime(2026, 12, 25));
      expect(parse('Party on dec 25').day, DateTime(2026, 12, 25));
      expect(parse('Taxes jan 5').day, DateTime(2027, 1, 5));
      final p = parse('Today\'s date dec 21');
      expect(p.day, DateTime(2026, 12, 21));
      expect(p.content, 'Today\'s date'); // "Today's" is not the day today
      expect(parse('Visit may 5').day, DateTime(2027, 5, 5));
    });

    test('impossible dates and bare month names are ignored', () {
      expectNothingUnderstood('Party feb 30');
      expectNothingUnderstood('Party dec 0');
      expectNothingUnderstood('Buy may');
      expectNothingUnderstood('Pick a march');
    });
  });

  group('together', () {
    test('day and time in either order', () {
      final expected = ('Dentist', DateTime(2026, 12, 22, 9, 30));
      expect(read('Dentist tomorrow at 9:30am'), expected);
      expect(read('Dentist at 9:30am tomorrow'), expected);
      expect(read('Dentist 9:30am tomorrow'), expected);
      expect(read('tomorrow 9:30am Dentist'), expected);
    });

    test('weekday and date with a time', () {
      expect(read('Dentist on friday at 9:30am'), (
        'Dentist',
        DateTime(2026, 12, 25, 9, 30),
      ));
      expect(read('Party dec 25 5pm'), ('Party', DateTime(2026, 12, 25, 17)));
    });

    test('an explicit day beats the day being viewed', () {
      final viewing = DateTime(2026, 12, 24);
      expect(
        read('Call 3pm tomorrow', viewing: viewing).$2,
        DateTime(2026, 12, 22, 15),
      );
    });

    test('a time alone lands on the day being viewed', () {
      final viewing = DateTime(2026, 12, 24);
      expect(read('Call mum 3pm', viewing: viewing), (
        'Call mum',
        DateTime(2026, 12, 24, 15),
      ));
      // Even a time that has "passed" is fine on a later day.
      expect(read('Gym 7am', viewing: viewing).$2, DateTime(2026, 12, 24, 7));
    });

    test('viewing today behaves like no day at all', () {
      final today = DateTime(2026, 12, 21);
      expect(read('Call 3pm', viewing: today).$2, DateTime(2026, 12, 21, 15));
      expect(read('Gym 7am', viewing: today).$2, DateTime(2026, 12, 22, 7));
    });

    test('"May 5 pm" is read as a time, not a date', () {
      final p = parse('Visit May 5 pm');
      expect(p.time, DateTime(2026, 12, 21, 17));
      expect(p.content, 'Visit May');
    });
  });

  group('what is left of the text', () {
    test('connecting words and punctuation go with the date', () {
      expect(parse('Call mum, tomorrow').content, 'Call mum');
      expect(parse('tomorrow: call mum').content, 'call mum');
      expect(parse('Call mum for tomorrow').content, 'Call mum');
      expect(parse('on friday gym').content, 'gym');
      expect(parse('Dentist at 3pm').content, 'Dentist');
      expect(parse('Dentist - 3pm').content, 'Dentist');
    });

    test('the rest keeps its own capitalisation', () {
      final p = parse('Call MUM at the Bank tomorrow 3PM');
      expect(p.content, 'Call MUM at the Bank');
      expect(p.time, DateTime(2026, 12, 22, 15));
    });

    test('a date or time with nothing else is left as text', () {
      for (final text in [
        'tomorrow',
        '3pm',
        'on friday',
        'dec 25',
        'tomorrow 3pm',
      ]) {
        expectNothingUnderstood(text);
      }
    });

    test('a possessive is a name, not a day', () {
      expectNothingUnderstood('Tomorrow\'s meeting notes');
      expectNothingUnderstood('Plan today\'s agenda');
      expect(
        parse('Tomorrow\'s meeting notes friday').content,
        'Tomorrow\'s meeting notes',
      );
    });

    test('plain text is untouched', () {
      expectNothingUnderstood('Buy milk');
      expectNothingUnderstood('');
      expect(parse('  Buy milk  ').content, 'Buy milk');
    });
  });

  test('describing what was understood', () {
    expect(
      parseQuickAdd('Dentist tomorrow 3pm', now: now).describe(today: now),
      'Tomorrow \u00b7 3:00 PM',
    );
    expect(
      parseQuickAdd('Gym on friday', now: now).describe(today: now),
      'Friday',
    );
    expect(
      parseQuickAdd('Call 3pm', now: now).describe(today: now),
      'Today \u00b7 3:00 PM',
    );
    expect(
      parseQuickAdd('Party dec 25 5pm', now: now).describe(today: now),
      'Friday \u00b7 5:00 PM',
    );
    expect(parseQuickAdd('Buy milk', now: now).describe(today: now), '');
  });
}
