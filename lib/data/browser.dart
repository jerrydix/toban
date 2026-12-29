/// The way out to a sign-in provider, a passkey or an invite, and back.
library;

export 'browser_phone.dart' if (dart.library.js_interop) 'browser_web.dart';

/// The user has come back without signing in. Not an error: they know.
class SignInCancelled implements Exception {
  const SignInCancelled();
}

/// The browser did not create or use a passkey. [reason] is an `error` from
/// web/passkey.js.
class PasskeyRefused implements Exception {
  const PasskeyRefused(this.reason);

  final String reason;

  @override
  String toString() => 'PasskeyRefused: $reason';
}
