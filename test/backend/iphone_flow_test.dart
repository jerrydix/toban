@TestOn('vm')
library;

import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/member_manager.dart';
import 'package:chores/native/controls.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/wrapper.dart';
import 'package:chores/views/overview.dart';
import 'package:chores/views/role_task_settings.dart';
import 'package:chores/views/settings.dart' show Settings;
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/dashboard_view.dart';
import 'package:chores/widgets/secondary_card.dart';
import 'package:chores/widgets/wg_list_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../iphone.dart';
import 'server.dart';

// The parts of the app that look different on iPhones. See data_test.dart for
// how to run it.

const roles = [
  {
    'name': 'R1',
    'tasks': [
      {'name': 'same'},
    ]
  },
  {'name': 'R2', 'tasks': []},
];

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  late TestServer server;
  late FakeIPhone phone;
  setUpAll(() async => server = await TestServer.start());
  tearDownAll(() => server.stop());
  setUp(() async {
    phone = FakeIPhone();
    await server.newDevice();
  });

  Future<void> pumpApp(WidgetTester tester, {double height = 874}) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const edges = FakeViewPadding(top: 62, bottom: 34);
    tester.view
      ..physicalSize = Size(402, height)
      ..devicePixelRatio = 1
      ..padding = edges
      ..viewPadding = edges;
    addTearDown(tester.view.reset);
    // Tests in real time do not take the size from there.
    await tester.binding.setSurfaceSize(Size(402, height));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: const Wrapper(),
    ));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  /// Waits for a control. They are not there for [waitFor] to find.
  Future<void> waitForControl(WidgetTester tester, String kind,
      [String? label]) async {
    for (var i = 0; i < 100 && !phone.has(kind, label); i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(phone.has(kind, label), isTrue, reason: '$kind $label');
  }

  testWidgets('tabs, settings and logging out', (tester) async {
    final other = await server.other('Other');
    final wg = await other.create(unique('Flat'), roles);
    await server.signUp('Ann');
    await WgRepository.join(wg);
    await pumpApp(tester);
    await waitFor(tester, find.byType(DashboardView));
    await waitForControl(tester, 'tabs');
    expect(phone.state('tabs')['items'], [
      {'title': loc.dashboard, 'symbol': 'checklist'},
      {'title': loc.overview, 'symbol': 'calendar'},
    ]);
    expect(find.byType(NavigationBar), findsNothing);

    // The page goes on below the bar, but what is on it can be moved out.
    const barTop = 874 - 83;
    expect(tester.getBottomLeft(find.byType(DashboardView)).dy, 874);
    await tester.drag(find.byType(DashboardView), const Offset(0, -600));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getBottomLeft(find.byType(SecondaryCard)).dy,
        lessThanOrEqualTo(barTop));

    phone.use('tabs', event: 1);
    await waitFor(tester, find.byType(HomePage));
    await tester.pump(const Duration(milliseconds: 500));
    expect(phone.state('tabs')['chosen'], 1);
    expect(find.byType(DashboardView), findsNothing);

    phone.use('button', label: loc.settings);
    await waitFor(tester, find.byType(Settings));
    await waitForControl(tester, 'button', loc.logout);
    expect(find.byType(BackButton), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(
        tester
            .getCenter(find.descendant(
                of: find.byType(AppBar), matching: find.text(loc.settings)))
            .dx,
        closeTo(201, 1));

    // The menu for the schedule, up to the server and back.
    phone.answer = (_) => 2;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(find.text(loc.algo_settings), 200,
        scrollable: find
            .descendant(
                of: find.byType(Settings), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text(loc.algo_settings));
    await waitFor(tester, find.text(loc.algo_random));
    expect((phone.asked.single.arguments as Map)['options'], hasLength(3));
    phone.asked.clear();

    phone.answer = FakeIPhone.cancel;
    phone.use('button', label: loc.logout);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Settings), findsOneWidget);
    expect(phone.asked.single.method, 'alert');
    phone.answer = FakeIPhone.agree;
    phone.use('button', label: loc.logout);
    await waitFor(tester, find.byType(LoginPage));
    await waitForControl(tester, 'button', loc.login_b);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the glass back button', (tester) async {
    await server.signUp('Ann');
    await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles);
    await pumpApp(tester);
    await waitFor(tester, find.byType(DashboardView));
    await waitForControl(tester, 'button', loc.settings);
    phone.use('button', label: loc.settings);
    await waitForControl(tester, 'button', 'Back');
    await tester.pump(const Duration(milliseconds: 600));
    phone.use('button', label: 'Back');
    await waitFor(tester, find.byType(Settings), gone: true);
    expect(find.byType(DashboardView), findsOneWidget);
  });

  testWidgets('create a WG with the plus button, then leave it',
      (tester) async {
    await server.signUp('Ann');
    await pumpApp(tester);
    await waitForControl(tester, 'button', loc.new_wg);
    expect(find.byType(FloatingActionButton), findsNothing);
    phone.use('button', label: loc.new_wg);
    await waitFor(tester, find.byType(AlertDialog));
    await tester.enterText(find.byType(TextField), unique('Flat'));
    await tester.tap(find.text(loc.confirm));
    await waitFor(tester, find.byType(DashboardView));

    await waitForControl(tester, 'button', loc.settings);
    phone.use('button', label: loc.settings);
    await waitFor(tester, find.text(loc.leave_wg));
    await tester.pump(const Duration(milliseconds: 600));
    phone.answer = FakeIPhone.cancel;
    await tester.tap(find.text(loc.leave_wg));
    await tester.pump(const Duration(milliseconds: 500));
    expect(MemberManager.instance.currentWgID, isNotEmpty);
    phone.answer = FakeIPhone.agree;
    await tester.tap(find.text(loc.leave_wg));
    await waitFor(tester, find.byType(WGSelection));
    await waitFor(tester, find.byType(Settings), gone: true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last WG can be moved out from under the plus button',
      (tester) async {
    for (var i = 0; i < 4; i++) {
      await (await server.other('Other')).create(unique('Flat'), const []);
    }
    await server.signUp('Ann');
    await pumpApp(tester, height: 360);
    await waitFor(tester, find.byType(WGListTile));
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getBottomLeft(find.byType(WGListTile).last).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(NativeButton).last).dy));
  });

  testWidgets('the menu and the question in the role settings',
      (tester) async {
    await server.signUp('Ann');
    final wg = (await WgRepository.create(
        name: unique('Flat'), week: thisWeek, roles: roles))!;
    MemberManager.instance.useWg(wg);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: const RoleTaskSettings(),
    ));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await waitFor(tester, find.text('R1'));
    await waitForControl(tester, 'button', loc.add);
    expect(
        [for (final o in phone.state('button', loc.add)['options']) o['title']],
        [loc.add_role, loc.add_chore]);

    phone.use('button', label: loc.add, event: 0);
    await waitFor(tester, find.byType(AlertDialog));
    expect(find.text(loc.cancel), findsOneWidget);
    await tester.tap(find.text(loc.cancel));
    await waitFor(tester, find.byType(AlertDialog), gone: true);

    phone.answer = FakeIPhone.agree;
    await tester.tap(find.byTooltip(loc.delete_role).first);
    await waitFor(tester, find.text('R1'), gone: true);
    expect((phone.asked.single.arguments as Map)['title'],
        loc.delete_role_t('R1'));
    await tester.pump(const Duration(milliseconds: 700));
    expect([for (final r in (await server.plan(wg)).data['roles']) r['name']],
        ['R2']);
  });
}
