import 'package:chores/data/userprefs.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/native/controls.dart';
import 'package:chores/views/settings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'iphone.dart';

void main() {
  test('every reminder interval fires on the days its label promises', () {
    expect(reminderWeekdays(Intervals.onceBegin), [DateTime.monday]);
    expect(reminderWeekdays(Intervals.onceMiddle), [DateTime.wednesday]);
    expect(reminderWeekdays(Intervals.onceEnd), [DateTime.saturday]);
    expect(reminderWeekdays(Intervals.twice), hasLength(2));
    expect(reminderWeekdays(Intervals.every), [1, 2, 3, 4, 5, 6, 7]);
  });

  for (final language in AppLocalizations.supportedLocales) {
    testWidgets('on an iPhone the rows line up and show it all in $language',
        (tester) async {
      final phone = FakeIPhone();
      SharedPreferences.setMockInitialValues({'notInterval': 1});
      await UserPreferences.init();
      tester.view
        ..physicalSize = const Size(402, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        locale: language,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: const Settings(),
      ));
      await tester.pumpAndSettle();
      final loc = AppLocalizations.of(tester.element(find.byType(Settings)))!;

      final pages = find.byIcon(CupertinoIcons.chevron_forward);
      final menus = find.byIcon(CupertinoIcons.chevron_up_chevron_down);
      expect(pages, findsNWidgets(3));
      expect(menus, findsNWidgets(4));
      expect(find.byType(NativeSwitch), findsNWidgets(2));
      final end = tester.getTopRight(pages.first).dx;
      expect(end, greaterThan(402 - 16 - 24));
      for (final arrow in [
        for (var i = 0; i < 3; i++) pages.at(i),
        for (var i = 0; i < 4; i++) menus.at(i),
      ]) {
        expect(tester.getTopRight(arrow).dx, end);
      }

      // The menu opens at the row that was tapped.
      phone.answer = (_) => null;
      await tester.tap(find.text(loc.theme));
      await tester.pumpAndSettle();
      final place = (phone.asked.single.arguments as Map)['place'] as List;
      expect(place[0] + place[2], closeTo(402 - 16, 1));
      expect(place[1], lessThan(tester.getTopLeft(find.text(loc.theme)).dy));
      expect(place[1] + place[3],
          greaterThan(tester.getBottomLeft(find.text(loc.theme)).dy));

      for (final text in [loc.sys, loc.friday, loc.algo_rotating]) {
        final shown = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(text), matching: find.byType(RichText)));
        expect(shown.didExceedMaxLines, isFalse, reason: text);
        expect(shown.overflow, isNot(TextOverflow.ellipsis), reason: text);
      }
    });
  }
}
