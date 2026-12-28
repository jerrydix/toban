import 'dart:async';
import 'dart:js_interop';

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
