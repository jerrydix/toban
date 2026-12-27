import 'dart:async';

import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/user_auth/auth_flow.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/pages/signup.dart';
import 'package:chores/utils/busy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';

void main() {
  // What a real server answers is covered by test/backend/data_test.dart.
  test('unexpected errors do not show their insides', () {
    final loc = AppLocalizationsEn();
    expect(authErrorMessage(StateError('x'), loc), loc.something_wrong);
    expect(
        authErrorMessage(
            ClientException(statusCode: 500, response: {'status': 500}), loc),
        loc.something_wrong);
    // A proxy answering while the server behind it is down.
    expect(authErrorMessage(ClientException(statusCode: 502), loc),
        loc.no_connection);
  });

  group('runWithSpinner', () {
    late BuildContext pageContext;
    Future<void> pumpPage(WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: Text('root')));
      Navigator.of(tester.element(find.text('root'))).push(MaterialPageRoute(
          builder: (context) {
        pageContext = context;
        return const Text('page');
      }));
      await tester.pumpAndSettle();
    }

    testWidgets('takes the spinner down after success and failure',
        (tester) async {
      await pumpPage(tester);
      for (final fails in [false, true]) {
        final work = Completer<int>();
        final result = runWithSpinner(pageContext, () => work.future);
        final check = fails
            ? expectLater(result, throwsStateError)
            : expectLater(result, completion(1));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        fails ? work.completeError(StateError('x')) : work.complete(1);
        await tester.pumpAndSettle();
        await check;
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('page'), findsOneWidget);
      }
    });

    testWidgets('does not close the page when back closed the spinner first',
        (tester) async {
      await pumpPage(tester);
      final work = Completer<void>();
      final result = runWithSpinner(pageContext, () => work.future);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      work.complete();
      await result;
      await tester.pumpAndSettle();
      expect(find.text('page'), findsOneWidget);
    });
  });

  for (final (name, page) in [
    ('login', const LoginPage()),
    ('sign-up', const SignUpPage())
  ]) {
    testWidgets('the $name form fits above an open keyboard', (tester) async {
      // Every glyph of the test font is a full square, about twice as wide as
      // real text.
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: page,
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
