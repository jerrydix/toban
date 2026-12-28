import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/native/controls.dart';
import 'package:chores/widgets/adaptive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'iphone.dart';

void main() {
  final loc = AppLocalizationsEn();
  late FakeIPhone phone;
  setUp(() => phone = FakeIPhone());

  Future<void> pump(WidgetTester tester, Widget Function(BuildContext) build,
      {TargetPlatform platform = TargetPlatform.iOS,
      Brightness brightness = Brightness.light}) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(platform: platform, brightness: brightness),
      home: Scaffold(body: Center(child: Builder(builder: build))),
    ));
    await tester.pumpAndSettle();
  }

  group('a switch', () {
    Future<void> pumpSwitch(WidgetTester tester, Future<bool> Function() save,
        {Brightness brightness = Brightness.light}) {
      var value = false;
      return pump(
        tester,
        brightness: brightness,
        (_) => StatefulBuilder(
          builder: (context, setState) => NativeSwitch(
            value: value,
            label: 'Reminders',
            onChanged: (on) async {
              if (await save()) setState(() => value = on);
            },
          ),
        ),
      );
    }

    testWidgets('starts out with what is saved', (tester) async {
      await pumpSwitch(tester, () async => true, brightness: Brightness.dark);
      expect(
          phone.state('switch', 'Reminders'),
          allOf(containsPair('on', false), containsPair('dark', true)));
    });

    testWidgets('is not switched back while and after saving', (tester) async {
      await pumpSwitch(tester, () async {
        await Future<void>.delayed(const Duration(seconds: 1));
        return true;
      });
      phone.use('switch', event: true);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(phone.updates.map((state) => state['on']), isNot(contains(false)));
    });

    testWidgets('goes back when it could not be saved', (tester) async {
      await pumpSwitch(tester, () async => false);
      phone.use('switch', event: true);
      await tester.pumpAndSettle();
      expect(phone.updates.single, containsPair('on', false));
    });
  });

  testWidgets('a control hears of changes made before it was there',
      (tester) async {
    var label = 'Old';
    late StateSetter change;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: Center(
        child: StatefulBuilder(builder: (context, setState) {
          change = setState;
          return NativeButton.symbol('plus', label: label, onPressed: () {});
        }),
      ),
    ));
    change(() => label = 'New');
    await tester.pump();
    await tester.pumpAndSettle();
    expect(phone.state('button')['label'], 'New');
  });

  testWidgets('a button takes taps while the page it opened is still there',
      (tester) async {
    var taps = 0;
    await pump(
      tester,
      (_) => NativeButton.text(label: 'Open', onPressed: () => taps++),
    );
    phone
      ..use('button', label: 'Open')
      ..use('button', label: 'Open');
    await tester.pumpAndSettle();
    expect(taps, 2);
    expect(phone.updates, isEmpty);
    expect(tester.getSize(find.byType(NativeButton)).height, 44);
  });

  group('a question', () {
    bool? answer;
    Future<void> ask(WidgetTester tester, TargetPlatform platform) async {
      answer = null;
      await pump(
        tester,
        platform: platform,
        (context) => TextButton(
          onPressed: () async =>
              answer = await confirm(context, title: 'Really?'),
          child: const Text('Ask'),
        ),
      );
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
    }

    for (final yes in [true, false]) {
      testWidgets('comes from iOS on iPhones, answer $yes', (tester) async {
        phone.answer = yes ? FakeIPhone.agree : FakeIPhone.cancel;
        await ask(tester, TargetPlatform.iOS);
        expect(answer, yes);
        expect(find.byType(AlertDialog), findsNothing);
        final alert = phone.asked.single.arguments as Map;
        expect(alert['title'], 'Really?');
        expect(alert['buttons'], [
          {'title': loc.cancel, 'style': 'cancel'},
          {'title': loc.confirm, 'style': 'destructive'},
        ]);
      });

      testWidgets('is a dialog on Android, answer $yes', (tester) async {
        await ask(tester, TargetPlatform.android);
        expect(find.text('Really?'), findsOneWidget);
        await tester.tap(find.text(yes ? loc.confirm : loc.cancel));
        await tester.pumpAndSettle();
        expect(answer, yes);
        expect(phone.asked, isEmpty);
      });
    }
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('the email for a new password, on $platform', (tester) async {
      String? email;
      await pump(
        tester,
        platform: platform,
        (context) => TextButton(
          onPressed: () async => email = await askForEmail(context,
              title: 'Forgot', message: 'Your email', action: 'Send'),
          child: const Text('Ask'),
        ),
      );
      phone.answer = (_) => {'button': 1, 'text': 'ann@example.com'};
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      if (platform == TargetPlatform.android) {
        await tester.enterText(find.byType(TextField), 'ann@example.com');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      }
      expect(email, 'ann@example.com');
    });
  }

  group('a choice', () {
    late List<int> picked;
    Future<void> open(WidgetTester tester, TargetPlatform platform) async {
      picked = [];
      await pump(
        tester,
        platform: platform,
        (_) => Builder(
          builder: (context) => TextButton(
            onPressed: () => pickOne<int>(
              context,
              title: 'Number',
              choices: const [
                (value: 10, label: 'Ten', hint: null),
                (value: 20, label: 'Twenty', hint: 'More'),
              ],
              chosen: 20,
              onChosen: picked.add,
            ),
            child: const Text('Pick'),
          ),
        ),
      );
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
    }

    testWidgets('is a menu next to the row on iPhones', (tester) async {
      phone.answer = (_) => 0;
      await open(tester, TargetPlatform.iOS);
      expect(picked, [10]);
      expect(find.byType(AlertDialog), findsNothing);
      final menu = phone.asked.single.arguments as Map;
      expect(menu['chosen'], 1);
      expect(menu['options'], [
        {'title': 'Ten', 'hint': null},
        {'title': 'Twenty', 'hint': 'More'},
      ]);
      final row = tester.getRect(find.byType(TextButton));
      expect(menu['place'], [row.left, row.top, row.width, row.height]);
    });

    testWidgets('stays the same when the menu is closed', (tester) async {
      phone.answer = (_) => null;
      await open(tester, TargetPlatform.iOS);
      expect(picked, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('is a dialog without the menu, on $platform', (tester) async {
        await open(tester, platform);
        expect(picked, isEmpty);
        await tester.tap(find.text('Ten'));
        await tester.pump();
        expect(picked, isEmpty);
        await tester.tap(find.text(loc.confirm));
        await tester.pumpAndSettle();
        expect(picked, [10]);
        expect(find.byType(AlertDialog), findsNothing);
      });
    }
  });
}
