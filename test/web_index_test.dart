@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // web/index.html loads the Firebase scripts early. After an update of the
  // Firebase packages it would load the old ones in vain, on top of the ones
  // the app then asks for.
  test('index.html preloads the Firebase version the app uses', () {
    final config =
        jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
            as Map;
    final package = (config['packages'] as List)
        .firstWhere((p) => p['name'] == 'firebase_core_web') as Map;
    final source = File.fromUri(Uri.parse(
            '${package['rootUri']}/lib/src/firebase_sdk_version.dart'))
        .readAsStringSync();
    final used = RegExp(r"supportedFirebaseJsSdkVersion = '([^']+)'")
        .firstMatch(source)![1];

    final preloaded = RegExp(r'firebasejs/([^/]+)/')
        .allMatches(File('web/index.html').readAsStringSync())
        .map((match) => match[1])
        .toList();
    expect(preloaded, isNotEmpty);
    expect(preloaded, everyElement(used));
  });
}
