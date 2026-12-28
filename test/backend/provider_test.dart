@TestOn('vm')
library;

import 'dart:async';

import 'package:chores/data/session.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/user_auth/widgets/auth_button.dart';
import 'package:chores/views/profile.dart';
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
    await tester.pumpWidget(wholeApp());
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> pumpProfile(WidgetTester tester) async {
    // High enough for the links, which are at the end of the page.
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ProfilePage(),
    ));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Finder message(String text) => find.widgetWithText(SnackBar, text);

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
    final account = Session.current!;
    expect((account.id, account.name, account.wgId), (ann.id, 'Ann', wg));
  });

  testWidgets('coming back without signing in is not an error',
      (tester) async {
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
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says so when it does not work', (tester) async {
    useBrowser(
        tester,
        (url) async => (await follow(url)).replace(queryParameters: {
              'state': url.queryParameters['state'],
              'code': 'wrong',
            }));
    await pumpApp(tester);
    await press(tester, 'House login');
    // Not the one about a wrong password: there was none.
    await waitFor(tester, message(loc.something_wrong));
    expect(Session.current, isNull);
  });

  group('on the web', () {
    /// Presses the button and leaves the page. Returns the address the app is
    /// opened with afterwards.
    Future<Uri> leave(WidgetTester tester, {bool toLink = false}) async {
      final left = Completer<Uri>();
      useBrowser(tester, (url) {
        // What a browser would have asked for; a phone is all we have here.
        left.complete(url.replace(queryParameters: {
          ...url.queryParameters,
          'state': url.queryParameters['state']!.replaceFirst('app-', 'web-'),
        }));
        return Completer<Uri>().future;
      });
      if (toLink) {
        await pumpProfile(tester);
        await waitFor(tester, find.text(loc.link));
        await tester.tap(find.text(loc.link));
        await tester.pump();
      } else {
        await pumpApp(tester);
        await press(tester, 'House login');
      }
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

    testWidgets('linking goes on where it was started', (tester) async {
      final me = await server.signUp('Ann');
      await WgRepository.create(
          name: unique('Flat'), week: thisWeek, roles: const []);
      Session.answer = await leave(tester, toLink: true);
      await pumpApp(tester);
      await waitFor(tester, find.byType(ProfilePage));
      await waitFor(tester, find.text(loc.unlink));
      expect(Session.current!.id, me.id);
      expect(await Session.linkedProviders(), {'oidc'});
      expect(Session.answer, isNull);
    });

    testWidgets('an answer to somebody signed in is only for their own link',
        (tester) async {
      await server.signUp('Ann');
      final toLink = await leave(tester, toLink: true);
      // Somebody else signs in before the answer arrives.
      Session.signOut();
      await server.signUp('Ben');
      for (final answer in [toLink, Uri.parse('/?state=app-made-up&code=x')]) {
        Session.answer = answer;
        await pumpApp(tester);
        await waitFor(tester, find.byType(WGSelection));
        await until(() => Session.answer == null, 'dropping the answer');
        expect(find.byType(ProfilePage), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      expect(await Session.linkedProviders(), isEmpty);
    });

    testWidgets('an answer nobody here asked for is refused', (tester) async {
      final answer = await leave(tester);
      // The same link, opened on somebody else's device.
      await server.newDevice();
      Session.answer = answer;
      await pumpApp(tester);
      await waitFor(tester, message(loc.something_wrong));
      expect(Session.current, isNull);
    });

    testWidgets('so is one to an older attempt', (tester) async {
      final old = await leave(tester);
      await leave(tester);
      Session.answer = old;
      await pumpApp(tester);
      await waitFor(tester, message(loc.something_wrong));
      expect(Session.current, isNull);
    });
  });

  testWidgets('link and unlink on the profile page', (tester) async {
    final me = await server.signUp('Ann');
    useBrowser(tester, follow);
    await pumpProfile(tester);
    await waitFor(tester, find.text(loc.link));
    await tester.tap(find.text(loc.link));
    await waitFor(tester, find.text(loc.unlink));
    expect((Session.current!.id, Session.current!.name), (me.id, 'Ann'));

    await tester.tap(find.text(loc.unlink));
    await waitFor(tester, find.text(loc.unlink_t('House login')));
    await tester.tap(find.widgetWithText(TextButton, loc.unlink).last);
    await waitFor(tester, find.text(loc.link));
    expect(await Session.linkedProviders(), isEmpty);
  });

  testWidgets('what belongs to somebody else cannot be linked', (tester) async {
    useBrowser(tester, follow);
    await Session.signInWith('oidc');
    // The only way in cannot be taken away.
    expect(Session.current!.hasPassword, isFalse);
    await pumpProfile(tester);
    await waitFor(tester, find.text(loc.linked));
    expect(find.text(loc.unlink), findsNothing);
    expect(find.text(loc.change_pw), findsNothing);
    await tester.pumpWidget(const SizedBox());

    Session.signOut();
    final me = await server.signUp('Ben');
    await pumpProfile(tester);
    await waitFor(tester, find.text(loc.link));
    await tester.tap(find.text(loc.link));
    await waitFor(tester, message(loc.linked_elsewhere));
    expect(Session.current!.id, me.id);
    expect(find.text(loc.link), findsOneWidget);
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
      loc.passkey,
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
          containsPair('redirect_uri', '${server.url}/api/toban/signed-in'));
    }
  });
}
