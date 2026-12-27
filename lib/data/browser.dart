/// The way out to a sign-in provider and back.
library;

export 'browser_phone.dart' if (dart.library.js_interop) 'browser_web.dart';

/// The user has come back without signing in. Not an error: they know.
class SignInCancelled implements Exception {
  const SignInCancelled();
}
