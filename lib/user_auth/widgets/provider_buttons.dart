import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/providers/authentication_provider.dart';
import '../../data/sign_in_options.dart';
import '../../data/user_repository.dart';
import '../auth_flow.dart';
import 'auth_button.dart';

/// The ways to sign in without a password, for the login and sign-up pages.
class ProviderButtons extends StatelessWidget {
  final bool apple;
  final bool oidc;

  const ProviderButtons({
    super.key,
    this.apple = appleSignInEnabled,
    this.oidc = oidcSignInEnabled,
  });

  Future<void> _signIn(
    BuildContext context,
    Future<UserCredential> Function(AuthenticationProvider auth) signIn,
  ) =>
      runAuthFlow(context, () async {
        final credential =
            await signIn(AuthenticationProvider(FirebaseAuth.instance));
        // Creates users/{uid} on the first sign-in.
        await UserRepository.ensureUserDoc(credential.user!);
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSecondary;
    // The buttons are dark in the light theme and the other way round.
    final githubLogo = theme.brightness == Brightness.light
        ? 'assets/github-mark-white.png'
        : 'assets/github-mark.png';
    // Four full-size buttons don't fit next to each other on a phone.
    final compact = apple && oidc;

    AuthButton button(
      String name,
      Widget icon,
      Future<UserCredential> Function(AuthenticationProvider auth) signIn,
    ) =>
        AuthButton(
          name: name,
          icon: icon,
          padding: compact ? 14 : 20,
          onTap: () => _signIn(context, signIn),
        );

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: apple || oidc ? 12 : 25,
      runSpacing: 12,
      children: [
        button('Google', Image.asset('assets/google_logo.png', height: 40),
            (auth) => auth.signInWithGoogle()),
        button('GitHub', Image.asset(githubLogo, height: 40),
            (auth) => auth.signInWithGitHub()),
        if (apple)
          button('Apple', Icon(Icons.apple, size: 40, color: iconColor),
              (auth) => auth.signInWithApple()),
        if (oidc)
          button('SSO', Icon(Icons.key, size: 40, color: iconColor),
              (auth) => auth.signInWithOidc()),
      ],
    );
  }
}
