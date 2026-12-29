@TestOn('vm')
library;

import 'package:chores/data/session.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/member_manager.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/views/invite_dialog.dart';
import 'package:chores/views/role_task_settings.dart';
import 'package:chores/views/settings.dart' show Settings;
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/adaptive.dart';
import 'package:chores/widgets/checklist.dart';
import 'package:chores/widgets/dashboard_view.dart';
import 'package:chores/widgets/load_failed.dart';
import 'package:chores/widgets/navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server.dart';

// Uses the app the way a person would. See data_test.dart for how to run it.

const roles = [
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
];

void main() {
  // Real time and real requests instead of simulated ones.
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  late TestServer server;
  setUpAll(() async => server = await TestServer.start());
  tearDownAll(() => server.stop());
  setUp(() => server.newDevice());

  Future<void> pumpApp(WidgetTester tester) async {
    // The test font is about twice as wide as real text.
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(wholeApp());
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  /// Nothing may be left above the root route, visible or not.
  void expectOnRoot(WidgetTester tester) {
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  }

  testWidgets('sign up with the Enter key', (tester) async {
    await pumpApp(tester);
    await waitFor(tester, find.byType(LoginPage));
    await tester.ensureVisible(find.text(loc.signup_b));
    await tester.tap(find.text(loc.signup_b));
    await waitFor(tester, find.byType(SignUpPage));

    final fields = find.descendant(
        of: find.byType(SignUpPage), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), 'Chosen Name');
    await tester.enterText(fields.at(1), ' chosen@example.com ');
    await tester.enterText(fields.at(2), password);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    // Two would mean that the login page underneath reacted as well.
    expect(find.byType(CircularProgressIndicator, skipOffstage: false),
        findsOneWidget);

    await waitFor(tester, find.text(loc.new_wg));
    expectOnRoot(tester);
    // The name housemates will see, not the start of the email address.
    expect(Session.current!.name, 'Chosen Name');
  });

  testWidgets('a wrong password says so until it is right', (tester) async {
    final ann = await server.other('Ann');
    await pumpApp(tester);
    await waitFor(tester, find.byType(LoginPage));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), ann.email);
    await tester.enterText(fields.at(1), 'not $password');
    await tester.tap(find.widgetWithText(MainButton, loc.login_b));
    final message = find.widgetWithText(SnackBar, loc.wrong_login);
    await waitFor(tester, message);
    expect(find.byType(LoginPage), findsOneWidget);

    await tester.enterText(fields.at(1), password);
    await tester.tap(find.widgetWithText(MainButton, loc.login_b));
    await waitFor(tester, find.byType(WGSelection));
    // Long before it would have gone away by itself.
    expect(message, findsNothing);
  });

  testWidgets('sign out, then in again with the form', (tester) async {
    final ann = await server.other('Ann');
    final wg = await ann.create(unique('Flat'), roles);
    await server.signUp('Bob');
    // Somebody else's computer should not keep the housemates' names.
    final bobs = (await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles));
    final bob = Session.current!.id;
    await WgRepository.fetch(bobs);
    expect(await WgRepository.remembered(bob, bobs), isNotNull);
    await pumpApp(tester);
    await waitFor(tester, find.byType(DashboardView));
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.tap(find.text(loc.logout));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.byType(LoginPage));
    expectOnRoot(tester);
    expect(await WgRepository.remembered(bob, bobs), isNull);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), ann.email);
    await tester.enterText(fields.at(1), password);
    await tester.tap(find.text(loc.login_b));
    await waitFor(tester, find.byType(DashboardView));
    expectOnRoot(tester);
    expect(MemberManager.instance.currentWgID, wg);
  });

  testWidgets('create a WG, then leave it', (tester) async {
    await server.signUp('Ann');
    await pumpApp(tester);
    await waitFor(tester, find.text(loc.new_wg));

    await tester.tap(find.text(loc.new_wg));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        unique('Flat'));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.byType(DashboardView));
    await waitFor(tester, find.byType(AlertDialog), gone: true);
    expectOnRoot(tester);
    expect(find.text(loc.garbage), findsOneWidget);

    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.text(loc.leave_wg));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(loc.leave_wg));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.byType(WGSelection));
    await waitFor(tester, find.byType(Settings), gone: true);
    expect(find.byType(AlertDialog), findsNothing);
    expectOnRoot(tester);
  });

  testWidgets('a code that does not work says why', (tester) async {
    final other = await server.other('Other');
    await other.create(unique('Flat'), const []);
    final code = await other.invite();
    for (final name in ['A', 'B', 'C']) {
      await (await server.other(name)).joinWith(code);
    }
    await server.signUp('Ann');
    await pumpApp(tester);
    await waitFor(tester, find.byType(WGSelection));

    Future<void> tryCode(String text, String answer) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.widgetWithText(MainButton, loc.join));
      await waitFor(tester, find.widgetWithText(SnackBar, answer));
      expect(find.byType(AlertDialog), findsNothing);
    }

    await tryCode('not a code', loc.invite_invalid);
    await tryCode(code, loc.wg_full);
    await server.outage(() => tryCode(code, loc.no_connection));
    expect(Session.current!.wgId, isNull);
  });

  testWidgets('invite a housemate, who then replaces the button',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await server.signUp('Ann');
    await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles);
    await pumpApp(tester);
    await waitFor(tester, find.text(loc.invite));
    await tester.tap(find.text(loc.invite));
    await waitFor(tester, find.byType(InviteDialog));
    final first = (await WgRepository.invite()).code;
    expect(find.text(readableCode(first)), findsOneWidget);

    await tester.tap(find.text(loc.invite_new));
    await waitFor(tester, find.text(loc.invite_new_t));
    await tester.tap(find.widgetWithText(TextButton, loc.invite_new).last);
    await waitFor(tester, find.text(readableCode(first)), gone: true);
    final second = (await WgRepository.invite()).code;
    expect(find.text(readableCode(second)), findsOneWidget);
    await tester.tap(find.text(loc.done));
    await waitFor(tester, find.byType(InviteDialog), gone: true);

    final bob = await server.other('Bob');
    await bob.joinWith(second);
    await waitFor(tester, find.text('Bob'));
    expect(find.text(loc.invite), findsNothing);
    // Away, but still living there.
    final record = await server.admin
        .collection('members')
        .getFirstListItem('user = "${bob.id}"');
    await server.admin
        .collection('members')
        .update(record.id, body: {'active': false});
    await waitFor(tester, find.text('Bob'), gone: true);
    expect(find.text(loc.invite), findsNothing);

    // Still in the settings, for the next one.
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.scrollUntilVisible(find.text(loc.invite), 200,
        scrollable: find.descendant(
            of: find.byType(Settings), matching: find.byType(Scrollable)).first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(loc.invite));
    await waitFor(tester, find.byType(InviteDialog));
    expect(find.text(readableCode(second)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('join with a code, tick chores, see the overview',
      (tester) async {
    final name = unique('Flat');
    final other = await server.other('Other');
    final wg = await other.create(name, roles);
    final code = await other.invite();
    await server.signUp('Ann');
    await pumpApp(tester);
    await waitFor(tester, find.byType(WGSelection));
    // The WG is nowhere to be seen for somebody without a code.
    expect(find.textContaining(name), findsNothing);
    await tester.enterText(
        find.byType(TextField), readableCode(code).toLowerCase());
    final join = find.widgetWithText(MainButton, loc.join);
    await tester.tap(join);
    await waitFor(tester, find.text(loc.join_t(name)));
    await tester.tap(find.text(loc.cancel));
    await waitFor(tester, find.byType(AlertDialog), gone: true);
    expect(Session.current!.wgId, isNull);

    await tester.tap(join);
    await waitFor(tester, find.text(loc.join_t(name)));
    await tester.tap(find.widgetWithText(TextButton, loc.join));
    await waitFor(tester, find.byType(DashboardView));
    expectOnRoot(tester);

    final mine = MemberManager.instance.primaryRoles.single;
    final theirs = MemberManager.instance.otherRoles.single.single;
    await tester.tap(find.widgetWithText(CheckboxListTile, 'same'));
    await tester.pump();
    expect(
        tester
            .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, loc.finAllTasks))
            .value,
        isTrue);
    await tester.pump(const Duration(milliseconds: 300));
    expect((await server.plan(wg)).data['ticks'], {
      mine: {'same': true},
      theirs: {'same': false},
    });

    // A housemate's tick shows up by itself, on the ring as well.
    expect(find.text('0/1'), findsOneWidget);
    await other.call('ticks', {
      'ticks': {
        theirs: {'same': true}
      }
    });
    await waitFor(tester, find.text('1/1'));

    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await waitFor(tester, find.text('Other').last);
    expect(find.byType(NavBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page of a housemate follows along until they move out',
      (tester) async {
    final other = await server.other('Other');
    await other.create(unique('Flat'), roles);
    await server.signUp('Ann');
    await WgRepository.join(await other.invite());
    await pumpApp(tester);
    await waitFor(tester, find.text('Other'));
    final theirs = MemberManager.instance.otherRoles.single.single;
    await tester.tap(find.text('Other'));
    await waitFor(tester, find.byType(ChecklistPage));
    expect(find.byIcon(Icons.check_box_rounded), findsNothing);

    await other.call('ticks', {
      'ticks': {
        theirs: {'same': true}
      }
    });
    await waitFor(tester, find.byIcon(Icons.check_box_rounded));

    await other.call('leave');
    await until(
        () => MemberManager.instance.memberCount == 1, 'them to be gone');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChecklistPage), findsOneWidget);
    await tester.pageBack();
    await waitFor(tester, find.byType(ChecklistPage), gone: true);
    expect(find.text('Other'), findsNothing);
    // All the work is Ann's now.
    expect(find.widgetWithText(CheckboxListTile, 'same'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the settings show what a housemate has chosen', (tester) async {
    final other = await server.other('Other');
    final wg = await other.create(unique('Flat'), roles);
    await server.signUp('Ann');
    await WgRepository.join(await other.invite());
    await pumpApp(tester);
    await waitFor(tester, find.byType(DashboardView));
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.scrollUntilVisible(find.text(loc.algo_rotating), 200,
        scrollable: find.descendant(
            of: find.byType(Settings), matching: find.byType(Scrollable)).first);
    await other.client
        .collection('wg_plans')
        .update((await server.plan(wg)).id, body: {'algorithm': 'fixed'});
    await waitFor(tester, find.text(loc.algo_fixed));
    expect(find.text(loc.algo_rotating), findsNothing);
  });

  testWidgets('a tick that cannot be saved is undone with a message',
      (tester) async {
    await server.signUp('Ann');
    await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles.sublist(0, 1));
    await pumpApp(tester);
    await waitFor(tester, find.byType(DashboardView));
    bool ticked(String text) => tester
        .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, text))
        .value!;

    await server.outage(() async {
      for (final text in ['same', loc.finAllTasks]) {
        await tester.tap(find.widgetWithText(CheckboxListTile, text));
        await waitFor(tester, find.text(loc.not_saved));
        expect(ticked('same'), isFalse, reason: text);
        expect(ticked(loc.finAllTasks), isFalse, reason: text);
      }
    });
    await tester.tap(find.widgetWithText(CheckboxListTile, loc.finAllTasks));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ticked('same'), isTrue);
    expect(MemberManager.instance.tasks['R1'], {'same': true});
  });

  testWidgets('a WG that was never loaded says so, and recovers',
      (tester) async {
    await server.signUp('Ann');
    await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles);
    await server.outage(() async {
      await pumpApp(tester);
      await waitFor(tester, find.text(loc.no_connection));
      expect(find.byType(NavBar), findsOneWidget);
      // Without an error the pages show that they are loading.
      final manager = MemberManager.instance;
      final failed = <bool>[];
      void look() => failed.add(manager.loadError != null);
      manager.addListener(look);
      await tester.tap(find.byIcon(Icons.refresh));
      await until(() => failed.length == 2, 'the second attempt');
      manager.removeListener(look);
      expect(failed, [false, true]);
      await waitFor(tester, find.text(loc.no_connection));
      await tester.tap(find.byIcon(Icons.calendar_month_outlined));
      await waitFor(tester, find.text(loc.no_connection));
    });
    await waitFor(tester, find.byType(LoadFailed), gone: true);
    expect(MemberManager.instance.memberCount, 1);
    await tester.tap(find.byIcon(Icons.dashboard_outlined));
    await waitFor(tester, find.byType(DashboardView));
    expect(find.byType(LoadFailed, skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('joining and leaving on another device changes the page',
      (tester) async {
    final other = await server.other('Other');
    await other.create(unique('Flat'), roles);
    final me = await server.signUp('Ann');
    final phone = Other(
        await server.admin.collection('users').impersonate(me.id, 60), me.id, '');
    await pumpApp(tester);
    await waitFor(tester, find.byType(WGSelection));
    await tester.pump(const Duration(milliseconds: 300));
    await phone.joinWith(await other.invite());
    await waitFor(tester, find.byType(DashboardView));
    await phone.call('leave');
    await waitFor(tester, find.byType(WGSelection));
    expectOnRoot(tester);
    expect(tester.takeException(), isNull);
  });

  group('role editor', () {
    late String wg;
    Future<List<String>> stored() async => [
          for (final role in (await server.plan(wg)).data['roles'] as List)
            role['name'] as String
        ];

    Future<void> openEditor(WidgetTester tester, {bool wait = true}) async {
      await server.signUp('Ann');
      wg = (await WgRepository.create(
          name: unique('Flat'), week: thisWeek, roles: roles));
      MemberManager.instance.useWg(wg);
      await tester.pumpWidget(const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: RoleTaskSettings()),
      ));
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      if (wait) await waitFor(tester, find.text('R1'));
    }

    Future<void> deleteFirstRole(WidgetTester tester) async {
      await tester.tap(find.byTooltip(loc.delete_role).first);
      await waitFor(tester, find.byType(AlertDialog));
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(TextButton).last));
      await waitFor(tester, find.text('R1'), gone: true);
    }

    testWidgets('has its button in place from the start', (tester) async {
      await openEditor(tester, wait: false);
      final button = find.byIcon(Icons.menu);
      final places = <Offset>[];
      for (var i = 0; i < 200 && places.length < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (button.evaluate().isNotEmpty) places.add(tester.getCenter(button));
      }
      expect(places, hasLength(30));
      expect(places.toSet(), hasLength(1));
    });

    testWidgets('can show its last row next to the button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 300));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await openEditor(tester);
      await tester.drag(
          find.byType(ReorderableListView).first, const Offset(0, -2000));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getBottomLeft(find.text('same').last).dy,
          lessThan(tester.getTopLeft(find.byIcon(Icons.menu)).dy - 16));
    });

    testWidgets('saves what was changed', (tester) async {
      await openEditor(tester);
      await deleteFirstRole(tester);
      await tester.pump(const Duration(milliseconds: 700));
      expect(await stored(), ['R2']);
      expect(MemberManager.instance.tasks.keys, ['R2']);
      expect(find.text(loc.not_saved), findsNothing);
    });

    testWidgets('shows what a housemate changes, but not over an edit',
        (tester) async {
      await openEditor(tester);
      final following = MemberManager.instance.follow();
      addTearDown(following.cancel);
      final other = await server.other('Other');
      await other.joinWith((await WgRepository.invite()).code);
      Future<void> change(List<String> names) => other.call('roles', {
            'roles': [
              for (final name in names) {'name': name, 'tasks': []}
            ]
          });
      await change(['R1', 'Garden']);
      await waitFor(tester, find.text('Garden'));
      expect(find.text('R2'), findsNothing);

      // While something is being typed, the page waits.
      await tester.tap(find.text('R1'));
      await waitFor(tester, find.byType(AlertDialog));
      await tester.enterText(find.byType(TextField), 'Mine');
      await change(['Garden', 'R1', 'Cellar']);
      await until(
          () => MemberManager.instance.tasks.length == 3, 'the third role');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Cellar'), findsNothing);
      expect(find.text('Mine'), findsOneWidget);
      await tester.tap(find.text(loc.cancel));
      await waitFor(tester, find.text('Cellar'));

      // What is edited after that starts from what they have changed.
      await tester.tap(find.text('Garden'));
      await waitFor(tester, find.byType(AlertDialog));
      await tester.enterText(find.byType(TextField), 'Mine');
      await tester.tap(find.text(loc.save));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(await stored(), ['Mine', 'R1', 'Cellar']);
      expect(find.text('Mine'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('does not carry roles over into another WG', (tester) async {
      await openEditor(tester);
      // Moves on another device while this page stays open.
      await WgRepository.leave();
      wg = (await WgRepository.create(
          name: unique('New flat'),
          week: thisWeek,
          roles: const [
            {'name': 'Garden', 'tasks': []}
          ]));
      MemberManager.instance.useWg(wg);
      await deleteFirstRole(tester);
      await tester.pump(const Duration(milliseconds: 700));
      expect(await stored(), ['Garden']);
    });

    testWidgets('says when it could not save, and saves later', (tester) async {
      await openEditor(tester);
      await server.outage(() async {
        await deleteFirstRole(tester);
        await waitFor(tester, find.text(loc.not_saved));
      });
      expect(await stored(), ['R1', 'R2']);
      await tester.tap(find.byTooltip(loc.delete_role).first);
      await waitFor(tester, find.byType(AlertDialog));
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(TextButton).last));
      await waitFor(tester, find.text('R2'), gone: true);
      await tester.pump(const Duration(milliseconds: 700));
      expect(await stored(), isEmpty);
    });
  });

  testWidgets('renaming a chore in the settings keeps its tick',
      (tester) async {
    await server.signUp('Ann');
    final wg = (await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles));
    await WgRepository.setTicks({
      'R1': {'same': true}
    });
    final lists = [
      TaskList(title: 'R1', items: [TaskItem('same', null)]),
    ];
    lists.single
      ..title = 'Kitchen'
      ..items.single.label = 'Dishes'
      ..items.add(TaskItem('New', Icons.kitchen));
    await WgRepository.saveRoles(rolesToSave(lists));
    final plan = await server.plan(wg);
    expect(plan.data['ticks'], {
      'Kitchen': {'Dishes': true, 'New': false}
    });
    expect(plan.data['roles'].single['tasks'][1]['codePoint'],
        Icons.kitchen.codePoint);
  });
}
