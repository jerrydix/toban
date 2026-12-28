import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart';
import 'package:flutter_web_auth_2_platform_interface/method_channel/method_channel.dart';
import 'package:http/http.dart' as http;

import 'server.dart';

/// A sign-in provider like Google. pocketbase/tests/provider.mjs is the strict
/// one; this checks only what the app itself can get wrong.
class TestProvider {
  final HttpServer _server;

  /// Who signs in next. Null presses "cancel".
  Map<String, Object>? person;

  /// What the app asked for last.
  Map<String, String> asked = {};

  TestProvider._(this._server);

  static Future<TestProvider> start(TestServer server) async {
    final provider = TestProvider._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    provider._server.listen(provider._answer);
    await provider.offer(server, ['oidc']);
    return provider;
  }

  Future<void> offer(TestServer server, List<String> names) {
    final url = 'http://127.0.0.1:${_server.port}';
    return server.admin.collections.update('users', body: {
      'oauth2': {
        // Codes as a second step need something besides the password.
        'enabled': true,
        'providers': [
          for (final name in names)
            {
              'name': name,
              'displayName': name == 'oidc' ? 'House login' : '',
              'clientId': 'chores-client',
              'clientSecret': password,
              'authURL': '$url/authorize',
              'tokenURL': '$url/token',
              'userInfoURL': '$url/userinfo',
              'pkce': true,
            },
        ],
      },
    });
  }

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    if (request.uri.path == '/authorize') {
      asked = request.uri.queryParameters;
      final back = Uri.parse(asked['redirect_uri']!);
      await response.redirect(back.replace(queryParameters: {
        'state': asked['state'],
        if (person == null) 'error': 'access_denied' else 'code': 'a+b/c=',
      }));
      return;
    }
    response.headers.contentType = ContentType.json;
    if (request.uri.path == '/token') {
      final form =
          Uri.splitQueryString(await utf8.decoder.bind(request).join());
      final right = form['code'] == 'a+b/c=' &&
          form['redirect_uri'] == asked['redirect_uri'] &&
          (form['code_verifier'] ?? '').length >= 43;
      if (!right) response.statusCode = 400;
      response.write(jsonEncode(right
          ? {'access_token': 'x', 'token_type': 'Bearer', 'expires_in': 60}
          : {'error': 'invalid_grant'}));
    } else {
      response.write(jsonEncode(person));
    }
    await response.close();
  }

  Future<void> stop() => _server.close(force: true);
}

/// Goes where a browser would be sent, up to the first address that is not
/// http, or not the server's own redirect any more.
Future<Uri> follow(Uri url) async {
  final client = http.Client();
  try {
    while (true) {
      final request = http.Request('GET', url)..followRedirects = false;
      final response = await http.Response.fromStream(
          await client.send(request));
      if (response.statusCode != 302) {
        fail('$url: ${response.statusCode} ${response.body}');
      }
      url = url.resolve(response.headers['location']!);
      if (!url.isScheme('http') || url.path == '/') return url;
    }
  } finally {
    client.close();
  }
}

/// Stands in for the system browser on a phone. [visit] gets the address the
/// app opens, and returns the one the user comes back with.
void useBrowser(WidgetTester tester, Future<Uri> Function(Uri) visit) {
  // On Linux and Windows the package would open a window of its own.
  FlutterWebAuth2Platform.instance = FlutterWebAuth2MethodChannel();
  const channel = MethodChannel('flutter_web_auth_2');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method != 'authenticate') return null;
    final arguments = call.arguments as Map;
    final back = await visit(Uri.parse(arguments['url'] as String));
    // The system only reacts to the scheme it was told to wait for.
    expect(back.scheme, arguments['callbackUrlScheme']);
    return back.toString();
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}
