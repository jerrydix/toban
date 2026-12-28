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
  return kIsWeb ? Uri.base.origin : 'https://toban.jeremydix.com';
}

/// The connection to the server. Ready once [connectBackend] has finished.
late PocketBase pb;
late _LiveConnection _live;

/// Connects again for live changes. The server goes on with nobody's
/// connection after they have changed their password.
void reconnect() => _live.end();

/// Called when the server turns the session's token down.
void Function() onTokenRefused = () {};

/// Has to finish before the first widget is built: it also brings back the
/// session from the last time.
Future<void> connectBackend({String? url}) async {
  final prefs = await SharedPreferences.getInstance();
  const key = 'session';
  final live = _live = _LiveConnection();
  pb = PocketBase(
    url ?? backendUrl,
    authStore: AsyncAuthStore(
      save: (data) async => prefs.setString(key, data),
      initial: prefs.getString(key),
    ),
    httpClientFactory: () => _Client(http.Client(), live),
  );
  // The package would sign out on every 401: also on one that comes from
  // something in front of the server, or that was meant for an older token.
  // [onTokenRefused] looks closer.
  pb.autoClearAuthStore(false);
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

/// Emits what [load] returns: right away, whenever one of [topics] reports a
/// change, and whenever a change may have gone unnoticed, that is after a lost
/// connection and when the app comes back from the background.
///
/// A topic is `collection/id`, or `collection/*` for all records that the user
/// may see.
///
/// Errors are only passed on until the first success. After that the last
/// value stays valid until the next one arrives.
Stream<T> watch<T>(List<String> topics, Future<T> Function() load) {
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
        debugPrint('Loading $topics failed: $e');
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
        for (final topic in topics) pb.realtime.subscribe(topic, onChange),
      ]);
      // Without a new connection there is no PB_CONNECT either.
      if (connected) await reload();
    } catch (e) {
      debugPrint('Following $topics failed: $e');
    }
  }

  out = StreamController<T>(
    onListen: () {
      lifecycle = AppLifecycleListener(onResume: reload);
      reload();
      // On every connection the package also sends the subscriptions by itself,
      // and when that fails nobody can catch it: it drops the future. Its
      // listener runs in the zone that subscribed, so the error ends up here.
      // Nothing left to do about it, [_Client] has seen it too.
      runZonedGuarded(subscribe, (e, _) {
        debugPrint('Sending the subscriptions failed: $e');
      });
    },
    onCancel: () {
      cancelled = true;
      lifecycle?.dispose();
      Future.wait([
        pb.realtime.unsubscribeByTopicAndListener('PB_CONNECT', onConnect),
        for (final topic in topics)
          pb.realtime.unsubscribeByTopicAndListener(topic, onChange),
      ]).then((_) {}, onError: (Object e) {
        debugPrint('Unsubscribing from $topics failed: $e');
      });
    },
  );
  return out.stream;
}

/// Gives up on a server that does not answer. Without this a tick made on a
/// network that swallows everything would never be reported as unsaved.
///
/// Also makes up for subscriptions that did not reach the server. The package
/// takes them for sent, so changes would go unnoticed for as long as the
/// connection lasts. Once that is ended the package connects again, sends all
/// subscriptions, and [watch] loads what was missed.
class _Client extends http.BaseClient {
  final http.Client _inner;
  final _LiveConnection _live;
  _Client(this._inner, this._live);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!request.url.path.endsWith('/api/realtime')) {
      final response = await _answer(request);
      // ([Session.renew] deals with its own answer.)
      if (response.statusCode == 401 &&
          pb.authStore.token.isNotEmpty &&
          request.headers['Authorization'] == pb.authStore.token &&
          !request.url.path.endsWith('/auth-refresh')) {
        onTokenRefused();
      }
      return response;
    }
    if (request.method == 'GET') return _live.follow(await _answer(request));

    // Not right away, or a server that turns down every subscription would be
    // asked without a break. By then there may be a new connection, which has
    // to stay, so this remembers the one that is meant.
    final end = _live.end;
    void endSoon() => Timer(const Duration(seconds: 3), end);
    try {
      final response = await _answer(request);
      if (response.statusCode >= 400) endSoon();
      return response;
    } catch (_) {
      endSoon();
      rethrow;
    }
  }

  // Only covers the wait for an answer to begin, so the connection for live
  // changes can stay open.
  Future<http.StreamedResponse> _answer(http.BaseRequest request) =>
      _inner.send(request).timeout(const Duration(seconds: 15));

  @override
  void close() => _inner.close();
}

/// The connection for live changes, which the package itself offers no way to
/// end without losing the subscriptions.
class _LiveConnection {
  /// Ends the latest one, as if the server had done it.
  void Function() end = () {};

  /// Passes on what arrives with [response], until [end] is called.
  http.StreamedResponse follow(http.StreamedResponse response) {
    final body = StreamController<List<int>>();
    final arriving = response.stream
        .listen(body.add, onError: body.addError, onDone: body.close);
    body.onCancel = arriving.cancel;
    end = () {
      arriving.cancel().ignore();
      body.close();
    };
    return http.StreamedResponse(body.stream, response.statusCode,
        request: response.request, headers: response.headers);
  }
}
