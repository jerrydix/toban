import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'browser.dart';

/// Shows [url] in the system's browser, on top of the app, until the server
/// sends the user back. Returns the address they come back with.
Future<Uri> visitProvider(Uri url) async {
  try {
    return Uri.parse(await FlutterWebAuth2.authenticate(
      url: url.toString(),
      // Also in AndroidManifest.xml and in pocketbase/pb_hooks/chores.pb.js.
      callbackUrlScheme: 'com.jeremydix.chores',
    ));
  } on PlatformException catch (e) {
    if (e.code == 'CANCELED') throw const SignInCancelled();
    rethrow;
  }
}

/// Whether to offer passkeys at all.
bool get hasPasskeys => true;

/// Has the system's browser create or use a passkey, on a page of [server], as
/// they belong to that website. Android could do without the page, but only with
/// another package, and so with a new release instead of a patch.
Future<Map<String, dynamic>> askForPasskey(
    Uri server, Map<String, dynamic> question) async {
  final random = Random.secure();
  final state =
      'app-${[for (var i = 0; i < 4; i++) random.nextInt(1 << 32)].join('-')}';
  final code = utf8.encode(jsonEncode({...question, 'state': state}));
  final address = await visitProvider(server.replace(
      path: '/passkey.html',
      fragment: base64UrlEncode(code).replaceAll('=', '')));
  final answer = address.queryParameters;
  // Without this a prepared link could sign somebody in to an account that is
  // not theirs.
  if (answer['state'] != state) {
    throw StateError('Nobody on this device asked for this passkey');
  }
  final text = answer['answer'];
  return text == null
      ? {'error': answer['error'] ?? 'unknown'}
      : jsonDecode(text) as Map<String, dynamic>;
}

/// Only the web app is opened anew with the answer.
Uri? takeAnswer() => null;

/// Phones have their own way to go back.
void goBackInBrowser() {}
