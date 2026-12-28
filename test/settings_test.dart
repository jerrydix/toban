import 'package:chores/data/userprefs.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/views/settings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

      final arrows = find.byIcon(CupertinoIcons.chevron_forward);
      expect(arrows, findsNWidgets(7));
      final end = tester.getTopRight(arrows.first).dx;
      expect(end, greaterThan(402 - 16 - 24));
      for (var i = 1; i < 7; i++) {
        expect(tester.getTopRight(arrows.at(i)).dx, end);
      }

      for (final text in [loc.sys, loc.friday, loc.algo_rotating]) {
        final shown = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(text), matching: find.byType(RichText)));
        expect(shown.didExceedMaxLines, isFalse, reason: text);
        expect(shown.overflow, isNot(TextOverflow.ellipsis), reason: text);
      }
    });
  }
}
