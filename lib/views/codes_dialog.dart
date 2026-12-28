import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/session.dart';
import '../l10n/app_localizations.dart';
import '../user_auth/auth_flow.dart';
import '../utils/busy.dart';
import '../widgets/qr_code.dart';

/// Sets up an authenticator app with [secret], checks that it worked, and then
/// shows the recovery codes.
class CodesDialog extends StatefulWidget {
  const CodesDialog({super.key, required this.secret, required this.address});

  final String secret;
  final Uri address;

  @override
  State<CodesDialog> createState() => _CodesDialogState();
}

class _CodesDialogState extends State<CodesDialog> {
  final _code = TextEditingController();
  String? _problem;
  List<String>? _recovery;

  /// What has been copied, to say so on the button. A message at the bottom of
  /// the page would be behind this dialog.
  String? _copied;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final loc = AppLocalizations.of(context)!;
    try {
      final recovery =
          await runWithSpinner(context, () => Session.confirmCodes(_code.text));
      if (mounted) setState(() => _recovery = recovery);
    } catch (e) {
      debugPrint('Setting up the codes failed: $e');
      if (mounted) setState(() => _problem = authErrorMessage(e, loc));
    }
  }

  Future<void> _openApp() async {
    final loc = AppLocalizations.of(context)!;
    var isOpen = false;
    try {
      isOpen =
          await launchUrl(widget.address, mode: LaunchMode.externalApplication);
    } on PlatformException catch (e) {
      debugPrint('Opening the authenticator app failed: $e');
    }
    if (mounted) setState(() => _problem = isOpen ? null : loc.codes_no_app);
  }

  Widget _copyButton(String label, String text) {
    final loc = AppLocalizations.of(context)!;
    return TextButton.icon(
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: text));
        if (mounted) setState(() => _copied = text);
      },
      icon: Icon(_copied == text ? Icons.check : Icons.copy, size: 18),
      label: Text(_copied == text ? loc.copied : label),
    );
  }

  List<Widget> _setUp(AppLocalizations loc) {
    final colors = Theme.of(context).colorScheme;
    return [
      Text(loc.codes_scan),
      const SizedBox(height: 16),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: QrCode('${widget.address}'),
      ),
      const SizedBox(height: 8),
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton.icon(
          onPressed: _openApp,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(loc.codes_open),
        ),
        _copyButton(loc.codes_copy, widget.secret),
      ]),
      const SizedBox(height: 8),
      // Not opened right away: the keyboard would hide what to scan.
      CodeField(controller: _code, autofocus: false, onSubmitted: _confirm),
      if (_problem != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_problem!, style: TextStyle(color: colors.error)),
        ),
    ];
  }

  List<Widget> _recoveryCodes(List<String> codes, AppLocalizations loc) => [
        Text(loc.recovery_codes_text),
        const SizedBox(height: 16),
        SelectionArea(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 24,
            runSpacing: 8,
            children: [
              for (final code in codes)
                Text(code,
                    style: const TextStyle(
                        fontSize: 17,
                        fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _copyButton(loc.copy, codes.join('\n')),
      ];

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final recovery = _recovery;
    return PopScope(
      // Whoever goes back here has not saved them yet.
      canPop: recovery == null,
      child: AlertDialog(
        title: Text(recovery == null ? loc.codes : loc.recovery_codes),
        scrollable: true,
        content: SizedBox(
          width: 400,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              children: recovery == null
                  ? _setUp(loc)
                  : _recoveryCodes(recovery, loc)),
        ),
        actions: recovery == null
            ? [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(loc.cancel)),
                TextButton(onPressed: _confirm, child: Text(loc.confirm)),
              ]
            : [
                TextButton(
                    // (maybePop would ask PopScope.)
                    onPressed: () => Navigator.pop(context),
                    child: Text(loc.done)),
              ],
      ),
    );
  }
}
