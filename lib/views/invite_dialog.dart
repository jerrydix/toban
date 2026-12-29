import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/backend.dart';
import '../data/wg_repository.dart';
import '../l10n/app_localizations.dart';
import '../utils/busy.dart';
import '../widgets/adaptive.dart';
import '../widgets/qr_code.dart';

/// Shows the code that lets others move in with the user.
Future<void> showInvite(BuildContext context) async {
  final invite = await _load(context);
  if (invite == null || !context.mounted) return;
  await showDialog<void>(
      context: context, builder: (context) => InviteDialog(invite));
}

/// Null if there is none, which the user then knows.
Future<Invite?> _load(BuildContext context, {bool renew = false}) async {
  final loc = AppLocalizations.of(context)!;
  final showError = messageTo(context);
  try {
    return await runWithSpinner(
        context, () => WgRepository.invite(renew: renew));
  } on InviteRefusal {
    showError(loc.invite_full);
  } catch (e) {
    debugPrint('Loading the invite failed: $e');
    showError(isUnreachable(e) ? loc.no_connection : loc.something_wrong);
  }
  return null;
}

class InviteDialog extends StatefulWidget {
  const InviteDialog(this.invite, {super.key});

  final Invite invite;

  @override
  State<InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<InviteDialog> {
  late Invite _invite = widget.invite;

  /// What has been copied, to say so on the button. A message at the bottom of
  /// the page would be behind this dialog.
  String? _copied;

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _copied = text);
  }

  Future<void> _renew() async {
    final loc = AppLocalizations.of(context)!;
    final isSure = await confirm(context,
        title: loc.invite_new_t,
        message: loc.invite_new_text,
        action: loc.invite_new);
    if (!isSure || !mounted) return;
    final invite = await _load(context, renew: true);
    if (!mounted) return;
    // The message why there is none is at the bottom of the page.
    if (invite == null) return Navigator.pop(context);
    setState(() {
      _invite = invite;
      _copied = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final code = readableCode(_invite.code);
    final link = '${_invite.link}';
    final expires =
        MaterialLocalizations.of(context).formatShortDate(_invite.expires);
    return AlertDialog(
      title: Text(loc.invite),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(loc.invite_text),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: QrCode(link),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SelectionArea(
                      child: Text(code,
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(letterSpacing: 2)),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _copy(code),
                  tooltip: _copied == code ? loc.copied : loc.invite_copy,
                  color: theme.colorScheme.primary,
                  icon: Icon(_copied == code ? Icons.check : Icons.copy,
                      size: 20),
                ),
              ],
            ),
            Text(loc.invite_until(expires),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.center, children: [
              TextButton.icon(
                onPressed: () => _copy(link),
                icon:
                    Icon(_copied == link ? Icons.check : Icons.link, size: 18),
                label: Text(_copied == link ? loc.copied : loc.invite_link),
              ),
              TextButton.icon(
                onPressed: _renew,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(loc.invite_new),
              ),
            ]),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(loc.done)),
      ],
    );
  }
}
