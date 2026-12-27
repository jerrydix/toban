import 'package:flutter_test/flutter_test.dart';
import 'package:week_of_year/date_week_extensions.dart';

import 'package:chores/views/overview.dart';

void main() {
  group('weeksInYear', () {
    test('years starting on a Thursday have 53 weeks', () {
      expect(DateTime(2015, 1, 1).weekday, DateTime.thursday);
      expect(weeksInYear(2015), 53);
      expect(DateTime(2026, 1, 1).weekday, DateTime.thursday);
      expect(weeksInYear(2026), 53);
    });

    test('leap years starting on a Wednesday have 53 weeks', () {
      expect(DateTime(2020, 1, 1).weekday, DateTime.wednesday);
      expect(weeksInYear(2020), 53);
    });

    test('other years have 52', () {
      expect(weeksInYear(2021), 52); // Friday
      expect(weeksInYear(2024), 52); // Monday, leap
      expect(weeksInYear(2025), 52); // Wednesday, not leap
    });
  });

  group('isoWeekYear', () {
    test('is the calendar year for most of the year', () {
      expect(isoWeekYear(DateTime(2026, 6, 15)), 2026);
      expect(isoWeekYear(DateTime(2026, 1, 1)), 2026);
      expect(isoWeekYear(DateTime(2026, 12, 31)), 2026);
    });

    test('late December in week 1 belongs to the next year', () {
      expect(isoWeekYear(DateTime(2025, 12, 28)), 2025);
      expect(isoWeekYear(DateTime(2025, 12, 29)), 2026);
    });

    test('early January in week 52 or 53 belongs to the previous year', () {
      expect(isoWeekYear(DateTime(2027, 1, 1)), 2026); // week 53
      expect(isoWeekYear(DateTime(2027, 1, 3)), 2026);
      expect(isoWeekYear(DateTime(2027, 1, 4)), 2027);
      expect(isoWeekYear(DateTime(2023, 1, 1)), 2022); // week 52
    });

    test('the table always has a row for the current week', () {
      for (var day = DateTime(2020);
          day.year < 2035;
          day = DateTime(day.year, day.month, day.day + 1)) {
        expect(day.weekOfYear, inInclusiveRange(1, weeksInYear(isoWeekYear(day))),
            reason: '$day');
      }
    });
  });
}
