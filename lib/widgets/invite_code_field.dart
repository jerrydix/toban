import 'package:flutter/material.dart';

import '../data/wg_repository.dart';
import '../l10n/app_localizations.dart';

/// Holds what has been entered of an invite code, and nothing but that: in
/// capitals, and without the dash. It is always continued at the end.
class InviteCodeController extends TextEditingController {
  bool get isComplete => text.length == inviteCodeLength;

  @override
  set value(TextEditingValue entered) {
    final code = enteredCode(entered.text, before: text);
    super.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
      composing: code == entered.text ? entered.composing : TextRange.empty,
    );
  }
}

/// A box for each character of an invite code, with a dash in the middle.
///
/// What people type into is a single field on top of the boxes, which cannot be
/// seen. So the keyboard, pasting and screen readers work as everywhere else.
class InviteCodeField extends StatelessWidget {
  const InviteCodeField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
  });

  final InviteCodeController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;

  static const _height = 52.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      child: Stack(
        children: [
          ExcludeSemantics(
            child: ListenableBuilder(
              listenable: Listenable.merge([controller, focusNode]),
              builder: (context, _) => Row(
                spacing: 6,
                children: [
                  for (var i = 0; i < inviteCodeLength; i++) ...[
                    if (i == inviteCodeLength ~/ 2)
                      const Text('–', style: TextStyle(fontSize: 20)),
                    Expanded(child: _box(context, i)),
                  ],
                ],
              ),
            ),
          ),
          Positioned.fill(child: _field(context)),
        ],
      ),
    );
  }

  Widget _box(BuildContext context, int index) {
    final colors = Theme.of(context).colorScheme;
    final code = controller.text;
    // The last one stays marked once all are full.
    final isNext = focusNode.hasFocus &&
        index == code.length.clamp(0, inviteCodeLength - 1);
    return Container(
      height: _height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isNext ? colors.primary : colors.outline,
          width: isNext ? 2 : 1,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          index < code.length ? code[index] : '',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _field(BuildContext context) {
    return TextSelectionTheme(
      data: const TextSelectionThemeData(
          selectionHandleColor: Colors.transparent),
      child: MergeSemantics(
        child: Semantics(
          label: AppLocalizations.of(context)!.invite_code,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            // Letters and digits side by side, and no suggestions.
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            showCursor: false,
            style: const TextStyle(color: Colors.transparent),
            magnifierConfiguration: TextMagnifierConfiguration.disabled,
            decoration: const InputDecoration(border: InputBorder.none),
            onSubmitted: (_) => onSubmitted(),
          ),
        ),
      ),
    );
  }
}
