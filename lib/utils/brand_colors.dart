import 'package:flutter/material.dart';

/// The red of the logo. Too light to put small white text on, which is why the
/// scheme below uses a darker one for buttons.
const kBrandRed = Color(0xffe5484d);

/// The colours of the web app and of older Android phones. From Android 12 on,
/// the app takes on the colours of the phone instead.
///
/// The red of the logo and the cream of the app icon. The web pages next to the
/// app (web/legal.css), its loading screen (web/index.html) and the iPhone app
/// (iphone/toban/Assets.xcassets) use the same ones, so change them together.
ColorScheme brandScheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(seedColor: kBrandRed, brightness: brightness);
  return switch (brightness) {
    Brightness.light => base.copyWith(
        primary: const Color(0xffc2343a),
        onPrimary: Colors.white,
        primaryContainer: const Color(0xffc2343a),
        onPrimaryContainer: Colors.white,
        secondary: const Color(0xff4d3b2f),
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xfffbe0bd),
        onSecondaryContainer: const Color(0xff43301f),
        // Done: a ring that is complete.
        tertiary: const Color(0xff4a7a35),
        onTertiary: Colors.white,
        surface: const Color(0xfffffaf3),
        onSurface: const Color(0xff231a14),
        onSurfaceVariant: const Color(0xff57483d),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xfffff5e8),
        surfaceContainer: const Color(0xfffcf2e5),
        surfaceContainerHigh: const Color(0xfff6e7d4),
        surfaceContainerHighest: const Color(0xfff0e0cb),
        outline: const Color(0xff87756a),
        outlineVariant: const Color(0xffdccbb9),
        surfaceTint: const Color(0xffc98a4b),
      ),
    Brightness.dark => base.copyWith(
        primary: const Color(0xfff26b6e),
        onPrimary: const Color(0xff2b0205),
        primaryContainer: const Color(0xffc2343a),
        onPrimaryContainer: Colors.white,
        secondary: const Color(0xffe9d0b5),
        onSecondary: const Color(0xff3b2a1b),
        secondaryContainer: const Color(0xff3c3029),
        onSecondaryContainer: const Color(0xfffbe6cf),
        tertiary: const Color(0xff9fce85),
        onTertiary: const Color(0xff15380a),
        surface: const Color(0xff181210),
        onSurface: const Color(0xfff1e5db),
        onSurfaceVariant: const Color(0xffd5c4b7),
        surfaceContainerLowest: const Color(0xff120d0b),
        surfaceContainerLow: const Color(0xff201916),
        surfaceContainer: const Color(0xff251d19),
        surfaceContainerHigh: const Color(0xff302722),
        surfaceContainerHighest: const Color(0xff3b312b),
        outline: const Color(0xff9e8d81),
        outlineVariant: const Color(0xff50443b),
        surfaceTint: const Color(0xffe9d0b5),
      ),
  };
}
