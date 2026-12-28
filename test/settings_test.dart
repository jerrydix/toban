import 'dart:async';

import 'package:chores/data/userprefs.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/views/settings.dart';
import 'package:chores/widgets/native_switch.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  // The native views an iPhone would create, by their id.
  final created = <int, Map>{};
  setUp(() {
    created.clear();
    messenger.setMockMethodCallHandler(SystemChannels.platform_views,
        (call) async {
      if (call.method != 'create') return null;
      final args = call.arguments as Map;
      created[args['id'] as int] = const StandardMessageCodec()
          .decodeMessage(ByteData.sublistView(args['params'] as Uint8List)) as Map;
      return null;
    });
  });
  tearDown(() =>
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null));

  group('the native switch', () {
    late List<Map> shown;
    late MethodChannel channel;

    /// Shows a switch that is off and waits for [save] when it is used.
    Future<void> pumpSwitch(WidgetTester tester, Future<bool> Function() save,
        {Brightness brightness = Brightness.light}) async {
      shown = [];
      var value = false;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: StatefulBuilder(
          builder: (context, setState) => NativeSwitch(
            value: value,
            label: 'Reminders',
            onChanged: (on) async {
              if (await save()) setState(() => value = on);
            },
          ),
        ),
      ));
      await tester.pump();
      channel = MethodChannel('toban/switch/${created.keys.single}');
      messenger.setMockMethodCallHandler(channel, (call) async {
        shown.add(call.arguments as Map);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    Future<void> use(WidgetTester tester, bool on) async {
      unawaited(messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall('changed', on)),
          (_) {}));
      await tester.pumpAndSettle();
    }

    testWidgets('starts out with what is saved', (tester) async {
      await pumpSwitch(tester, () async => true, brightness: Brightness.dark);
      expect(created.values.single,
          allOf(containsPair('on', false), containsPair('dark', true),
              containsPair('label', 'Reminders')));
    });

    testWidgets('is left alone after a change that was saved', (tester) async {
      await pumpSwitch(tester, () async => true);
      await use(tester, true);
      expect(shown, isEmpty);
    });

    testWidgets('goes back after a change that was not', (tester) async {
      await pumpSwitch(tester, () async => false);
      await use(tester, true);
      expect(shown.single, containsPair('on', false));
    });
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
      expect(find.byType(NativeSwitch), findsNWidgets(2));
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
