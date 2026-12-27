@TestOn('vm')
library;

import 'dart:async';

import 'package:chores/data/session.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/user_auth/widgets/auth_button.dart';
import 'package:chores/user_auth/wrapper.dart';
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/dashboard_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'provider.dart';
import 'server.dart';

// Signing in with a provider. See data_test.dart for how to run it.

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  late TestServer server;
  late TestProvider provider;
  setUpAll(() async {
    server = await TestServer.start();
    provider = await TestProvider.start(server);
  });
  tearDownAll(() async {
    await provider.stop();
    await server.stop();
  });
  setUp(() async {
    Session.answer = null;
    final sub = unique('person').replaceAll(' ', '');
    provider.person = {
      'sub': sub,
      'email': '$sub@example.com',
      'email_verified': true,
      'name': 'Pat',
    };
    await provider.offer(server, ['oidc']);
    await server.newDevice();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Wrapper(),
    ));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  /// Every message shown, in order.
  List<String> messages(WidgetTester tester) {
    const channel = MethodChannel('PonnamKarthik/fluttertoast');
    final shown = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'showToast') {
        shown.add((call.arguments as Map)['msg'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return shown;
  }

  Future<void> press(WidgetTester tester, String name) async {
    await waitFor(tester, find.byTooltip(name));
    await tester.ensureVisible(find.byTooltip(name));
    await tester.tap(find.byTooltip(name));
    await tester.pump();
  }

  testWidgets('sign up on a phone, from the page for new accounts',
      (tester) async {
    useBrowser(tester, follow);
    await pumpApp(tester);
    await waitFor(tester, find.byType(AuthButton));
    await tester.ensureVisible(find.text(loc.signup_b));
    await tester.tap(find.text(loc.signup_b));
    await waitFor(tester, find.byType(SignUpPage));
    await press(tester, 'House login');

    await waitFor(tester, find.byType(WGSelection));
    expect(Session.current!.name, 'Pat');
    // Nothing may be left above the root route, visible or not.
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
    // Only Google and GitHub are known to understand it.
    expect(provider.asked, isNot(contains('prompt')));
  });

  testWidgets('sign in to an account that lives somewhere', (tester) async {
    final ann = await server.other('Ann');
    final wg = await ann.create(unique('Flat'), const [
      {
        'name': 'Kitchen',
        'tasks': [
          {'name': 'Dishes'},
        ]
      },
    ]);
    provider.person!['email'] = ann.email;
    useBrowser(tester, follow);
    await pumpApp(tester);
    await press(tester, 'House login');
    await waitFor(tester, find.byType(DashboardView));
    expect(Session.current, (id: ann.id, name: 'Ann', wgId: wg));
  });

  testWidgets('coming back without signing in is not an error',
      (tester) async {
    final shown = messages(tester);
    await pumpApp(tester);
    for (final (cancel, browser) in [
      ('at the provider', follow),
      (
        'by closing the browser',
        (Uri _) async => throw PlatformException(code: 'CANCELED')
      ),
    ]) {
      provider.person = null;
      var opened = false;
      useBrowser(tester, (url) {
        opened = true;
        return browser(url);
      });
      await press(tester, 'House login');
      await until(() => opened, 'the browser');
      await waitFor(tester, find.byType(CircularProgressIndicator), gone: true);
      expect(find.byType(LoginPage), findsOneWidget, reason: cancel);
      expect(Session.current, isNull);
    }
    expect(shown, isEmpty);
  });

  testWidgets('says so when it does not work', (tester) async {
    final shown = messages(tester);
    useBrowser(
        tester,
        (url) async => (await follow(url)).replace(queryParameters: {
              'state': url.queryParameters['state'],
              'code': 'wrong',
            }));
    await pumpApp(tester);
    await press(tester, 'House login');
    await until(() => shown.isNotEmpty, 'the message');
    // Not the one about a wrong password: there was none.
    expect(shown, [loc.something_wrong]);
    expect(Session.current, isNull);
  });

  group('on the web', () {
    /// Presses the button and leaves the page. Returns the address the app is
    /// opened with afterwards.
    Future<Uri> leave(WidgetTester tester) async {
      final left = Completer<Uri>();
      useBrowser(tester, (url) {
        // What a browser would have asked for; a phone is all we have here.
        left.complete(url.replace(queryParameters: {
          ...url.queryParameters,
          'state': url.queryParameters['state']!.replaceFirst('app-', 'web-'),
        }));
        return Completer<Uri>().future;
      });
      await pumpApp(tester);
      await press(tester, 'House login');
      await until(() => left.isCompleted, 'leaving the page');
      final answer = await follow(await left.future);
      expect(answer.origin, server.url);
      await tester.pumpWidget(const SizedBox());
      await server.openApp();
      return answer.replace(queryParameters: {
        ...answer.queryParameters,
        'state': answer.queryParameters['state']!.replaceFirst('web-', 'app-'),
      });
    }

    testWidgets('the page opened with the answer signs in', (tester) async {
      Session.answer = await leave(tester);
      await pumpApp(tester);
      await waitFor(tester, find.byType(WGSelection));
      expect(Session.current!.name, 'Pat');
      expect(Session.answer, isNull);
    });

    testWidgets('an answer nobody here asked for is refused', (tester) async {
      final shown = messages(tester);
      final answer = await leave(tester);
      // The same link, opened on somebody else's device.
      await server.newDevice();
      Session.answer = answer;
      await pumpApp(tester);
      await until(() => shown.isNotEmpty, 'the message');
      expect(shown, [loc.something_wrong]);
      expect(Session.current, isNull);
    });

    testWidgets('so is one to an older attempt', (tester) async {
      final shown = messages(tester);
      final old = await leave(tester);
      await leave(tester);
      Session.answer = old;
      await pumpApp(tester);
      await until(() => shown.isNotEmpty, 'the message');
      expect(Session.current, isNull);
    });
  });

  testWidgets('shows what the server offers, also once it is back',
      (tester) async {
    await provider.offer(server, []);
    await server.outage(() async {
      await pumpApp(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LoginPage), findsOneWidget);
    });
    await provider.offer(server, ['google', 'github', 'oidc']);
    await waitFor(tester, find.byTooltip('Google'));
    expect([
      for (final b in tester.widgetList<AuthButton>(find.byType(AuthButton)))
        b.name
    ], [
      'Google',
      'GitHub',
      'House login'
    ]);
    expect(find.text(loc.or), findsOneWidget);
  });

  testWidgets('Google and GitHub ask which account to use', (tester) async {
    await provider.offer(server, ['google', 'github']);
    for (final id in ['google', 'github']) {
      Uri? opened;
      useBrowser(tester, (url) async {
        opened = url;
        throw PlatformException(code: 'CANCELED');
      });
      await expectLater(Session.signInWith(id), throwsA(anything));
      expect(opened!.queryParameters, containsPair('prompt', 'select_account'));
      expect(opened!.queryParameters,
          containsPair('redirect_uri', '${server.url}/api/chores/signed-in'));
    }
  });
}
