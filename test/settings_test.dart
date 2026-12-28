import 'package:chores/views/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every reminder interval fires on the days its label promises', () {
    expect(reminderWeekdays(Intervals.onceBegin), [DateTime.monday]);
    expect(reminderWeekdays(Intervals.onceMiddle), [DateTime.wednesday]);
    expect(reminderWeekdays(Intervals.onceEnd), [DateTime.saturday]);
    expect(reminderWeekdays(Intervals.twice), hasLength(2));
    expect(reminderWeekdays(Intervals.every), [1, 2, 3, 4, 5, 6, 7]);
  });
}
