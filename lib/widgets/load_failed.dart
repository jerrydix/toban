import 'package:flutter/material.dart';

import '../data/backend.dart';
import '../l10n/app_localizations.dart';

/// Shown in place of content that could not be loaded.
class LoadFailed extends StatelessWidget {
  final Object? error;

  /// Left out where the page tries again by itself.
  final VoidCallback? onRetry;

  const LoadFailed({super.key, required this.error, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final offline = error != null && isUnreachable(error!);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(offline ? loc.no_connection : loc.something_wrong),
          if (onRetry != null)
            IconButton(icon: const Icon(Icons.refresh), onPressed: onRetry),
        ],
      ),
    );
  }
}
