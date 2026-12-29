import 'package:chores/data/backend.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';

/// The address of web/privacy.html or web/terms.html. Both have English and
/// German on one page.
Uri legalPage(String name, Locale locale) => Uri.parse(
    '$backendUrl/$name.html#${locale.languageCode == 'de' ? 'de' : 'en'}');

/// The privacy policy and the terms, for the pages that can create an account.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    Widget link(String text, String page) => InkWell(
          onTap: () =>
              launchUrl(legalPage(page, Localizations.localeOf(context))),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: Text(text, style: style),
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          link(loc.privacy_policy, 'privacy'),
          Text('·', style: style),
          link(loc.terms, 'terms'),
        ],
      ),
    );
  }
}
