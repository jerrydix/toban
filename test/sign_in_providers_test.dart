import 'package:chores/data/session.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/user_auth/widgets/auth_button.dart';
import 'package:chores/user_auth/widgets/provider_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// What the buttons do is covered by test/backend/provider_test.dart.
void main() {
  Future<void> pump(WidgetTester tester, List<Provider> providers) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Padding(
          // What the login and sign-up pages leave on each side.
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: ProviderButtons(load: () async => providers),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  const all = [
    (id: 'google', name: 'Google'),
    (id: 'github', name: 'GitHub'),
    (id: 'oidc', name: 'House login'),
    (id: 'apple', name: 'Apple'),
  ];
  for (var count = 1; count <= all.length; count++) {
    testWidgets('$count fit in one row on a small phone', (tester) async {
      await pump(tester, all.sublist(0, count));
      final buttons = find.byType(AuthButton);
      expect([for (final b in tester.widgetList<AuthButton>(buttons)) b.name],
          [for (final p in all.sublist(0, count)) p.name]);
      expect({
        for (var i = 0; i < count; i++) tester.getCenter(buttons.at(i)).dy
      }, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without any there is no "or" either', (tester) async {
    await pump(tester, all);
    await pump(tester, const []);
    // The state outlives the second pump, so start over.
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const []);
    expect(find.byType(Divider), findsNothing);
    expect(tester.getSize(find.byType(ProviderButtons)).height, 0);
  });
}
