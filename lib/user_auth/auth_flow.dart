import 'package:flutter/material.dart';
import 'package:pocketbase/pocketbase.dart';

import '../data/backend.dart';
import '../data/browser.dart';
import '../l10n/app_localizations.dart';
import '../utils/busy.dart';
import '../widgets/adaptive.dart';

/// The text to show when signing in, or changing how to, has failed.
String authErrorMessage(Object error, AppLocalizations loc) {
  if (isUnreachable(error)) return loc.no_connection;
  if (error is! ClientException) return loc.something_wrong;
  if (error.response['result'] == 'linked_elsewhere') {
    return loc.linked_elsewhere;
  }
  // There is no form to correct after signing in with a provider.
  if (error.url?.path.endsWith('/auth-with-oauth2') ?? false) {
    return loc.something_wrong;
  }

  // What is wrong with which field, if the server says so. Signing in with a
  // wrong password is the one case where it deliberately does not.
  final fields = error.response['data'];
  if (fields is Map && fields.isNotEmpty) {
    final MapEntry(key: field, value: problem) = fields.entries.first;
    final code = problem is Map ? problem['code'] : null;
    if (field == 'email' && code == 'validation_not_unique') {
      return loc.email_taken;
    }
    if (field == 'password' && code == 'validation_min_text_constraint') {
      return loc.password_short;
    }
    if (field == 'oldPassword') return loc.pw_wrong;
    if (field == 'email') return loc.email_invalid;
    if (field == 'password' || field == 'identity') return loc.wrong_login;
    return loc.something_wrong;
  }
  return error.statusCode == 400 ? loc.wrong_login : loc.something_wrong;
}

/// Runs one sign-in or sign-up attempt behind a spinner.
///
/// Everything needed from [context] is captured up front. A successful sign-in
/// makes Wrapper swap the calling page out right away, so by the time [signIn]
/// returns that page can already be gone.
Future<void> runAuthFlow(
  BuildContext context,
  Future<void> Function() signIn,
) async {
  final navigator = Navigator.of(context);
  final showError = messageTo(context);
  final loc = AppLocalizations.of(context)!;
  // What went wrong last time would otherwise stay after it worked.
  ScaffoldMessenger.of(context).hideCurrentSnackBar();

  try {
    await runWithSpinner(context, signIn);
  } on SignInCancelled {
    return;
  } catch (e) {
    debugPrint('Sign-in failed: $e');
    showError(authErrorMessage(e, loc));
    return; // Stay on the page so the user can correct and retry.
  }

  // Unwind to the root route, where Wrapper lives: it has already seen the new
  // session and shows WGSelection or NavBar.
  navigator.popUntil((route) => route.isFirst);
}
