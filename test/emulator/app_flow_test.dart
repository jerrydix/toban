@TestOn('browser')
library;

import 'package:chores/data/user_repository.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/member_manager.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/user_auth/wrapper.dart';
import 'package:chores/views/settings.dart' show Settings;
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/dashboard_view.dart';
import 'package:chores/widgets/navigation_bar.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week_of_year/date_week_extensions.dart';

import 'emulators.dart';

// See wg_repository_test.dart for how to run these.

/// Lets the emulator answer and the UI rebuild until [finder] matches.
Future<void> waitFor(WidgetTester tester, Finder finder,
    {bool gone = false}) async {
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty == gone) {
      // Let it finish animating in, or a tap right after this misses it.
      await tester.pump(const Duration(milliseconds: 500));
      return;
    }
  }
  fail('Timed out waiting for $finder${gone ? ' to go away' : ''}');
}

void main() {
  final loc = AppLocalizationsEn();
  setUpAll(connectToEmulators);
  setUp(() => MemberManager.instance.reset());

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Wrapper(),
      ));

  /// Nothing may be left above the root route, visible or not.
  void expectOnRoot(WidgetTester tester) {
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  }

  testWidgets('sign up with the Enter key', (tester) async {
    // The test font is about twice as wide as real text.
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() => FirebaseAuth.instance.signOut());
    await pumpApp(tester);
    await waitFor(tester, find.byType(LoginPage));
    await tester.ensureVisible(find.text(loc.signup_b));
    await tester.tap(find.text(loc.signup_b));
    await waitFor(tester, find.byType(SignUpPage));

    final fields = find.descendant(
        of: find.byType(SignUpPage), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), 'Chosen Name');
    await tester.enterText(fields.at(1), ' ${unique('local')}@example.com ');
    await tester.enterText(fields.at(2), 'emulator-only');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    // Two would mean that the login page underneath reacted as well.
    expect(find.byType(CircularProgressIndicator, skipOffstage: false),
        findsOneWidget);

    await waitFor(tester, find.byType(FloatingActionButton));
    expectOnRoot(tester);
    // The name housemates will see, not the start of the email address.
    expect(tester.widget<WGSelection>(find.byType(WGSelection)).username,
        'Chosen Name');
  });

  testWidgets('create a WG, then leave it', (tester) async {
    final user = (await tester.runAsync(() => newUser('Ann')))!;
    await pumpApp(tester);
    await waitFor(tester, find.byType(FloatingActionButton));

    await tester.tap(find.byType(FloatingActionButton));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.enterText(find.byType(TextField), unique('Flat'));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.byType(DashboardView));
    await waitFor(tester, find.byType(AlertDialog), gone: true);
    expectOnRoot(tester);
    expect(find.text(loc.garbage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.settings));
    await waitFor(tester, find.text(loc.leave_wg));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(loc.leave_wg));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.byType(WGSelection));
    await waitFor(tester, find.byType(Settings), gone: true);
    expect(find.byType(AlertDialog), findsNothing);
    expectOnRoot(tester);
    expect(await tester.runAsync(() => UserRepository.fetchWgId(user.uid)),
        isNull);
  });

  testWidgets('a taken name is reported and the dialog stays', (tester) async {
    final name = unique('Flat');
    await tester.runAsync(() async {
      final other = await newUser('Other');
      await WgRepository.create(
          name: name,
          uid: other.uid,
          username: 'Other',
          week: DateTime.now().weekOfYear,
          rolesConfig: const []);
      await newUser('Ann');
    });
    await pumpApp(tester);
    await waitFor(tester, find.byType(FloatingActionButton));
    await tester.tap(find.byType(FloatingActionButton));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.text(loc.wg_exists));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('join from the list, tick chores, see the overview',
      (tester) async {
    final name = unique('Flat');
    late final String wg;
    await tester.runAsync(() async {
      final other = await newUser('Other');
      wg = (await WgRepository.create(
        name: name,
        uid: other.uid,
        username: 'Other',
        week: DateTime.now().weekOfYear,
        rolesConfig: const [
          {
            'name': 'R1',
            'tasks': [
              {'name': 'same'},
            ]
          },
          {
            'name': 'R2',
            'tasks': [
              {'name': 'same'},
            ]
          },
        ],
      ))!;
      await newUser('Ann');
    });
    await pumpApp(tester);
    await waitFor(tester, find.byType(FloatingActionButton));
    final tile = find.ancestor(of: find.text(name), matching: find.byType(ListTile));
    await tester.scrollUntilVisible(tile, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(
        find.descendant(of: tile, matching: find.byType(ElevatedButton)));
    await waitFor(tester, find.byType(DashboardView));
    expectOnRoot(tester);

    // A housemate ticks their chore while this device still shows it open.
    final mine = MemberManager.instance.primaryRoles.single;
    final theirs = MemberManager.instance.otherRoles.single.single;
    await tester.runAsync(() => WgRepository.setTicks(wg, {
          theirs: {'same': true}
        }));
    await tester.tap(find.widgetWithText(CheckboxListTile, 'same'));
    await tester.pump();
    expect(tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, loc.finAllTasks)).value, isTrue);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    final stored = await tester.runAsync(
        () => FirebaseFirestore.instance.doc('wgs/$wg').get());
    expect(stored!.data()!['tasks'], {
      mine: {'same': true},
      theirs: {'same': true},
    });

    // Refreshing picks the housemate's tick up, on the ring as well.
    expect(find.text('0/1'), findsOneWidget);
    await tester.runAsync(() => MemberManager.instance.reload());
    await waitFor(tester, find.text('1/1'));

    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await waitFor(tester, find.text('Other').last);
    expect(find.byType(NavBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
