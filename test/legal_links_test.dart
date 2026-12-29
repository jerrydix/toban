import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/widgets/legal_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('German pages for German, English ones for everybody else', () {
    const server = 'https://toban.jeremydix.com';
    expect('${legalPage('privacy', const Locale('de'))}',
        '$server/privacy.html#de');
    expect(
        '${legalPage('terms', const Locale('ru'))}', '$server/terms.html#en');
  });

  testWidgets('fit on a narrow phone in every language', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final locale in AppLocalizations.supportedLocales) {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: LegalLinks()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(InkWell), findsNWidgets(2));
    }
  });
}
