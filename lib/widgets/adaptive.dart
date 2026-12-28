import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

// What the pages share for bars, buttons and questions.

/// A button in a [pageBar].
class BarButton extends StatelessWidget {
  const BarButton.icon({
    super.key,
    required Widget this.icon,
    required this.label,
    required this.onPressed,
  }) : raised = false;

  const BarButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.raised = false,
  }) : icon = null;

  final Widget? icon;

  /// The text on it. With an [icon], what it says when pointed at or read out.
  final String label;
  final VoidCallback onPressed;

  /// Stands out more.
  final bool raised;

  @override
  Widget build(BuildContext context) {
    if (icon != null) {
      return IconButton(onPressed: onPressed, tooltip: label, icon: icon!);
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

/// A page with text that can be selected.
///
/// Only from when it is on top for the first time. On the web, it can be opened
/// together with a page above it. It is then not laid out, and a [SelectionArea]
/// would fail to find its way around.
class SelectablePage extends StatefulWidget {
  const SelectablePage({super.key, required this.child});

  final Widget child;

  @override
  State<SelectablePage> createState() => _SelectablePageState();
}

class _SelectablePageState extends State<SelectablePage> {
  bool _wasOnTop = false;

  @override
  Widget build(BuildContext context) {
    _wasOnTop = _wasOnTop || (ModalRoute.isCurrentOf(context) ?? true);
    return _wasOnTop ? SelectionArea(child: widget.child) : widget.child;
  }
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

/// Prepares a message for when something goes wrong. The page of [context] may
/// be gone by then.
void Function(String text) messageTo(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  return (text) => messenger
    ..hideCurrentSnackBar() // one is enough when several things fail
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Asks whether to really do something.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  String? action,
}) async {
  final loc = AppLocalizations.of(context)!;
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

/// Asks for a line of text. Null if the user cancels.
Future<String?> askForText(
  BuildContext context, {
  required String title,
  String? message,
  required String hint,
  required String action,
  String initial = '',
}) async {
  final loc = AppLocalizations.of(context)!;
  var text = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message != null) ...[
            Text(message),
            const SizedBox(height: 20),
          ],
          TextFormField(
            autofocus: true,
            initialValue: initial,
            onChanged: (value) => text = value,
            onFieldSubmitted: (value) => Navigator.pop(context, value),
            decoration: InputDecoration(
              hintText: hint,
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
          onPressed: () => Navigator.pop(context, text),
          child: Text(action),
        ),
      ],
    ),
  );
}

/// One of several things to pick, with a [hint] on what it does.
typedef Choice<T> = ({T value, String label, String? hint});

/// Lets the user pick one of [choices] and passes it to [onChosen].
Future<void> pickOne<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
  required T? chosen,
  required void Function(T value) onChosen,
}) async {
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
