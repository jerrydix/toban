import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart';

import 'browser.dart';

/// Leaves this page for [url]. The server sends the user back to a new copy of
/// it, where [takeAnswer] has the answer.
///
/// Not a popup: Safari blocks those unless they open the moment a button is
/// pressed, and there is no telling when somebody has closed one.
Future<Uri> visitProvider(Uri url) {
  final left = Completer<Uri>();
  // Browsers may keep this page as it is and show it again when the user goes
  // back. It would be waiting for ever.
  window.addEventListener(
      'pageshow',
      (PageTransitionEvent event) {
        if (event.persisted && !left.isCompleted) {
          left.completeError(const SignInCancelled());
        }
      }.toJS,
      AddEventListenerOptions(once: true));
  window.location.assign(url.toString());
  return left.future;
}

/// Whether to offer passkeys at all.
bool get hasPasskeys => globalContext.has('PublicKeyCredential');

extension type _Passkeys(JSObject _) implements JSObject {
  external JSPromise<JSString> askForPasskey(JSString question);
}

/// Has the browser create or use a passkey, see web/passkey.js on [server].
Future<Map<String, dynamic>> askForPasskey(
    Uri server, Map<String, dynamic> question) async {
  final script = server.replace(path: '/passkey.js').toString();
  final module = _Passkeys(await importModule(script.toJS).toDart);
  final answer = await module.askForPasskey(jsonEncode(question).toJS).toDart;
  return jsonDecode(answer.toDart) as Map<String, dynamic>;
}

/// Whether [scanInvite] works here. Whoever opens the website on a phone has a
/// camera app that reads the code, and opens the link in it.
bool get canScan => false;

Future<String> scanInvite(Uri server) => throw UnsupportedError('No scanner');

const _inviteKey = 'invite';

/// The code of the invite that this tab was opened with, for as long as it has
/// not been used. Still there when the user comes back from a provider.
String? get openedInvite => window.sessionStorage.getItem(_inviteKey);
set openedInvite(String? code) => code == null
    ? window.sessionStorage.removeItem(_inviteKey)
    : window.sessionStorage.setItem(_inviteKey, code);

/// The address this page was opened with, if that was by somebody coming back
/// from a provider. Works once, and also takes the answer out of the address
/// bar: it can only be used once and does not belong in a bookmark.
Uri? takeAnswer() {
  final address = Uri.parse(window.location.href);
  if (!address.queryParameters.containsKey('state')) return null;
  window.history
      .replaceState(window.history.state, '', window.location.pathname);
  return address;
}

/// The same as pressing the browser's back button.
void goBackInBrowser() => window.history.back();
