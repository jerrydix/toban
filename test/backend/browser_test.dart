@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';

import 'package:chores/app_router.dart';
import 'package:chores/data/browser.dart';
import 'package:chores/data/session.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/views/profile.dart';
import 'package:chores/views/role_task_settings.dart';
import 'package:chores/views/settings.dart' show Settings;
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/adaptive.dart';
import 'package:chores/widgets/checklist.dart';
import 'package:chores/widgets/dashboard_view.dart';
import 'package:chores/widgets/navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'provider.dart';
import 'server.dart';

// The address of the web app, and the back and forward buttons. See
// data_test.dart for how to run it.

/// The history of a browser tab, as far as the app gets to see it.
class Browser {
  Browser(this._tester, String address) : _entries = [(address, null)] {
    _tester.platformDispatcher.defaultRouteNameTestValue = address;
    _messenger.setMockMethodCallHandler(SystemChannels.navigation, _hear);
    addTearDown(() {
      _tester.platformDispatcher.clearDefaultRouteNameTestValue();
      _messenger.setMockMethodCallHandler(SystemChannels.navigation, null);
    });
  }

  final WidgetTester _tester;
  final List<(String, Object?)> _entries;
  int _index = 0;

  TestDefaultBinaryMessenger get _messenger =>
      _tester.binding.defaultBinaryMessenger;

  String get address => _entries[_index].$1;

  /// The addresses, with the current one in brackets.
  String get history => [
        for (final (i, (address, _)) in _entries.indexed)
          i == _index ? '[$address]' : address
      ].join(' ');

  Future<Object?> _hear(MethodCall call) async {
    if (call.method != 'routeInformationUpdated') return null;
    final {'uri': String uri, 'state': state, 'replace': bool replace} =
        call.arguments as Map;
    if (!replace) _index++;
    _entries
      ..removeRange(_index, replace ? _index + 1 : _entries.length)
      ..insert(_index, (uri, state));
    return null;
  }

  void back() => _go(-1);
  void forward() => _go(1);

  void _go(int steps) {
    // Like in a browser, this takes a moment.
    Timer(const Duration(milliseconds: 5), () {
      _index += steps;
      final (location, state) = _entries[_index];
      _messenger.handlePlatformMessage(
          SystemChannels.navigation.name,
          SystemChannels.navigation.codec.encodeMethodCall(MethodCall(
              'pushRouteInformation', {'location': location, 'state': state})),
          (_) {});
    });
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  late TestServer server;
  setUpAll(() async => server = await TestServer.start());
  tearDownAll(() => server.stop());
  setUp(() => server.newDevice());

  Future<Browser> open(WidgetTester tester, [String address = '/']) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final browser = Browser(tester, address);
    await tester.pumpWidget(wholeApp(AppRouter(goBack: browser.back)));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    return browser;
  }

  /// Signs in somebody who shares a flat with Ben. Returns Ben.
  Future<Other> moveIn() async {
    final ben = await server.other('Ben');
    await ben.create(unique('Flat'), const [
      {
        'name': 'Kitchen',
        'tasks': [
          {'name': 'Dishes'},
        ]
      },
    ]);
    await server.signUp('Ann');
    await WgRepository.join(await ben.invite());
    return ben;
  }

  Future<void> expectPage(WidgetTester tester, Browser browser, Type page,
      String history) async {
    await waitFor(tester, find.byType(page));
    // A page that is closing is there for a moment longer.
    await tester.pump(const Duration(milliseconds: 100));
    expect(browser.history, history);
    for (final other in [Settings, ProfilePage, RoleTaskSettings, ChecklistPage]) {
      if (other != page) expect(find.byType(other), findsNothing);
    }
  }

