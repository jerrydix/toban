import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _givenUrl = String.fromEnvironment('BACKEND_URL');

/// Where the server is. The web app is sent by the server itself, so there it
/// is wherever the page came from. To use one on this computer:
/// `flutter run --dart-define=BACKEND_URL=http://127.0.0.1:8090`
String get backendUrl {
  if (_givenUrl.isNotEmpty) return _givenUrl;
  return kIsWeb ? Uri.base.origin : 'https://chores.jeremydix.com';
}

/// The connection to the server. Ready once [connectBackend] has finished.
late PocketBase pb;

/// Has to finish before the first widget is built: it also brings back the
/// session from the last time.
Future<void> connectBackend({String? url}) async {
  final prefs = await SharedPreferences.getInstance();
  const key = 'session';
  pb = PocketBase(
    url ?? backendUrl,
    authStore: AsyncAuthStore(
      save: (data) async => prefs.setString(key, data),
      initial: prefs.getString(key),
    ),
    httpClientFactory: () => _TimeoutClient(http.Client()),
  );
  // Looks pointless, but only with a listener does the package notice that the
  // connection for live changes is gone. Without one it goes on sending
  // subscriptions to a connection that no longer exists.
  pb.realtime.onDisconnect = (_) {};
}

/// Whether [error] means that the server was not reached: there is no network,
/// or something in between answered instead of PocketBase.
bool isUnreachable(Object error) =>
    error is ClientException &&
    !error.response.containsKey('status') && // PocketBase's own errors
    !error.response.containsKey('result'); // those in pocketbase/pb_hooks

/// Emits what [load] returns: right away, whenever [topic] reports a change,
/// and whenever a change may have gone unnoticed, that is after a lost
/// connection and when the app comes back from the background.
///
/// Errors are only passed on until the first success. After that the last
/// value stays valid until the next one arrives.
Stream<T> watch<T>(String topic, Future<T> Function() load) {
  late final StreamController<T> out;
  AppLifecycleListener? lifecycle;
  var cancelled = false;
  var loading = false;
  var outdated = false;
  var succeeded = false;

  Future<void> reload() async {
    outdated = true;
    if (loading) return;
    loading = true;
    while (outdated && !cancelled) {
      outdated = false;
      try {
        final value = await load();
        succeeded = true;
        if (!cancelled) out.add(value);
      } catch (e, stack) {
        debugPrint('Loading $topic failed: $e');
        if (!succeeded && !cancelled) out.addError(e, stack);
      }
    }
    loading = false;
  }

  void onChange(Object? _) => reload();

  Future<void> onConnect(Object? _) async {
    // This arrives before the subscriptions have been sent to the server again.
    // Loading now could miss a change made in between. Taking back a
    // subscription that never existed changes nothing, but it finishes only
    // after everything has been sent.
    try {
      await pb.realtime.unsubscribeByTopicAndListener('', onChange);
    } catch (e) {
      debugPrint('Subscribing again failed: $e');
    }
    await reload();
  }

  Future<void> subscribe() async {
    final connected = pb.realtime.clientId.isNotEmpty;
    try {
      await Future.wait([
        pb.realtime.subscribe('PB_CONNECT', onConnect),
        pb.realtime.subscribe(topic, onChange),
      ]);
      // Without a new connection there is no PB_CONNECT either.
      if (connected) await reload();
    } catch (e) {
      debugPrint('Following $topic failed: $e');
    }
  }

  out = StreamController<T>(
    onListen: () {
      lifecycle = AppLifecycleListener(onResume: reload);
      reload();
      subscribe();
    },
    onCancel: () {
      cancelled = true;
      lifecycle?.dispose();
      Future.wait([
        pb.realtime.unsubscribeByTopicAndListener('PB_CONNECT', onConnect),
        pb.realtime.unsubscribeByTopicAndListener(topic, onChange),
      ]).then((_) {}, onError: (Object e) {
        debugPrint('Unsubscribing from $topic failed: $e');
      });
    },
  );
  return out.stream;
}

/// Gives up on a server that does not answer. Without this a tick made on a
/// network that swallows everything would never be reported as unsaved.
class _TimeoutClient extends http.BaseClient {
  final http.Client _inner;
  _TimeoutClient(this._inner);

  // Only covers the wait for an answer to begin, so the connection for live
  // changes can stay open.
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request).timeout(const Duration(seconds: 15));

  @override
  void close() => _inner.close();
}
