import 'package:flutter/material.dart';

/// Runs [action] behind a modal spinner and always takes that spinner down
/// again, whether the action succeeds or throws.
///
/// The spinner is removed by route rather than with `Navigator.pop`: Android's
/// back button can dismiss it early, and a pop would then close whichever page
/// happens to be on top instead.
Future<T> runWithSpinner<T>(
  BuildContext context,
  Future<T> Function() action,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final spinner = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const Center(child: CircularProgressIndicator()),
  );
  navigator.push(spinner);
  try {
    return await action();
  } finally {
    if (spinner.isActive) navigator.removeRoute(spinner);
  }
}
