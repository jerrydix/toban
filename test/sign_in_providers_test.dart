import 'package:chores/user_auth/widgets/auth_button.dart';
import 'package:chores/user_auth/widgets/provider_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (apple, oidc, names) in [
    (false, false, ['Google', 'GitHub']),
    (true, false, ['Google', 'GitHub', 'Apple']),
    (false, true, ['Google', 'GitHub', 'SSO']),
    (true, true, ['Google', 'GitHub', 'Apple', 'SSO']),
  ]) {
    testWidgets('shows ${names.join(', ')} in one row on a small phone',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            // What the login and sign-up pages leave on each side.
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: ProviderButtons(apple: apple, oidc: oidc),
          ),
        ),
      ));

      final buttons = find.byType(AuthButton);
      expect([for (final b in tester.widgetList<AuthButton>(buttons)) b.name],
          names);
      expect({
        for (var i = 0; i < names.length; i++)
          tester.getCenter(buttons.at(i)).dy
      }, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }
}
