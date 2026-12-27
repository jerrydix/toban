// Sign-in options that need setting up outside the code first. While one is off
// its button is hidden, since all it could do is show an error.

/// Turn on once the OpenID Connect provider below exists in the Firebase
/// console (Authentication > Sign-in method), which needs Firebase
/// Authentication with Identity Platform.
const bool oidcSignInEnabled = false;

/// The ID the provider has in the Firebase console, always "oidc." and a name.
const String oidcProviderId = 'oidc.sso';

/// Turn on once Apple is enabled in the Firebase console. That takes a paid
/// Apple Developer membership, and on iPhones also a new release with the
/// "Sign in with Apple" capability: a Shorebird patch cannot add it.
const bool appleSignInEnabled = false;
