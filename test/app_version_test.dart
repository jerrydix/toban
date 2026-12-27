import 'dart:io';

import 'package:chores/utils/app_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the about dialog shows the version from pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version =
        RegExp(r'^version: ([^+\s]+)', multiLine: true).firstMatch(pubspec)![1];
    expect(kAppVersion, version);
  });
}
