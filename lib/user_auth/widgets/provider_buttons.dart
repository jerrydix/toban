import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/browser.dart';
import '../../data/session.dart';
import '../../l10n/app_localizations.dart';
import '../auth_flow.dart';
import 'auth_button.dart';

/// The ways to sign in without a password, for the login and sign-up pages.
///
/// The server decides which providers there are, so switching one on there is
/// enough. Only passkeys are always there, unless the browser is too old.
class ProviderButtons extends StatefulWidget {
  final Future<List<Provider>> Function() load;
  final VoidCallback onPasskey;

  const ProviderButtons(
      {super.key, this.load = Session.providers, required this.onPasskey});

  @override
  State<ProviderButtons> createState() => _ProviderButtonsState();
}

class _ProviderButtonsState extends State<ProviderButtons> {
  /// Kept, so that the sign-up page opens with the buttons already in place.
  static List<Provider> _known = const [];

  List<Provider> _providers = _known;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final providers = await widget.load();
      _known = providers;
      if (mounted) setState(() => _providers = providers);
    } catch (e) {
      debugPrint('Loading the sign-in providers failed: $e');
      if (mounted) _retry = Timer(const Duration(seconds: 5), _load);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSecondary;
    final count = _providers.length + (hasPasskeys ? 1 : 0);
    // More than three full-size buttons don't fit next to each other on a phone.
    final (size, padding) = switch (count) {
      <= 3 => (40.0, 20.0),
      4 => (40.0, 14.0),
      _ => (32.0, 11.0),
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: count == 0
          ? const SizedBox(width: double.infinity)
          : Column(children: [
              const _Or(),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: count > 4 ? 10 : (count > 2 ? 12 : 25),
                runSpacing: 12,
                children: [
                  // First, as the others move in once the server has answered.
                  if (hasPasskeys)
                    AuthButton(
                      name: AppLocalizations.of(context)!.passkey,
                      icon: Icon(passkeyIcon, size: size, color: color),
                      padding: padding,
                      onTap: widget.onPasskey,
                    ),
                  for (final (:id, :name) in _providers)
                    AuthButton(
                      name: name,
                      icon: ProviderIcon(id, size: size, color: color),
                      padding: padding,
                      onTap: () =>
                          runAuthFlow(context, () => Session.signInWith(id)),
                    ),
                ],
              ),
              const SizedBox(height: 20),
            ]),
    );
  }
}

const passkeyIcon = Icons.fingerprint;

/// The logo of the provider with this [id].
class ProviderIcon extends StatelessWidget {
  final String id;
  final double size;

  /// What text next to it would have. Google's logo has its own colours.
  final Color color;

  const ProviderIcon(this.id,
      {super.key, required this.size, required this.color});

  @override
  Widget build(BuildContext context) => switch (id) {
        'google' => Image.asset('assets/google_logo.png', height: size),
        'github' => Image.asset(
            ThemeData.estimateBrightnessForColor(color) == Brightness.light
                ? 'assets/github-mark-white.png'
                : 'assets/github-mark.png',
            height: size),
        'apple' => Icon(Icons.apple, size: size, color: color),
        _ => Icon(Icons.key, size: size, color: color),
      };
}

class _Or extends StatelessWidget {
  const _Or();

  @override
  Widget build(BuildContext context) {
    final color =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5);
    final line = Expanded(child: Divider(thickness: 0.5, color: color));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(AppLocalizations.of(context)!.or,
              style: TextStyle(color: color)),
        ),
        line,
      ]),
    );
  }
}
