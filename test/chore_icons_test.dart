import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/utils/chore_icons.dart';
import 'package:chores/views/wg_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every icon the app can store is found again', () {
    final stored = [
      for (final icon in pickerIcons.values) icon.codePoint,
      Icons.task.codePoint,
      for (final role in buildTemplateRolesConfig(AppLocalizationsEn())) ...[
        role['iconCodePoint'] as int,
        for (final task in role['tasks'] as List) task['codePoint'] as int,
      ],
    ];
    for (final codePoint in stored) {
      expect(storedIcon(codePoint)?.codePoint, codePoint);
    }
  });

  test('no icon stays no icon, an unknown one gets the default', () {
    expect(storedIcon(null), isNull);
    expect(storedIcon(1), Icons.task);
  });
}
