import 'package:flutter/material.dart';

class AuthButton extends StatelessWidget {
  /// Read out by screen readers and shown on hover; the button is only an icon.
  final String name;
  final Widget icon;
  final double padding;
  final VoidCallback onTap;

  const AuthButton({
    super.key,
    required this.name,
    required this.icon,
    required this.onTap,
    this.padding = 20,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: name,
      child: Material(
        color: colors.secondary,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          splashColor: colors.surfaceTint.withValues(alpha: 0.75),
          enableFeedback: true,
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.all(padding),
            decoration: BoxDecoration(
              border: Border.all(color: colors.primary),
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: icon,
          ),
        ),
      ),
    );
  }
}
