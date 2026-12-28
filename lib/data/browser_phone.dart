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

/// Only the web app is opened anew with the answer.
Uri? takeAnswer() => null;

/// Phones have their own way to go back.
void goBackInBrowser() {}
