import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/widgets/adaptive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final loc = AppLocalizationsEn();

  Future<void> pump(
      WidgetTester tester, Widget Function(BuildContext) build) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: Builder(builder: build))),
    ));
    await tester.pumpAndSettle();
  }

  group('a question', () {
    bool? answer;
    Future<void> ask(WidgetTester tester) async {
      answer = null;
      await pump(
        tester,
        (context) => TextButton(
          onPressed: () async =>
              answer = await confirm(context, title: 'Really?'),
          child: const Text('Ask'),
        ),
      );
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
    }

    for (final yes in [true, false]) {
      testWidgets('is answered with $yes', (tester) async {
        await ask(tester);
        expect(find.text('Really?'), findsOneWidget);
        await tester.tap(find.text(yes ? loc.confirm : loc.cancel));
        await tester.pumpAndSettle();
        expect(answer, yes);
      });
    }
  });

  testWidgets('the email for a new password', (tester) async {
    String? email;
    await pump(
      tester,
      (context) => TextButton(
        onPressed: () async => email = await askForText(context,
            title: 'Forgot',
            message: 'Your email',
            hint: loc.email,
            action: 'Send'),
        child: const Text('Ask'),
      ),
    );
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ann@example.com');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(email, 'ann@example.com');
  });

  testWidgets('a choice counts once it is confirmed', (tester) async {
    final picked = <int>[];
    await pump(
      tester,
      (context) => TextButton(
        onPressed: () => pickOne<int>(
          context,
          title: 'Number',
          choices: const [
            (value: 10, label: 'Ten', hint: null),
            (value: 20, label: 'Twenty', hint: 'More'),
          ],
          chosen: 20,
          onChosen: picked.add,
        ),
        child: const Text('Pick'),
      ),
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ten'));
    await tester.pump();
    expect(picked, isEmpty);
    await tester.tap(find.text(loc.confirm));
    await tester.pumpAndSettle();
    expect(picked, [10]);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
