import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../native/controls.dart';
import '../native/native_view.dart';
import '../native/overlays.dart';

// What the pages use for bars, buttons and questions: Apple's own controls on
// iPhones, Flutter's everywhere else.

/// A button in a [pageBar].
class BarButton extends StatelessWidget {
  const BarButton.icon({
    super.key,
    required IconData this.icon,
    required String this.symbol,
    required this.label,
    required this.onPressed,
  }) : raised = false;

  const BarButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.raised = false,
  })  : icon = null,
        symbol = null;

  final IconData? icon;

  /// The one of Apple's symbols that goes with [icon].
  final String? symbol;

  /// The text on it. With an [icon], VoiceOver reads it out on iPhones.
  final String label;
  final VoidCallback onPressed;

  /// Stands out more. On iPhones they are all glass.
  final bool raised;

  @override
  Widget build(BuildContext context) {
    final symbol = this.symbol;
    if (hasNativeControls(context)) {
      return Center(
        child: symbol != null
            ? NativeButton.symbol(symbol, label: label, onPressed: onPressed)
            : NativeButton.text(label: label, onPressed: onPressed),
      );
    }
    if (icon != null) {
      return IconButton(onPressed: onPressed, icon: Icon(icon));
    }
    if (raised) {
      return ElevatedButton(onPressed: onPressed, child: Text(label));
    }
    return TextButton(onPressed: onPressed, child: Text(label));
  }
}

/// The bar at the top of a page.
AppBar pageBar(
  BuildContext context, {
  required Widget title,
  List<BarButton> actions = const [],
  ShapeBorder? shape,
}) {
  if (!hasNativeControls(context)) {
    return AppBar(
      shape: shape,
      title: title,
      actions: [
        ...actions,
        // Ends a word where the cards below end. Icons bring their own room.
        if (actions.isNotEmpty && actions.last.icon == null)
          SizedBox(width: actions.last.raised ? 10 : 4),
      ],
    );
  }

  const margin = 16.0;
  final canGoBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
  return AppBar(
    title: title,
    // Given explicitly, it stays like that when the page is scrolled.
    backgroundColor: Theme.of(context).colorScheme.surface,
    scrolledUnderElevation: 0,
    // The glass has a shadow.
    clipBehavior: Clip.none,
    automaticallyImplyLeading: false,
    leadingWidth: margin + 44,
    leading: canGoBack
        ? Padding(
            padding: const EdgeInsetsDirectional.only(start: margin),
            child: BarButton.icon(
              icon: Icons.arrow_back,
              symbol: 'chevron.backward',
              label: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.maybePop(context),
            ),
          )
        : null,
    // With an extra child instead, the title would not be in the middle.
    actions: actions,
    actionsPadding: const EdgeInsetsDirectional.only(end: margin),
  );
}

/// What a list has to leave free at its end, so that its last row can be moved
/// out from under the round button of the page.
double roomForButton(BuildContext context) =>
    56 +
    2 * kFloatingActionButtonMargin +
    MediaQuery.viewPaddingOf(context).bottom;

/// The main thing to do on a page with a form.
class MainButton extends StatelessWidget {
  const MainButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (hasNativeControls(context)) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: NativeButton.text(
            label: label, onPressed: onPressed, prominent: true, wide: true),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        splashColor: colors.onPrimary.withValues(alpha: 0.25),
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          width: double.infinity,
          height: 45,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 17),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks whether to really do something.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  String? action,
}) async {
  final loc = AppLocalizations.of(context)!;
  if (hasNativeControls(context)) {
    final answer = await showNativeAlert(
      context,
      title: title,
      message: message,
      cancel: loc.cancel,
      action: action ?? loc.confirm,
      destructive: true,
    );
    return answer != null;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title,
          // A question on its own is a long title.
          style: message == null ? const TextStyle(fontSize: 20) : null),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(loc.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action ?? loc.confirm),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Asks for an email address. Null if the user cancels.
Future<String?> askForEmail(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final loc = AppLocalizations.of(context)!;
  if (hasNativeControls(context)) {
    return showNativeAlert(
      context,
      title: title,
      message: message,
      cancel: loc.cancel,
      action: action,
      hint: loc.email,
    );
  }
  var email = '';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message),
          const SizedBox(height: 20),
          TextField(
            autofocus: true,
            onChanged: (text) => email = text,
            decoration: InputDecoration(
              hintText: loc.email,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(loc.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, email),
          child: Text(action),
        ),
      ],
    ),
  );
}

/// One of several things to pick, with a [hint] on what it does.
typedef Choice<T> = ({T value, String label, String? hint});

/// Lets the user pick one of [choices] and passes it to [onChosen]. On iPhones
/// they come up in a menu next to the widget of [context].
Future<void> pickOne<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
  required T? chosen,
  required void Function(T value) onChosen,
}) async {
  if (hasNativeControls(context)) {
    final index = choices.indexWhere((choice) => choice.value == chosen);
    final opened = await showNativeMenu(
      context,
      options: [
        for (final choice in choices) (title: choice.label, hint: choice.hint),
      ],
      chosen: index == -1 ? null : index,
      onChosen: (index) => onChosen(choices[index].value),
    );
    if (opened || !context.mounted) return;
  }

  final withHints = choices.any((choice) => choice.hint != null);
  final value = await showDialog<T>(
    context: context,
    builder: (context) {
      var selected = chosen;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(title,
              style: withHints ? null : const TextStyle(fontSize: 20)),
          actions: [
            RadioGroup<T>(
              groupValue: selected,
              onChanged: (value) => setState(() => selected = value),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final choice in choices)
                    RadioListTile<T>(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28)),
                      title: Text(choice.label),
                      subtitle: choice.hint == null
                          ? null
                          : Text(choice.hint!,
                              style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      Theme.of(context).colorScheme.outline)),
                      value: choice.value,
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, selected),
              child: Text(AppLocalizations.of(context)!.confirm),
            ),
          ],
        ),
      );
    },
  );
  if (value != null) onChosen(value);
}
