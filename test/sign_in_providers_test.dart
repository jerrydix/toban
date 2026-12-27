import 'package:chores/data/providers/authentication_provider.dart';
import 'package:chores/data/sign_in_options.dart';
import 'package:chores/user_auth/widgets/auth_button.dart';
import 'package:chores/user_auth/widgets/provider_buttons.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCredential extends Fake implements UserCredential {}

/// Keeps what the app asked for instead of opening a sign-in window.
class _FakeAuth extends Fake implements FirebaseAuth {
  AuthProvider? requested;

  @override
  Future<UserCredential> signInWithProvider(AuthProvider provider) async {
    requested = provider;
    return _FakeCredential();
  }
}

void main() {
  test('Apple is asked for the name and email address', () async {
    final auth = _FakeAuth();
    await AuthenticationProvider(auth).signInWithApple();
    final provider = auth.requested! as AppleAuthProvider;
    expect(provider.providerId, 'apple.com');
    expect(provider.scopes, ['email', 'name']);
  });

  test('so is the OpenID Connect provider', () async {
    final auth = _FakeAuth();
    await AuthenticationProvider(auth).signInWithOidc();
    final provider = auth.requested! as OAuthProvider;
    expect(provider.providerId, oidcProviderId);
    expect(provider.scopes, ['email', 'profile']);
  });

  test('the provider ID has the form Firebase requires', () {
    expect(oidcProviderId, matches(RegExp(r'^oidc\.[a-z0-9.-]+$')));
  });

  for (final (apple, oidc, names) in [
    (false, false, ['Google', 'GitHub']),
    (true, false, ['Google', 'GitHub', 'Apple']),
    (false, true, ['Google', 'GitHub', 'SSO']),
    (true, true, ['Google', 'GitHub', 'Apple', 'SSO']),
  ]) {
    testWidgets('shows ${names.join(', ')} in one row on a small phone',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            // What the login and sign-up pages leave on each side.
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: ProviderButtons(apple: apple, oidc: oidc),
          ),
        ),
      ));

      final buttons = find.byType(AuthButton);
      expect([for (final b in tester.widgetList<AuthButton>(buttons)) b.name],
          names);
      expect({
        for (var i = 0; i < names.length; i++)
          tester.getCenter(buttons.at(i)).dy
      }, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }
}
