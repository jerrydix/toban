import 'package:chores/data/browser.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/user_auth/widgets/invite_hint.dart';
import 'package:chores/views/invite_dialog.dart';
import 'package:chores/views/wg_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a code is found in what people type, paste or scan', () {
    for (final text in [
      'ABCD2345',
      ' abcd-2345 ',
      'abcd 2345',
      'https://toban.jeremydix.com/join/ABCD2345',
      'https://toban.jeremydix.com/join/abcd-2345?from=chat#top',
      'Move in with us: https://toban.jeremydix.com/join/ABCD2345 :)',
      'com.jeremydix.toban://join/ABCD2345',
    ]) {
      expect(inviteCodeIn(text), 'ABCD2345', reason: text);
    }
    expect(inviteCodeIn(' - '), isNull);
    expect(inviteCodeIn(''), isNull);
  });

  test('is shown in two parts', () {
    expect(readableCode('ABCD2345'), 'ABCD-2345');
    expect(readableCode('A'), '-A');
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('its pages fit a small phone in $locale', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> show(Widget page) => tester.pumpWidget(MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: page));

      await show(const WGSelection());
      expect(tester.takeException(), isNull);
      await show(Scaffold(
          body: InviteDialog((
        code: 'ABCD2345',
        link: Uri.parse('https://toban.jeremydix.com/join/ABCD2345'),
        expires: DateTime(2027, 1, 5),
      ))));
      expect(find.text('ABCD-2345'), findsOneWidget);
      expect(tester.takeException(), isNull);

      openedInvite = 'ABCD2345';
      addTearDown(() => openedInvite = null);
      await show(const Scaffold(body: InviteHint()));
      expect(find.textContaining('ABCD-2345'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
