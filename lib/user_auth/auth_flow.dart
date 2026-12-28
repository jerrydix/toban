import 'package:flutter/material.dart';
import 'package:pocketbase/pocketbase.dart';

import '../data/backend.dart';
import '../data/browser.dart';
import '../data/session.dart';
import '../l10n/app_localizations.dart';
import '../utils/busy.dart';
import '../widgets/adaptive.dart';
import 'widgets/form_container.dart';

/// The text to show when signing in, or changing how to, has failed.
String authErrorMessage(Object error, AppLocalizations loc) {
  if (isUnreachable(error)) return loc.no_connection;
  if (error case PasskeyRefused(:final reason)) {
    return switch (reason) {
      'exists' => loc.passkey_exists,
      'unsupported' => loc.passkey_unsupported,
      _ => loc.something_wrong,
    };
  }
  if (error is! ClientException) return loc.something_wrong;
  // From the functions in pocketbase/pb_hooks.
  final reason = switch (error.response['result']) {
    'linked_elsewhere' => loc.linked_elsewhere,
    'unknown_passkey' => loc.passkey_unknown,
    'wrong_code' => loc.code_wrong,
    'too_many_codes' => loc.code_wait,
    'sign_in_again' => loc.code_too_late,
    _ => null,
  };
  if (reason != null) return reason;

  // What is wrong with which field, if the server says so. Signing in with a
  // wrong password is the one case where it deliberately does not.
  final fields = error.response['data'];
  // There is no form to correct after signing in with a provider.
  final isProvider = error.url?.path.endsWith('/auth-with-oauth2') ?? false;
  if (!isProvider && fields is Map && fields.isNotEmpty) {
    final MapEntry(key: field, value: problem) = fields.entries.first;
    final code = problem is Map ? problem['code'] : null;
    if (field == 'email' && code == 'validation_not_unique') {
      return loc.email_taken;
    }
    if (field == 'password' && code == 'validation_min_text_constraint') {
      return loc.password_short;
    }
    if (field == 'oldPassword') return loc.pw_wrong;
    if (field == 'email') return loc.email_invalid;
    if (field == 'password' || field == 'identity') return loc.wrong_login;
    return loc.something_wrong;
  }
  // The only form where it does not say more.
  final isLogin = error.url?.path.endsWith('/auth-with-password') ?? false;
  return isLogin && error.statusCode == 400
      ? loc.wrong_login
      : loc.something_wrong;
}

/// Runs one sign-in or sign-up attempt behind a spinner.
///
/// Everything needed from [context] is captured up front. A successful sign-in
/// makes Wrapper swap the calling page out right away, so by the time [signIn]
/// returns that page can already be gone.
Future<void> runAuthFlow(
  BuildContext context,
  Future<void> Function() signIn,
) async {
  final navigator = Navigator.of(context);
  final showError = messageTo(context);
  final loc = AppLocalizations.of(context)!;
  // What went wrong last time would otherwise stay after it worked.
  ScaffoldMessenger.of(context).hideCurrentSnackBar();

  try {
    await runWithSpinner(context, signIn);
  } on SignInCancelled {
    return;
  } on CodeNeeded catch (first) {
    final isIn = context.mounted &&
        await askForCode(context,
            title: loc.code_t, use: (code) => Session.enterCode(first, code));
    if (!isIn) return;
  } catch (e) {
    debugPrint('Sign-in failed: $e');
    showError(authErrorMessage(e, loc));
    return; // Stay on the page so the user can correct and retry.
  }

  // Unwind to the root route, where Wrapper lives: it has already seen the new
  // session and shows WGSelection or NavBar.
  navigator.popUntil((route) => route.isFirst);
}

/// Asks for a code from the authenticator app, or a recovery code, until [use]
/// takes it. False if the user gives up.
Future<bool> askForCode(
  BuildContext context, {
  required String title,
  String? action,
  required Future<void> Function(String code) use,
}) async =>
    await showDialog<bool>(
      context: context,
      // A tap beside it would throw away the first half of a sign-in.
      barrierDismissible: false,
      builder: (_) => _CodeDialog(title: title, action: action, use: use),
    ) ??
    false;

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.title, this.action, required this.use});

  final String title;
  final String? action;
  final Future<void> Function(String code) use;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  bool _isRecovery = false;
  String? _problem;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    final loc = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context)!;
    try {
      await runWithSpinner(context, () => widget.use(_code.text));
      if (route.isCurrent) navigator.pop(true);
    } catch (e) {
      debugPrint('The code was not accepted: $e');
      if (mounted) setState(() => _problem = authErrorMessage(e, loc));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_isRecovery ? loc.code_recovery_text : loc.code_text),
            const SizedBox(height: 20),
            CodeField(
              // Another one, or the keyboard would stay as it is.
              key: ValueKey(_isRecovery),
              controller: _code,
              isRecovery: _isRecovery,
              onSubmitted: _use,
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_problem!, style: TextStyle(color: colors.error)),
              ),
            if (!_isRecovery)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextButton(
                  onPressed: () => setState(() {
                    _isRecovery = true;
                    _problem = null;
                    _code.clear();
                  }),
                  child: Text(loc.code_recovery),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(loc.cancel)),
        TextButton(
            onPressed: _use, child: Text(widget.action ?? loc.confirm)),
      ],
    );
  }
}

/// For the six digits of an authenticator app, or a recovery code.
class CodeField extends StatelessWidget {
  const CodeField({
    super.key,
    required this.controller,
    this.isRecovery = false,
    this.autofocus = true,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool isRecovery;
  final bool autofocus;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) => FormContainer(
        controller: controller,
        hintText:
            isRecovery ? 'abcde-fghjk' : AppLocalizations.of(context)!.code,
        autofocus: autofocus,
        inputType:
            isRecovery ? TextInputType.visiblePassword : TextInputType.number,
        autofillHints: isRecovery ? null : const [AutofillHints.oneTimeCode],
        onFieldSubmitted: (_) => onSubmitted(),
      );
}
