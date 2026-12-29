import 'package:chores/data/browser.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/user_auth/widgets/invite_hint.dart';
import 'package:chores/views/invite_dialog.dart';
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/invite_code_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  test('typing and pasting fill the boxes', () {
    expect(enteredCode('ab'), 'AB');
    expect(enteredCode('ABc', before: 'AB'), 'ABC');
    expect(enteredCode('ABCD-', before: 'ABCD'), 'ABCD');
    expect(enteredCode('ABCD2345x', before: 'ABCD2345'), 'ABCD2345');
    for (final pasted in [
      'wxyz-6789',
      ' WXYZ6789 ',
      'https://toban.jeremydix.com/join/WXYZ6789',
    ]) {
      for (final before in ['', 'AB', 'ABCD2345']) {
        expect(enteredCode('$before$pasted', before: before), 'WXYZ6789');
      }
    }
  });

  testWidgets('is typed into eight boxes, in capitals', (tester) async {
    final code = InviteCodeController();
    final focus = FocusNode();
    addTearDown(code.dispose);
    addTearDown(focus.dispose);
    var isSent = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: InviteCodeField(
          controller: code,
          focusNode: focus,
          onSubmitted: () => isSent = true,
        ),
      ),
    ));
    expect(find.text('–'), findsOneWidget);
    // Anywhere on the boxes will do.
    await tester.tapAt(
        tester.getTopLeft(find.byType(InviteCodeField)) + const Offset(4, 4));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump();
    for (final letter in ['A', 'B', 'C']) {
      expect(find.text(letter), findsOneWidget);
    }
    expect(code.isComplete, isFalse);
    // Goes on at the end, wherever the user has tapped.
    expect(code.selection, const TextSelection.collapsed(offset: 3));
    code.selection = const TextSelection.collapsed(offset: 0);
    expect(code.selection, const TextSelection.collapsed(offset: 3));

    await tester.enterText(find.byType(TextField), 'abcd-2345');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(code.text, 'ABCD2345');
    expect(code.isComplete, isTrue);
    expect(isSent, isTrue);
    expect(find.bySemanticsLabel('Invite code'), findsOneWidget);
  });

  testWidgets('can be copied, and so can the link', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    const link = 'https://toban.jeremydix.com/join/ABCD2345';
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: InviteDialog((
          code: 'ABCD2345',
          link: Uri.parse(link),
          expires: DateTime(2027, 1, 5),
        )),
      ),
    ));
    await tester.tap(find.byTooltip('Copy code'));
    await tester.pump();
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.tap(find.text('Copy link'));
    await tester.pump();
    expect(find.byTooltip('Copy code'), findsOneWidget);
    expect(find.text('Copied'), findsOneWidget);
    expect(copied, ['ABCD-2345', link]);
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
