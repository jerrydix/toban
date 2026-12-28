@TestOn('vm')
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chores/data/session.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/user_auth/wrapper.dart';
import 'package:chores/views/profile.dart';
import 'package:chores/views/settings.dart' show Settings;
import 'package:chores/widgets/dashboard_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'server.dart';

// The page for the user's own account. See data_test.dart for how to run it.

/// Somebody who picks [file], or changes their mind.
class _Gallery extends ImagePickerPlatform {
  Uint8List? file;

  @override
  Future<XFile?> getImageFromSource(
          {required ImageSource source,
          ImagePickerOptions options = const ImagePickerOptions()}) async =>
      file == null ? null : XFile.fromData(file!);
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  final gallery = ImagePickerPlatform.instance = _Gallery();
  late TestServer server;
  setUpAll(() async => server = await TestServer.start());
  tearDownAll(() => server.stop());
  setUp(() => server.newDevice());

  // A photo as phones store it: 64 by 32 and lying on its side, with a note to
  // turn it and one on where it was taken. Red above blue when turned.
  final photo = base64Decode(
      '/9j/4AAQSkZJRgABAQAASABIAAD/4QCORXhpZgAATU0AKgAAAAgAAwESAAMAAAABAAYA'
      'AIdpAAQAAAABAAAAMoglAAQAAAABAAAAUAAAAAAAAqACAAQAAAABAAAAQKADAAQAAAAB'
      'AAAAIAAAAAAAAgABAAIAAAACTgAAAAACAAUAAAADAAAAbgAAAAAAAAAwAAAAAQAAAAYA'
      'AAABAAAAAAAAAGT/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAA'
      'ABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAIABAAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEB'
      'AAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFB'
      'BhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZH'
      'SElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeo'
      'qaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/E'
      'AB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAEC'
      'dwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJico'
      'KSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKT'
      'lJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp'
      '6vLz9PX29/j5+v/bAEMADw8PDw8PGg8PGiQaGhokMSQkJCQxPjExMTExPks+Pj4+Pj5L'
      'S0tLS0tLS1paWlpaWmlpaWlpdnZ2dnZ2dnZ2dv/bAEMBEhMTHhweNBwcNHtURVR7e3t7'
      'e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e3t7e//dAAQA'
      'BP/aAAwDAQACEQMRAD8Aw6KKK8w+4CiiigDGooor9LPz4KKKKAP/0MOiiivMPuAooooA'
      'xqKKK/Sz8+CiiigD/9k=');

  testWidgets('a photo becomes a small square, the right way up',
      (tester) async {
    final square = await squarePicture(photo);
    expect(latin1.decode(square), isNot(contains('Exif')));
    final image =
        (await (await ui.instantiateImageCodec(square)).getNextFrame()).image;
    expect((image.width, image.height), (384, 384));
    final pixels = (await image.toByteData())!;
    (int, int) redAndBlue(int x, int y) {
      final at = (y * image.width + x) * 4;
      return (pixels.getUint8(at), pixels.getUint8(at + 2));
    }

    for (final x in [20, 360]) {
      final (red, blue) = redAndBlue(x, 60);
      expect(red > 200 && blue < 60, isTrue, reason: 'above at $x: $red, $blue');
      final (red2, blue2) = redAndBlue(x, 320);
      expect(red2 < 60 && blue2 > 200, isTrue,
          reason: 'below at $x: $red2, $blue2');
    }
  });

  test('initials', () {
    for (final (name, initials) in [
      ('Ann', 'A'),
      ('ann  maria smith ', 'AS'),
      ('Émile Zola', 'ÉZ'),
      ('', ''),
    ]) {
      expect(ProfilePicture.initials(name), initials);
    }
  });

  testWidgets('change name, picture and password', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final ann = await server.other('Ann');
    await ann.create(unique('Flat'), const [
      {
        'name': 'Kitchen',
        'tasks': [
          {'name': 'Dishes'},
        ]
      },
    ]);
    await Session.signIn(email: ann.email, password: password);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Wrapper(),
    ));
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await waitFor(tester, find.byType(DashboardView));
    expect(
        find.descendant(
            of: find.byTooltip(loc.settings), matching: find.text('A')),
        findsOneWidget);
    await tester.tap(find.byTooltip(loc.settings));
    await waitFor(tester, find.byType(Settings));
    await tester.tap(find.text(ann.email));
    await waitFor(tester, find.byType(ProfilePage));

    await tester.tap(find.text(loc.name));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.enterText(find.byType(TextField), ' Anna Smith ');
    await tester.tap(find.text(loc.save));
    await waitFor(tester, find.text('Anna Smith'));
    await waitFor(tester, find.text('AS'));

    // Nothing picked, then something that is no picture, then a picture.
    await tester.tap(find.text(loc.picture_add));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(SnackBar), findsNothing);
    gallery.file = utf8.encode('no picture');
    await tester.tap(find.text(loc.picture_add));
    await waitFor(tester, find.text(loc.picture_unusable));
    expect(Session.picture.value, isNull);
    gallery.file = photo;
    await tester.tap(find.text(loc.picture_add));
    await waitFor(tester, find.text(loc.picture_choose));
    expect(find.byType(Image), findsWidgets);
    await tester.tap(find.text(loc.picture_remove));
    await waitFor(tester, find.text(loc.picture_add));

    await tester.tap(find.text(loc.change_pw));
    await waitFor(tester, find.byType(AlertDialog));
    final fields = find.byType(TextFormField);
    Future<void> submit(String old, String next, String repeated) async {
      await tester.enterText(fields.at(0), old);
      await tester.enterText(fields.at(1), next);
      await tester.enterText(fields.at(2), repeated);
      await tester.tap(find.text(loc.save));
    }

    await submit(password, 'another-one', 'another-two');
    await waitFor(tester, find.text(loc.pw_mismatch));
    await submit('wrong-one', 'another-one', 'another-one');
    await waitFor(tester, find.text(loc.pw_wrong));
    await submit(password, 'another-one', 'another-one');
    await waitFor(tester, find.byType(AlertDialog), gone: true);
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(Session.current!.name, 'Anna Smith');

    // Now it is another device that does the same.
    await server.admin.collection('users').update(ann.id, body: {
      'password': 'another-two',
      'passwordConfirm': 'another-two',
    });
    await tester.tap(find.text(loc.change_pw));
    await waitFor(tester, find.byType(AlertDialog));
    await submit('another-one', 'another-three', 'another-three');
    await waitFor(tester, find.byType(LoginPage));
    await waitFor(tester, find.byType(AlertDialog), gone: true);
    expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  });
}