  /// Time for the browser and the app to answer each other.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
  }

  int tab(WidgetTester tester) =>
      tester.widget<IndexedStack>(find.byType(IndexedStack).first).index!;

  testWidgets('back and forward go through tabs and pages', (tester) async {
    await moveIn();
    final browser = await open(tester);
    await expectPage(tester, browser, DashboardView, '[/]');
    await tester.tap(find.text(loc.overview));
    await settle(tester);
    expect((tab(tester), browser.history), (1, '/ [/overview]'));
    await tester.tap(find.byTooltip(loc.settings));
    await expectPage(tester, browser, Settings, '/ /overview [/settings]');
    await tester.tap(find.text(Session.current!.email));
    await expectPage(tester, browser, ProfilePage,
        '/ /overview /settings [/settings/profile]');

    browser.back();
    await waitFor(tester, find.byType(ProfilePage), gone: true);
    await expectPage(tester, browser, Settings,
        '/ /overview [/settings] /settings/profile');
    browser.back();
    await waitFor(tester, find.byType(Settings), gone: true);
    expect(browser.address, '/overview');
    expect(tab(tester), 1);
    browser.back();
    await settle(tester);
    expect((tab(tester), browser.address), (0, '/'));

    browser.forward();
    await settle(tester);
    expect((tab(tester), browser.address), (1, '/overview'));
    browser.forward();
    await expectPage(tester, browser, Settings,
        '/ /overview [/settings] /settings/profile');
    browser.forward();
    await expectPage(tester, browser, ProfilePage,
        '/ /overview /settings [/settings/profile]');
  });

  testWidgets('closing a page goes back, instead of on to a new entry',
      (tester) async {
    await moveIn();
    final browser = await open(tester);
    await waitFor(tester, find.byType(DashboardView));
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.scrollUntilVisible(find.text(loc.role_task_settings), 100,
        scrollable: find
            .descendant(
                of: find.byType(Settings), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text(loc.role_task_settings));
    await expectPage(
        tester, browser, RoleTaskSettings, '/ /settings [/settings/roles]');
    await tester.pageBack();
    await waitFor(tester, find.byType(RoleTaskSettings), gone: true);
    await expectPage(tester, browser, Settings, '/ [/settings] /settings/roles');
    await tester.pageBack();
    await waitFor(tester, find.byType(Settings), gone: true);
    await expectPage(
        tester, browser, DashboardView, '[/] /settings /settings/roles');
    browser.forward();
    await expectPage(tester, browser, Settings, '/ [/settings] /settings/roles');
  });

  testWidgets('a flatmate has a page like all others', (tester) async {
    final ben = await moveIn();
    final browser = await open(tester);
    await waitFor(tester, find.text('Ben'));
    await tester.tap(find.text('Ben'));
    await expectPage(
        tester, browser, ChecklistPage, '/ [/flatmates/${ben.id}]');
    browser.back();
    await waitFor(tester, find.byType(ChecklistPage), gone: true);
    expect(browser.history, '[/] /flatmates/${ben.id}');
    browser.forward();
    await expectPage(
        tester, browser, ChecklistPage, '/ [/flatmates/${ben.id}]');
    await tester.pageBack();
    await waitFor(tester, find.byType(ChecklistPage), gone: true);
    expect(browser.history, '[/] /flatmates/${ben.id}');
    // Nothing of it is in the way of opening it once more.
    await tester.tap(find.text('Ben'));
    await expectPage(
        tester, browser, ChecklistPage, '/ [/flatmates/${ben.id}]');
  });

  testWidgets('back closes a dialog first, and then the page', (tester) async {
    await moveIn();
    final browser = await open(tester);
    await waitFor(tester, find.byType(DashboardView));
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.tap(find.text(Session.current!.email));
    await waitFor(tester, find.byType(ProfilePage));
    await tester.tap(find.text(loc.change_pw));
    await waitFor(tester, find.byType(AlertDialog));
    browser.back();
    await waitFor(tester, find.byType(AlertDialog), gone: true);
    await expectPage(
        tester, browser, ProfilePage, '/ /settings [/settings/profile]');
    browser.back();
    await waitFor(tester, find.byType(ProfilePage), gone: true);
    await expectPage(tester, browser, Settings, '/ [/settings] /settings/profile');
  });

  testWidgets('an address opens its page', (tester) async {
    final ben = await moveIn();
    for (final (address, page) in [
      ('/flatmates/${ben.id}', ChecklistPage),
      ('/settings/roles', RoleTaskSettings),
    ]) {
      final browser = await open(tester, address);
      await expectPage(tester, browser, page, '[$address]');
      // There is nothing to go back to in this tab.
      await tester.pageBack();
      await waitFor(tester, find.byType(page), gone: true);
      expect(browser.history,
          page == ChecklistPage ? '[/]' : '[/settings]');
      await tester.pumpWidget(const SizedBox());
    }
    for (final address in ['/none', '/settings/none', '/signup', '/flatmates']) {
      final browser = await open(tester, address);
      await expectPage(tester, browser, DashboardView, '[/]');
      await tester.pumpWidget(const SizedBox());
    }
    final browser = await open(tester, '/overview/');
    await waitFor(tester, find.byType(DashboardView, skipOffstage: false));
    expect((tab(tester), browser.history), (1, '[/overview]'));
  });

  testWidgets('without signing in there is only that', (tester) async {
    final ben = await server.other('Ben');
    await ben.create(unique('Flat'), const []);
    final browser = await open(tester, '/settings/profile');
    await expectPage(tester, browser, LoginPage, '[/]');
    await tester.ensureVisible(find.text(loc.signup_b));
    await tester.tap(find.text(loc.signup_b));
    await expectPage(tester, browser, SignUpPage, '/ [/signup]');
    browser.back();
    await waitFor(tester, find.byType(SignUpPage), gone: true);
    browser.forward();
    await expectPage(tester, browser, SignUpPage, '/ [/signup]');
    await tester.ensureVisible(find.text(loc.login_b));
    await tester.tap(find.text(loc.login_b));
    await waitFor(tester, find.byType(SignUpPage), gone: true);
    expect(browser.history, '[/] /signup');

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), ben.email);
    await tester.enterText(fields.at(1), password);
    await tester.tap(find.widgetWithText(MainButton, loc.login_b));
    await waitFor(tester, find.byType(NavBar));
    // No way back to the form.
    browser.forward();
    await settle(tester);
    expect(find.byType(SignUpPage), findsNothing);
    expect(browser.address, '/');
  });

  testWidgets('the form for a new account has an address', (tester) async {
    final browser = await open(tester, '/signup');
    await expectPage(tester, browser, SignUpPage, '[/signup]');
    await tester.ensureVisible(find.text(loc.login_b));
    await tester.tap(find.text(loc.login_b));
    await waitFor(tester, find.byType(SignUpPage), gone: true);
    expect(browser.history, '[/]');
    await tester.longPress(find.text(loc.login));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signing out leaves nothing open to go back to', (tester) async {
    await moveIn();
    final browser = await open(tester);
    await waitFor(tester, find.byType(DashboardView));
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.tap(find.text(Session.current!.email));
    await waitFor(tester, find.byType(ProfilePage));
    Session.signOut();
    await waitFor(tester, find.byType(LoginPage));
    await waitFor(tester, find.byType(ProfilePage), gone: true);
    expect(browser.address, '/');
    // Neither open nor stuck: every press gets one closer to the first entry.
    for (var i = 0; i < 3 && browser._index > 0; i++) {
      browser.back();
      await settle(tester);
      expect(browser.address, '/');
      expect(find.byType(Settings), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    }
    expect(browser._index, 0);
  });

  testWidgets('leaving the flat on another device closes its pages',
      (tester) async {
    await moveIn();
    final browser = await open(tester);
    await waitFor(tester, find.byType(DashboardView));
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await WgRepository.leave();
    await waitFor(tester, find.byType(WGSelection));
    await waitFor(tester, find.byType(Settings), gone: true);
    expect(browser.address, '/');
    browser.forward();
    await settle(tester);
    expect(find.byType(Settings), findsNothing);
  });

  group('the link of an invite', () {
    late Other ben;
    late String name;
    late String link;
    setUp(() async {
      openedInvite = null;
      ben = await server.other('Ben');
      name = unique('Flat');
      await ben.create(name, const []);
      link = '/join/${await ben.invite()}';
    });

    Future<void> accept(WidgetTester tester) async {
      await waitFor(tester, find.text(loc.join_t(name)));
      await tester.tap(find.widgetWithText(TextButton, loc.join));
      await waitFor(tester, find.byType(DashboardView));
      expect(find.text('Ben'), findsOneWidget);
    }

    testWidgets('asks before it lets somebody move in', (tester) async {
      await server.signUp('Ann');
      final browser = await open(tester, link);
      await accept(tester);
      expect(browser.history, '[/]');
    });

    testWidgets('still works after signing up', (tester) async {
      final browser = await open(tester, link);
      await waitFor(tester, find.text(loc.invited));
      expect(browser.history, '[/]');
      await tester.ensureVisible(find.text(loc.signup_b));
      await tester.tap(find.text(loc.signup_b));
      await waitFor(tester, find.byType(SignUpPage));
      expect(
          find.descendant(
              of: find.byType(SignUpPage), matching: find.text(loc.invited)),
          findsOneWidget);
      await server.signUp('Ann');
      await waitFor(tester, find.text(loc.join_t(name)));
      // The browser goes back to the start, which must not close the question.
      await settle(tester);
      expect(browser.history, '[/] /signup');
      await accept(tester);
    });

    testWidgets('is used once, also if the answer is no', (tester) async {
      await server.signUp('Ann');
      await open(tester, link);
      await waitFor(tester, find.text(loc.join_t(name)));
      await tester.tap(find.text(loc.cancel));
      await waitFor(tester, find.byType(AlertDialog), gone: true);
      expect(Session.current!.wgId, isNull);
      expect(openedInvite, isNull);
      // For somebody who changes their mind after all.
      await tester.tap(find.widgetWithText(MainButton, loc.join));
      await accept(tester);
    });

    testWidgets('changes nothing for somebody who lives elsewhere',
        (tester) async {
      await server.signUp('Ann');
      final wg = await WgRepository.create(
          name: unique('Flat'), week: thisWeek, roles: const []);
      final browser = await open(tester, link);
      await waitFor(tester, find.text(loc.invite_elsewhere));
      expect(browser.history, '[/]');
      expect(Session.current!.wgId, wg);
      expect(openedInvite, isNull);
    });

    testWidgets('can be scanned with the browser of the phone',
        (tester) async {
      await server.signUp('Ann');
      var answer = <String, String>{'error': 'cancelled'};
      String? forgedState;
      useBrowser(tester, (url) async {
        expect('${url.origin}${url.path}', '${server.url}/scan.html');
        final question = jsonDecode(utf8.decode(
            base64Url.decode(base64Url.normalize(url.fragment)))) as Map;
        return Uri.parse('com.jeremydix.chores://signed-in').replace(
            queryParameters: {
              'state': forgedState ?? '${question['state']}',
              ...answer
            });
      });
      await open(tester);
      await waitFor(tester, find.byType(WGSelection));
      final scan = find.text(loc.scan_qr);
      await tester.tap(scan);
      await settle(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);

      answer = {'invite': '${server.url}$link'};
      forgedState = 'app-1-2-3-4';
      await tester.tap(scan);
      await waitFor(tester, find.text(loc.something_wrong));
      expect(find.byType(AlertDialog), findsNothing);

      forgedState = null;
      await tester.tap(scan);
      await accept(tester);
    });
  });
}
