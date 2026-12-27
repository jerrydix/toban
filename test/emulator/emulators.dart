// ignore_for_file: depend_on_referenced_packages
import 'package:chores/data/firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_firestore_web/cloud_firestore_web.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_web/firebase_auth_web.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_web/firebase_core_web.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

/// Points Firebase at the local emulators. The test runner does not register
/// web plugins the way a real build does, hence the first three lines.
Future<void> connectToEmulators() async {
  FirebaseCoreWeb.registerWith(webPluginRegistrar);
  FirebaseAuthWeb.registerWith(webPluginRegistrar);
  FirebaseFirestoreWeb.registerWith(webPluginRegistrar);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
  FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);

  // A Firestore emulator that has just started acknowledges its first write and
  // then loses it when a listener opens at the same moment, which is exactly
  // what a sign-up does. Get that first write out of the way.
  final warmUp = await newUser('warm-up');
  await FirebaseFirestore.instance
      .doc('users/${warmUp.uid}')
      .get(const GetOptions(source: Source.server));
}

int _counter = 0;
String unique(String prefix) =>
    '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

const _password = 'emulator-only';

/// A new account with a profile document, signed in.
Future<({String uid, String email})> newUser(String name) async {
  final email = '${unique(name)}@example.com';
  final credential = await FirebaseAuth.instance
      .createUserWithEmailAndPassword(email: email, password: _password);
  final uid = credential.user!.uid;
  await FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .set({'username': name, 'wg': -1});
  return (uid: uid, email: email);
}

Future<void> signInAs(({String uid, String email}) user) =>
    FirebaseAuth.instance
        .signInWithEmailAndPassword(email: user.email, password: _password);
