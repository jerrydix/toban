@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:chores/data/backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'server.dart';

// Losing the connection at moments that cannot be hit reliably with a real
// server, so this one only pretends.

const _things = ['PB_CONNECT', 'things/*'];

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  late _PretendServer server;
  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    server = await _PretendServer.start();
    await connectBackend(url: server.url);
  });

  // In all of these an error that nobody catches fails the test by itself.

  test('survives the server going away right after connecting', () async {
    server.onSubscribe = (request) async {
      if (server.connections.length > 1) return true;
      await server.hangUp(request);
      server.connections.single.destroy();
      return false;
    };
    var value = 1;
    final seen = <int>[];
    final following = watch(['things/*'], () async => value).listen(seen.add);
    addTearDown(following.cancel);

    await until(() => server.subscribed.isNotEmpty, 'the second connection');
    expect(server.connections, hasLength(2));
    expect(server.subscribed.single, unorderedEquals(_things));
    await until(() => seen.length == 3, 'loading again on each connection');

    // And it still hears of changes.
    value = 2;
    server.send('things/*');
    await until(() => seen.last == 2, 'the change');

    // The failure on the first connection does not end the second one.
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(server.connections, hasLength(2));
  });

  test('connects again when only the subscriptions got lost', () async {
    server.onSubscribe = (request) async {
      if (server.connections.length > 1) return true;
      await server.hangUp(request);
      return false;
    };
    var value = 1;
    final seen = <int>[];
    final following = watch(['things/*'], () async => value).listen(seen.add);
    addTearDown(following.cancel);

    await until(() => server.subscribed.isNotEmpty, 'the second connection');
    expect(server.connections, hasLength(2));
    expect(server.subscribed.single, unorderedEquals(_things));
    await until(() => server.closed == 1, 'the end of the first one');

    value = 2;
    server.send('things/*');
    await until(() => seen.last == 2, 'the change');
  });

  test('connects again when a later subscription is turned down', () async {
    final first = watch(['things/*'], () async => 1).listen((_) {});
    addTearDown(first.cancel);
    await until(() => server.subscribed.isNotEmpty, 'the connection');

    server.onSubscribe = (request) async {
      if (server.connections.length > 1) return true;
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return false;
    };
    var value = 1;
    final seen = <int>[];
    final second = watch(['others/*'], () async => value).listen(seen.add);
    addTearDown(second.cancel);

    await until(() => server.subscribed.length == 2, 'the second connection');
    expect(server.connections, hasLength(2));
    expect(server.subscribed.last, unorderedEquals([..._things, 'others/*']));

    value = 2;
    server.send('others/*');
    await until(() => seen.last == 2, 'the change');
  });
}

/// Only knows the connection for live changes.
class _PretendServer {
  final HttpServer _http;
  _PretendServer._(this._http);

  String get url => 'http://127.0.0.1:${_http.port}';

  final connections = <Socket>[];

  /// How many of the [connections] the app has ended.
  var closed = 0;

  /// What the app has subscribed to, each time it did.
  final subscribed = <List<dynamic>>[];

  /// Whether to take the subscriptions. If not, it has dealt with the request.
  Future<bool> Function(HttpRequest request) onSubscribe = (_) async => true;

  static Future<_PretendServer> start() async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    final server = _PretendServer._(http);
    http.listen(server._answer);
    return server;
  }

  Future<void> _answer(HttpRequest request) async {
    if (request.method == 'GET') {
      request.response.headers
        ..contentType = ContentType('text', 'event-stream')
        ..chunkedTransferEncoding = false;
      final socket = await request.response.detachSocket();
      socket.listen((_) {}, onDone: () => closed++, onError: (_) {});
      connections.add(socket);
      send('PB_CONNECT');
    } else if (await onSubscribe(request)) {
      final body = jsonDecode(await utf8.decodeStream(request)) as Map;
      subscribed.add(body['subscriptions'] as List);
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
    }
  }

  void send(String event) => connections.last
      .write('id:client${connections.length}\nevent:$event\ndata:{}\n\n');

  Future<void> hangUp(HttpRequest request) async =>
      (await request.response.detachSocket(writeHeaders: false)).destroy();
}
