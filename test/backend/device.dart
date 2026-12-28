import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'server.dart';

/// A phone with passkeys and an authenticator app. Dart has no signatures of its
/// own, so this is the one from the server's tests, and needs Node.
class TestDevice {
  TestDevice._(this._process)
      : _answers = StreamIterator(_process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter()));

  final Process _process;
  final StreamIterator<String> _answers;

  static Future<TestDevice> start(TestServer server) async {
    // Passkeys belong to the address in the server's settings. That needs a name,
    // so the device takes the one address for the other.
    await server.admin.settings.update(body: {
      'meta': {'appURL': server.url.replaceFirst('127.0.0.1', 'localhost')}
    });
    final process =
        await Process.start('node', ['pocketbase/tests/device.mjs']);
    process.stderr.transform(utf8.decoder).listen(stderr.write);
    return TestDevice._(process);
  }

  Future<String> _ask(Map<String, Object> question) async {
    _process.stdin.writeln(jsonEncode(question));
    if (!await _answers.moveNext()) throw StateError('The device is gone');
    return _answers.current;
  }

  /// Creates or uses a passkey, for `useBrowser`.
  Future<Uri> visit(Uri url) async => Uri.parse(await _ask({'visit': '$url'}));

  /// What the authenticator app shows, or will show [ahead] codes later.
  Future<String> code(String secret, {int ahead = 0}) =>
      _ask({'secret': secret, 'ahead': ahead});

  void stop() => _process.kill();
}
