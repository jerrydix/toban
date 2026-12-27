import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../utils/busy.dart';

/// Error codes that only mean the user backed out of a sign-in window.
const _cancelledCodes = {
  'canceled',
  'user-cancelled',
  'web-context-canceled',
  'popup-closed-by-user',
  'cancelled-popup-request',
};

/// The text to show for a failed sign-in, or null when the user cancelled it
/// themselves and there is nothing to report.
String? authErrorMessage(Object error) {
  if (error is GoogleSignInException) {
    if (error.code == GoogleSignInExceptionCode.canceled) return null;
    return "Google sign-in failed: ${error.description ?? error.code.name}";
  }
  if (error is FirebaseException) {
    if (_cancelledCodes.contains(error.code)) return null;
    return error.message ?? error.code;
  }
  return error.toString();
}

void showAuthError(Object error, Color color) {
  final message = authErrorMessage(error);
  if (message == null) return;
  Fluttertoast.showToast(
    msg: message,
    textColor: color,
    gravity: ToastGravity.CENTER,
    toastLength: Toast.LENGTH_LONG,
  );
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
  final errorColor = Theme.of(context).colorScheme.error;

  try {
    await runWithSpinner(context, signIn);
  } catch (e) {
    debugPrint('Sign-in failed: $e');
    showAuthError(e, errorColor);
    // Stay on the page so the user can correct and retry — unless the account
    // is signed in and only a later step failed. Wrapper has moved on by then.
    if (FirebaseAuth.instance.currentUser == null) return;
  }

  // Unwind to the root route, where Wrapper lives: it has already seen the new
  // auth state and shows WGSelection or NavBar.
  navigator.popUntil((route) => route.isFirst);
}
