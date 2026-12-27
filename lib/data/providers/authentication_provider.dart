
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../sign_in_options.dart';

class AuthenticationProvider {
  final FirebaseAuth firebaseAuth;
  AuthenticationProvider(this.firebaseAuth);
  Stream<User?> get authState => firebaseAuth.idTokenChanges();

  // OAuth client IDs of this Firebase project.
  // Android ignores `clientId` (apps are identified by package name +
  // signing SHA-1) and instead needs the *web* client ID as
  // `serverClientId` to mint an ID token Firebase accepts.
  static const String _webServerClientId =
      '173688729888-6dbdlbqtinkdtqh1dp2dugml754pf320.apps.googleusercontent.com';
  static const String _iosClientId =
      '173688729888-p0kiaemtugiu7smd9ouodcoqbvuvnbeh.apps.googleusercontent.com';

  static bool _googleInitialized = false;

  /// OAuth providers (especially GitHub) may not supply a display name.
  static String usernameOf(User user) {
    final name = user.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return user.email?.split('@').first ?? 'User';
  }

  Future<UserCredential> signUp(
          {required String email, required String password}) =>
      firebaseAuth.createUserWithEmailAndPassword(
          email: email, password: password);

  Future<UserCredential> signIn(
          {required String email, required String password}) =>
      firebaseAuth.signInWithEmailAndPassword(email: email, password: password);

  Future<void> signOut() async {
    // There may be no Google session at all (email or GitHub users) —
    // never let disconnect() failing block the Firebase sign-out.
    try {
      if (!kIsWeb && _googleInitialized) {
        await GoogleSignIn.instance.disconnect();
      }
    } catch (e) {
      debugPrint("Google disconnect failed: $e");
    }
    await firebaseAuth.signOut();
  }

  Future<UserCredential> signInWithGoogle() async {
    if (kIsWeb) {
      return await firebaseAuth.signInWithPopup(GoogleAuthProvider());
    }

    if (!_googleInitialized) {
      final isApple = defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS;
      await GoogleSignIn.instance.initialize(
        clientId: isApple ? _iosClientId : null,
        serverClientId: _webServerClientId,
      );
      _googleInitialized = true;
    }

    final gUser = await GoogleSignIn.instance.authenticate();

    final gAuth = gUser.authentication;
    if (gAuth.idToken == null) {
      throw Exception("Google ID Token is null");
    }

    final credential = GoogleAuthProvider.credential(
      idToken: gAuth.idToken,
    );

    return await firebaseAuth.signInWithCredential(credential);
  }

  Future<UserCredential> signInWithGitHub() => _signInWith(GithubAuthProvider());

  Future<UserCredential> signInWithApple() => _signInWith(AppleAuthProvider()
    ..addScope('email')
    ..addScope('name'));

  /// Signs in with the OpenID Connect provider set up in the Firebase console.
  Future<UserCredential> signInWithOidc() =>
      _signInWith(OAuthProvider(oidcProviderId)
        ..addScope('email')
        // Without the profile there is no name to show to housemates.
        ..addScope('profile'));

  Future<UserCredential> _signInWith(AuthProvider provider) => kIsWeb
      ? firebaseAuth.signInWithPopup(provider)
      : firebaseAuth.signInWithProvider(provider);

  Future<void> sendPasswordResetEmail(String email) =>
      firebaseAuth.sendPasswordResetEmail(email: email);
}
