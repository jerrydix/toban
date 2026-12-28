@TestOn('vm')
library;

import 'package:chores/data/session.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/views/codes_dialog.dart';
import 'package:chores/views/profile.dart';
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/qr_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';

import 'device.dart';
import 'provider.dart';
import 'server.dart';

// Passkeys, and codes from an authenticator app. See data_test.dart for how to
// run it, and pocketbase/tests/passkeys.test.mjs for what the server refuses.

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  late TestServer server;
  late TestDevice device;
  setUpAll(() async {
    server = await TestServer.start();
    device = await TestDevice.start(server);
  });
  tearDownAll(() async {
    device.stop();
    await server.stop();
  });
  setUp(() => server.newDevice());

  Future<void> show(WidgetTester tester, Widget app) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(app);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> pumpProfile(WidgetTester tester) => show(
      tester,
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProfilePage(),
      ));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await waitFor(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  Finder button(String text) => find.widgetWithText(TextButton, text);
  Finder message(String text) => find.widgetWithText(SnackBar, text);
  Finder field(String hint) => find.widgetWithText(TextFormField, hint);
  final passkey = find.byTooltip(loc.passkey);

  /// Has the server forget which code was used last, instead of waiting for the
  /// next one.
  Future<void> nextCode() async {
    final codes = server.admin.collection('codes');
    final record =
        await codes.getFirstListItem('user="${Session.current?.id ?? ''}"');
    await codes.update(record.id, body: {'step': 0});
  }

  /// Switches codes on for whoever is signed in. Returns the secret and the
  /// recovery codes.
  Future<(String, List<String>)> useCodes() async {
    final (:secret, address: _) = await Session.startCodes();
    final recovery = await Session.confirmCodes(await device.code(secret));
    await nextCode();
    return (secret, recovery);
  }

  Future<void> logIn(WidgetTester tester, String email) async {
    await waitFor(tester, find.byType(LoginPage));
    await tester.enterText(field(loc.email), email);
    await tester.enterText(field(loc.pw), password);
    await tap(tester, find.text(loc.login_b));
  }

  testWidgets('an account with a passkey instead of a password',
      (tester) async {
    useBrowser(tester, device.visit);
    await show(tester, wholeApp());
    await tap(tester, find.text(loc.signup_b));
    await waitFor(tester, find.byType(SignUpPage));

    // It says what is missing, and that this is not the password.
    await tap(tester, passkey);
    await waitFor(tester, message(loc.passkey_sign_up));
    final email = '${unique('pat').replaceAll(' ', '')}@example.com';
    await tester.enterText(field(loc.uname), 'Pat');
    await tester.enterText(field(loc.email), email);
    await tap(tester, passkey);
    await waitFor(tester, find.byType(WGSelection));
    final account = Session.current!;
    expect((account.name, account.email, account.hasPassword, account.hasCodes),
        ('Pat', email, false, false));
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);

    Session.signOut();
    await waitFor(tester, find.byType(LoginPage));
    await tap(tester, passkey);
    await waitFor(tester, find.byType(WGSelection));
    expect(Session.current!.id, account.id);
  });

  testWidgets('an address that is taken', (tester) async {
    final ann = await server.other('Ann');
    useBrowser(tester, (_) => fail('There must not be a passkey for this'));
    await show(tester, wholeApp());
    await tap(tester, find.text(loc.signup_b));
    await waitFor(tester, find.byType(SignUpPage));
    await tester.enterText(field(loc.email), ann.email);
    await tap(tester, passkey);
    await waitFor(tester, message(loc.email_taken));
    expect(Session.current, isNull);
  });

  testWidgets('says why a passkey does not work', (tester) async {
    await show(tester, wholeApp());
    Future<Uri> refuse(Uri url, String error) async {
      final right = await device.visit(url);
      return right.replace(queryParameters: {
        'state': right.queryParameters['state'],
        'error': error,
      });
    }

    // There has to be one on the device.
    await Session.signUp(
        name: 'Ann',
        email: '${unique('ann').replaceAll(' ', '')}@example.com',
        password: password);
    useBrowser(tester, device.visit);
    await Session.addPasskey();
    final [mine] = await Session.passkeys();
    await Session.removePasskey(mine);
    Session.signOut();

    await waitFor(tester, find.byType(LoginPage));
    await tap(tester, passkey);
    await waitFor(tester, message(loc.passkey_unknown));

    for (final (Future<Uri> Function(Uri) visit, String? problem) in [
      ((Uri url) => refuse(url, 'cancelled'), null),
      ((_) async => throw PlatformException(code: 'CANCELED'), null),
      ((url) => refuse(url, 'unsupported'), loc.passkey_unsupported),
      ((url) => refuse(url, 'SecurityError'), loc.something_wrong),
      // An answer to somebody else's question.
      (
        (url) async => (await device.visit(url)).replace(
            queryParameters: {'state': 'app-1', 'error': 'unsupported'}),
        loc.something_wrong
      ),
    ]) {
      ScaffoldMessenger.of(tester.element(find.byType(LoginPage)))
          .removeCurrentSnackBar();
      await tester.pump();
      var visited = false;
      useBrowser(tester, (url) {
        visited = true;
        return visit(url);
      });
      await tap(tester, passkey);
      await until(() => visited, 'the browser');
      await waitFor(tester, find.byType(CircularProgressIndicator), gone: true);
      if (problem == null) {
        expect(find.byType(SnackBar), findsNothing);
      } else {
        await waitFor(tester, message(problem));
      }
      expect(Session.current, isNull);
    }
  });

  testWidgets('add and remove passkeys on the profile page', (tester) async {
    useBrowser(tester, device.visit);
    await server.signUp('Ann');
    await pumpProfile(tester);
    await waitFor(tester, find.text(loc.passkey_desc));
    await tap(tester, find.text(loc.passkey_add));
    await waitFor(tester, button(loc.picture_remove));
    expect(find.text(loc.passkey), findsOneWidget);
    expect(find.text(loc.passkey_desc), findsNothing);
    expect(find.textContaining('${DateTime.now().year}'), findsOneWidget);

    // One for each device is enough.
    await tap(tester, find.text(loc.passkey_add));
    await waitFor(tester, message(loc.passkey_exists));

    await tap(tester, button(loc.picture_remove));
    await waitFor(tester, find.text(loc.passkey_remove_t));
    await tap(tester, button(loc.cancel));
    await waitFor(tester, find.text(loc.passkey_remove_t), gone: true);
    expect(await Session.passkeys(), hasLength(1));
    await tap(tester, button(loc.picture_remove));
    await waitFor(tester, find.text(loc.passkey_remove_t));
    await tap(tester, button(loc.picture_remove).last);
    await waitFor(tester, find.text(loc.passkey_desc));
    expect(await Session.passkeys(), isEmpty);
  });

  testWidgets('the only way in cannot be removed', (tester) async {
    useBrowser(tester, device.visit);
    await Session.signUpWithPasskey(
        name: 'Pat', email: '${unique('pat').replaceAll(' ', '')}@example.com');
    await pumpProfile(tester);
    await waitFor(tester, find.text(loc.passkey_add));
    expect(find.text(loc.passkey), findsOneWidget);
    expect(button(loc.picture_remove), findsNothing);
    expect(find.text(loc.change_pw), findsNothing);
  });

  testWidgets('set up codes, and sign in with them', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final account = await server.signUp('Ann');
    await pumpProfile(tester);
    await tap(tester, button(loc.codes_set_up));
    await waitFor(tester, find.byType(QrCode));
    await tap(tester, button(loc.codes_copy));
    await waitFor(tester, button(loc.copied));
    final secret = copied!;
    expect(tester.widget<QrCode>(find.byType(QrCode)).text,
        allOf(startsWith('otpauth://totp/toban:'), contains(secret)));

    await tester.enterText(field(loc.code), '000000');
    await tap(tester, button(loc.confirm));
    await waitFor(tester, find.text(loc.code_wrong));
    expect(Session.current!.hasCodes, isFalse);
    await tester.enterText(field(loc.code), await device.code(secret));
    await tap(tester, button(loc.confirm));
    await waitFor(tester, find.text(loc.recovery_codes_text));
    await tap(tester, button(loc.copy));
    await waitFor(tester, button(loc.copied));
    final recovery = copied!.split('\n');
    expect(recovery, hasLength(8));
    for (final code in recovery) {
      expect(find.text(code), findsOneWidget);
    }
    // Going back would lose them.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CodesDialog), findsOneWidget);
    await tap(tester, button(loc.done));
    await waitFor(tester, find.text(loc.codes_on));
    expect(Session.current!.hasCodes, isTrue);
    await nextCode();
    await tester.pumpWidget(const SizedBox());

    // Another device, with the password.
    await server.newDevice();
    await show(tester, wholeApp());
    await logIn(tester, account.email);
    await waitFor(tester, find.text(loc.code_t));
    // Changing one's mind is not an error.
    await tap(tester, button(loc.cancel));
    await waitFor(tester, find.text(loc.code_t), gone: true);
    expect(find.byType(SnackBar), findsNothing);
    expect(Session.current, isNull);

    await tap(tester, find.text(loc.login_b));
    await waitFor(tester, find.text(loc.code_t));
    await tester.enterText(field(loc.code), '12');
    await tap(tester, button(loc.confirm));
    await waitFor(tester, find.text(loc.code_wrong));
    await tester.enterText(field(loc.code), await device.code(secret));
    await tap(tester, button(loc.confirm));
    await waitFor(tester, find.byType(WGSelection));
    expect(Session.current!.id, account.id);
    expect(find.text(loc.code_t), findsNothing);

    // Without the app.
    Session.signOut();
    await logIn(tester, account.email);
    await waitFor(tester, find.text(loc.code_t));
    await tap(tester, button(loc.code_recovery));
    await waitFor(tester, find.text(loc.code_recovery_text));
    await tester.enterText(field('abcde-fghjk'), recovery.first);
    await tap(tester, button(loc.confirm));
    await waitFor(tester, find.byType(WGSelection));
    expect(Session.current!.hasCodes, isTrue);
  });

  testWidgets('codes come after a provider, but not after a passkey',
      (tester) async {
    final provider = await TestProvider.start(server);
    addTearDown(provider.stop);
    final me = await server.signUp('Ann');
    final (secret, _) = await useCodes();
    provider.person = {
      'sub': me.id,
      'email': '${me.id}@example.com',
      'email_verified': true,
      'name': 'Ann',
    };
    useBrowser(tester, follow);
    await Session.signInWith('oidc');
    useBrowser(tester, device.visit);
    await Session.addPasskey();
    expect(Session.current!.id, me.id);

    Session.signOut();
    await show(tester, wholeApp());
    await tap(tester, passkey);
    await waitFor(tester, find.byType(WGSelection));
    expect(Session.current!.id, me.id);

    Session.signOut();
    await waitFor(tester, find.byType(LoginPage));
    useBrowser(tester, follow);
    await tap(tester, find.byTooltip('House login'));
    await waitFor(tester, find.text(loc.code_t));
    await tester.enterText(field(loc.code), await device.code(secret));
    await tap(tester, button(loc.confirm));
    await waitFor(tester, find.byType(WGSelection));
    expect(Session.current!.id, me.id);
  });

  testWidgets('codes stay with a new password, until switched off',
      (tester) async {
    final me = await server.signUp('Ann');
    final (secret, _) = await useCodes();
    await Session.changePassword(from: password, to: 'another-one');
    expect((Session.current!.id, Session.current!.hasCodes), (me.id, true));
    // On another device: this one has shown a code already.
    await expectLater(
        PocketBase(server.url)
            .collection('users')
            .authWithPassword(me.email, 'another-one'),
        throwsA(isA<ClientException>()
            .having((e) => e.response, 'answer', contains('mfaId'))));

    await pumpProfile(tester);
    await tap(tester, button(loc.codes_off));
    await waitFor(tester, find.text(loc.codes_off_t));
    await tester.enterText(field(loc.code), await device.code(secret));
    await tap(tester, button(loc.codes_off).last);
    await waitFor(tester, button(loc.codes_set_up));
    expect(find.text(loc.codes_off_t), findsNothing);
    expect(Session.current!.hasCodes, isFalse);
    await Session.signIn(email: me.email, password: 'another-one');
  });
}
