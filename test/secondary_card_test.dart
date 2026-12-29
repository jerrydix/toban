import 'dart:ui';

import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/widgets/checklist.dart';
import 'package:chores/widgets/secondary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const inkColor = Color(0xFF123456);

/// Told apart by its colour: the progress ring on the card is a circle too.
final paintsInk = paints
  ..something((method, arguments) =>
      method == #drawCircle &&
      (arguments[2] as Paint).color.withAlpha(255).toARGB32() ==
          inkColor.toARGB32());

void main() {
  final loc = AppLocalizationsEn();

  Future<void> pumpCard(
    WidgetTester tester, {
    List<String> names = const ['Ann'],
    List<String> roles = const [],
    List<ChecklistItem> items = const [],
    bool householdHasChores = true,
  }) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(MaterialApp(
      // The default on Android is a shader, which tests cannot look into.
      theme: ThemeData(
          splashFactory: InkRipple.splashFactory, splashColor: inkColor),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SecondaryCard(
          data: SecondaryCardData(
            titles: names,
            ids: names,
            roles: [for (final _ in names) roles],
            items: [for (final _ in names) items],
            householdHasChores: householdHasChores,
            edgeInsets: [for (final _ in names) const EdgeInsets.all(10)],
            widths: [for (final _ in names) 200],
          ),
        ),
      ),
    ));
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Ann'));
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistPage), findsOneWidget);
  }

  testWidgets('many housemates: a mouse gets to the last one', (tester) async {
    await pumpCard(tester, names: ['Ann', 'Ben', 'Cleo', 'Dan', 'Eve', 'Fay']);
    expect(find.text('Fay').hitTestable(), findsNothing);
    await tester.drag(find.text('Ann'), const Offset(-1200, 0),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fay'));
    await tester.pumpAndSettle();
    expect(find.text(loc.week_off('Fay')), findsOneWidget);
  });

  testWidgets('somebody without a role has the week off', (tester) async {
    await pumpCard(tester);
    await open(tester);
    expect(find.text(loc.week_off('Ann')), findsOneWidget);
    expect(find.text(loc.week_off_desc), findsOneWidget);
  });

  testWidgets('a role without chores is not a week off', (tester) async {
    await pumpCard(tester, roles: ['Kitchen']);
    await open(tester);
    expect(find.text(loc.no_chores_for_role), findsOneWidget);
    expect(find.text(loc.week_off('Ann')), findsNothing);
  });

  testWidgets('nor is a household without any chores', (tester) async {
    await pumpCard(tester, householdHasChores: false);
    await open(tester);
    expect(find.text(loc.no_tasks_yet), findsOneWidget);
    expect(find.text(loc.week_off('Ann')), findsNothing);
  });

  testWidgets('chores are listed as before', (tester) async {
    await pumpCard(tester, roles: [
      'Kitchen'
    ], items: [
      (name: 'Clean stove', icon: Icons.microwave, done: true),
    ]);
    await open(tester);
    expect(find.text('Clean stove'), findsOneWidget);
    expect(find.text('Ann (Kitchen)'), findsOneWidget);
    expect(find.text(loc.week_off('Ann')), findsNothing);
  });

  testWidgets('a quick tap shows ink before the page opens', (tester) async {
    await pumpCard(tester);
    final ink = Material.of(tester.element(find.text('Ann'))) as RenderBox;
    expect(ink, isNot(paintsInk));

    await tester.tap(find.text('Ann'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(ink, paintsInk);
    expect(find.byType(ChecklistPage), findsNothing);

    await tester.pumpAndSettle();
    expect(find.byType(ChecklistPage), findsOneWidget);
  });

  testWidgets('a double tap opens the page once', (tester) async {
    await pumpCard(tester);
    await tester.tap(find.text('Ann'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Ann'));
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistPage), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistPage), findsNothing);
    expect(find.text('Ann'), findsOneWidget);
  });
}
