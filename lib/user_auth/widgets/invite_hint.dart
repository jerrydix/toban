import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/browser.dart';
import '../../data/wg_repository.dart';
import '../../l10n/app_localizations.dart';

/// Tells somebody who has opened the link of an invite how to go on: here, or in
/// the app if they have it. Empty for everybody else.
class InviteHint extends StatelessWidget {
  const InviteHint({super.key});

  @override
  Widget build(BuildContext context) {
    final code = openedInvite;
    if (code == null) return const SizedBox.shrink();
    final loc = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: [
        Text(loc.invited, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(loc.invited_app(readableCode(code)),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant)),
        if (kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
          TextButton(
            // Also in iphone/toban/Info.plist.
            onPressed: () => launchUrl(
                Uri.parse('com.jeremydix.toban://join/$code'),
                webOnlyWindowName: '_self'),
            child: Text(loc.invited_iphone),
          ),
      ]),
    );
  }
}
