import 'dart:convert';
import 'dart:io';

import 'package:chores/data/backend.dart';
import 'package:chores/data/session.dart';
import 'package:chores/member_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:week_of_year/date_week_extensions.dart';

const password = 'only-for-tests';
const _admin = 'admin@example.com';
final thisWeek = DateTime.now().weekOfYear;

int _counter = 0;
String unique(String prefix) =>
    '$prefix ${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

/// Waits until [check] holds, for things that arrive on their own.
Future<void> until(bool Function() check, String what) async {
  final watch = Stopwatch()..start();
  while (!check()) {
    if (watch.elapsed > const Duration(seconds: 10)) {
      fail('Still waiting for: $what');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Lets the server answer and the page rebuild until [finder] matches.
Future<void> waitFor(WidgetTester tester, Finder finder,
    {bool gone = false}) async {
  for (var i = 0; i < 200; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    if (finder.evaluate().isEmpty == gone) {
      // Let it finish animating in, or a tap right after this misses it.
      await tester.pump(const Duration(milliseconds: 400));
      return;
    }
  }
  fail('Timed out waiting for $finder${gone ? ' to go away' : ''}');
}

/// A real PocketBase with this project's rules and functions, for one test
/// file. Run pocketbase/fetch.sh once to get it.
class TestServer {
  final Directory _dir;
  final int _port;
  Process? _process;
  late PocketBase admin;

  TestServer._(this._dir, this._port);

  String get url => 'http://127.0.0.1:$_port';

  static final _binary = File('pocketbase/bin/pocketbase').absolute.path;
  List<String> get _options => [
        '--dir=${_dir.path}',
        '--hooksDir=${Directory('pocketbase/pb_hooks').absolute.path}',
        '--migrationsDir=${Directory('pocketbase/pb_migrations').absolute.path}',
      ];

  /// [firebase] is what was exported from there, to be imported first.
  static Future<TestServer> start({Map<String, dynamic>? firebase}) async {
    // Widget tests answer every request with an error unless told otherwise.
    HttpOverrides.global = null;
    if (!File(_binary).existsSync()) fail('Run pocketbase/fetch.sh first');
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();

    final server =
        TestServer._(Directory.systemTemp.createTempSync('chores-app-'), port);
    if (firebase != null) {
      final file = File('${server._dir.path}/firebase.json')
        ..writeAsStringSync(jsonEncode(firebase));
      final result = await Process.run(
          _binary, ['import-firebase', file.path, ...server._options]);
      if (result.exitCode != 0) fail('${result.stdout}${result.stderr}');
    }
    final result = await Process.run(
        _binary, ['superuser', 'upsert', _admin, password, ...server._options]);
    if (result.exitCode != 0) fail('${result.stdout}${result.stderr}');
    await server.resume();
    server.admin = PocketBase(server.url);
    await server.admin
        .collection('_superusers')
        .authWithPassword(_admin, password);
    return server;
  }

  Future<void> resume() async {
    final process = _process = await Process.start(_binary, [
      'serve',
      '--http=127.0.0.1:$_port',
      '--automigrate=false',
      '--hooksWatch=false',
      ..._options,
    ]);
    final output = StringBuffer();
    process.stdout.transform(utf8.decoder).listen(output.write);
    process.stderr.transform(utf8.decoder).listen(output.write);
    for (var i = 0;; i++) {
      try {
        await http.get(Uri.parse('$url/api/health'));
        return;
      } catch (_) {
        if (i > 100) fail('PocketBase did not start:\n$output');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  /// Like an outage: the data is still there after [resume].
  Future<void> pause() async {
    _process?.kill();
    await _process?.exitCode;
    _process = null;
  }

  /// Runs [body] while the server cannot be reached.
  Future<void> outage(Future<void> Function() body) async {
    await pause();
    try {
      await body();
    } finally {
      await resume();
    }
  }

  Future<void> stop() async {
    await pause();
    _dir.deleteSync(recursive: true);
  }

  /// The app on a device that has never been used.
  Future<void> newDevice() async {
    SharedPreferences.setMockInitialValues({});
    await openApp();
  }

  /// The app being closed and opened again.
  Future<void> openApp() async {
    MemberManager.instance.reset();
    await connectBackend(url: url);
  }

  /// Somebody using the app on their own device.
  Future<Other> other(String name) async {
    final client = PocketBase(url);
    final email = '${unique('other').replaceAll(' ', '')}@example.com';
    final record = await client.collection('users').create(body: {
      'name': name,
      'email': email,
      'password': password,
      'passwordConfirm': password,
    });
    await client.collection('users').authWithPassword(email, password);
    return Other(client, record.id, email);
  }

  /// A new account, signed in on this device.
  Future<Account> signUp(String name) async {
    await Session.signUp(
        name: name,
        email: '${unique('me').replaceAll(' ', '')}@example.com',
        password: password);
    return Session.current!;
  }

  Future<RecordModel> plan(String wg) =>
      admin.collection('wg_plans').getFirstListItem('wg="$wg"');
}

class Other {
  final PocketBase client;
  final String id;
  final String email;
  Other(this.client, this.id, this.email);

  Future<Map<String, dynamic>> call(String path,
          [Map<String, dynamic> body = const {}]) =>
      client.send<Map<String, dynamic>>('/api/chores/$path',
          method: 'POST', body: body);

  Future<String> create(String name, List<Map<String, dynamic>> roles) async =>
      (await call(
              'wgs', {'name': name, 'week': thisWeek, 'roles': roles}))['id']
          as String;
}
