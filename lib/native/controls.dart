import 'dart:async';

import 'package:flutter/material.dart';

import 'native_view.dart';

// All of these are for iPhones only, see [hasNativeControls]. The pages use the
// widgets in lib/widgets/adaptive.dart, which pick the right ones. Symbols are
// the names from Apple's SF Symbols.

class NativeSwitch extends StatelessWidget {
  const NativeSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;

  /// Has to be done once the change is saved, or could not be. Until then the
  /// switch stays where the user put it, afterwards it shows [value] again.
  final Future<void> Function(bool value) onChanged;

  /// What VoiceOver reads out.
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        // Room for the widest one so far. It sits at the right end.
        width: 70,
        height: 36,
        child: NativeView(
          id: 'toban/switch',
          state: {...nativeColors(context), 'on': value, 'label': label},
          onEvent: (on) => onChanged(on as bool),
        ),
      );
}

typedef NativeOption = ({String title, String? symbol});

class NativeButton extends StatelessWidget {
  /// A round one with a symbol.
  const NativeButton.symbol(
    String this.symbol, {
    super.key,
    required this.label,
    required VoidCallback this.onPressed,
    this.prominent = false,
  })  : options = const [],
        onChosen = null,
        wide = false;

  /// A round one that opens a menu.
  const NativeButton.menu(
    String this.symbol, {
    super.key,
    required this.label,
    required this.options,
    required ValueChanged<int> this.onChosen,
    this.prominent = false,
  })  : onPressed = null,
        wide = false;

  /// One with a word on it, as wide as that word or as the room there is.
  const NativeButton.text({
    super.key,
    required this.label,
    required VoidCallback this.onPressed,
    this.prominent = false,
    this.wide = false,
  })  : symbol = null,
        options = const [],
        onChosen = null;

  final String? symbol;

  /// The text on it, or what VoiceOver reads out if it has a [symbol].
  final String label;

  /// Filled with the colour of the app, for the main thing to do on a page.
  final bool prominent;

  final bool wide;
  final VoidCallback? onPressed;
  final List<NativeOption> options;
  final ValueChanged<int>? onChosen;

  /// The font and size that NativeControls.swift uses.
  double _textWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontFamily: 'CupertinoSystemText',
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: Directionality.of(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final height = symbol != null && prominent ? 56.0 : (wide ? 50.0 : 44.0);
    return SizedBox(
      height: height,
      width: symbol != null
          ? height
          : wide
              ? double.infinity
              : _textWidth(context).ceilToDouble() + 32,
      child: NativeView(
        id: 'toban/button',
        changesItself: false,
        state: {
          ...nativeColors(context, prominent: prominent),
          'label': label,
          if (symbol == null) 'title': label else 'symbol': symbol,
          'prominent': prominent,
          'options': [
            for (final option in options)
              {'title': option.title, 'symbol': option.symbol},
          ],
        },
        onEvent: (chosen) {
          // Not awaited: what a button starts can take as long as the user
          // stays on the page it opens.
          if (chosen is int) {
            onChosen?.call(chosen);
          } else {
            onPressed?.call();
          }
        },
      ),
    );
  }
}

/// Floats above the page, which has to go on underneath: use it with
/// [Scaffold.extendBody].
class NativeTabBar extends StatelessWidget {
  const NativeTabBar({
    super.key,
    required this.tabs,
    required this.chosen,
    required this.onChosen,
  });

  final List<({String title, String symbol})> tabs;
  final int chosen;
  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) => SizedBox(
        // Apple's height above a home indicator. The floating bar needs 62, also
        // on iPhones without one.
        height: 49 + MediaQuery.viewPaddingOf(context).bottom.clamp(20, 34),
        child: NativeView(
          id: 'toban/tabs',
          state: {
            ...nativeColors(context),
            'items': [
              for (final tab in tabs) {'title': tab.title, 'symbol': tab.symbol},
            ],
            'chosen': chosen,
          },
          onEvent: (index) => onChosen(index as int),
        ),
      );
}
