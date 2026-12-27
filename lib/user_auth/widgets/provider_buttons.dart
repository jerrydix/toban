import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../l10n/app_localizations.dart';
import '../auth_flow.dart';
import 'auth_button.dart';

/// The ways to sign in without a password, for the login and sign-up pages.
///
/// The server decides which ones there are, so switching one on there is
/// enough. Takes up no room without any, or while the server is away.
class ProviderButtons extends StatefulWidget {
  final Future<List<Provider>> Function() load;

  const ProviderButtons({super.key, this.load = Session.providers});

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

  Widget _icon(String provider) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondary;
    return switch (provider) {
      'google' => Image.asset('assets/google_logo.png', height: 40),
      // The buttons are dark in the light theme and the other way round.
      'github' => Image.asset(
          theme.brightness == Brightness.light
              ? 'assets/github-mark-white.png'
              : 'assets/github-mark.png',
          height: 40),
      'apple' => Icon(Icons.apple, size: 40, color: color),
      _ => Icon(Icons.key, size: 40, color: color),
    };
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: _providers.isEmpty
            ? const SizedBox(width: double.infinity)
            : Column(children: [
                const _Or(),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: _providers.length > 2 ? 12 : 25,
                  runSpacing: 12,
                  children: [
                    for (final (:id, :name) in _providers)
                      AuthButton(
                        name: name,
                        icon: _icon(id),
                        // Four full-size buttons don't fit next to each other
                        // on a phone.
                        padding: _providers.length > 3 ? 14 : 20,
                        onTap: () =>
                            runAuthFlow(context, () => Session.signInWith(id)),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
              ]),
      );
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
