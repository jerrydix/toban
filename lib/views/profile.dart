import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/browser.dart';
import '../data/session.dart';
import '../l10n/app_localizations.dart';
import '../user_auth/auth_flow.dart';
import '../user_auth/widgets/form_container.dart';
import '../user_auth/widgets/provider_buttons.dart';
import '../utils/busy.dart';
import '../widgets/adaptive.dart';
import 'codes_dialog.dart';

/// The user's own account: their picture, their name and how they sign in.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Provider> _providers = const [];
  Set<String> _linked = const {};

  /// Null until the server has answered.
  List<Passkey>? _passkeys;

  @override
  void initState() {
    super.initState();
    // On the web, linking leaves the app and comes back to a new copy of it.
    final answer = Session.answer;
    Session.answer = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (answer != null && mounted) {
        await _changeLinks(() => Session.finishSignIn(answer));
      }
      await _loadLinks();
    });
  }

  /// The page is complete without them, so nobody is told if this fails.
  Future<void> _loadLinks() async {
    while (mounted) {
      try {
        final providers = await Session.providers();
        final linked = await Session.linkedProviders();
        final passkeys = await Session.passkeys();
        if (!mounted) return;
        return setState(() {
          _providers = providers;
          _linked = linked;
          _passkeys = passkeys;
        });
      } catch (e) {
        debugPrint('Loading the ways to sign in failed: $e');
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
  }

  /// Runs [change] behind a spinner. Says so if it does not work.
  Future<void> _save(Future<void> Function() change,
      {String Function(Object error)? problem}) async {
    final showError = messageTo(context);
    final loc = AppLocalizations.of(context)!;
    try {
      await runWithSpinner(context, change);
    } on SignInCancelled {
      return;
    } catch (e) {
      debugPrint('Changing the profile failed: $e');
      showError(problem?.call(e) ?? loc.not_saved);
    }
  }

  Future<void> _changeLinks(Future<void> Function() change) {
    final loc = AppLocalizations.of(context)!;
    return _save(() async {
      await change();
      final linked = await Session.linkedProviders();
      if (mounted) setState(() => _linked = linked);
    }, problem: (e) => authErrorMessage(e, loc));
  }

  Future<void> _changePasskeys(Future<void> Function() change) {
    final loc = AppLocalizations.of(context)!;
    return _save(() async {
      await change();
      final passkeys = await Session.passkeys();
      if (mounted) setState(() => _passkeys = passkeys);
    }, problem: (e) => authErrorMessage(e, loc));
  }

  Future<void> _removePasskey(Passkey passkey) async {
    final loc = AppLocalizations.of(context)!;
    final sure = await confirm(context,
        title: loc.passkey_remove_t,
        message: loc.passkey_remove_text,
        action: loc.picture_remove);
    if (sure && mounted) {
      await _changePasskeys(() => Session.removePasskey(passkey));
    }
  }

  Future<void> _setUpCodes() async {
    final loc = AppLocalizations.of(context)!;
    await _save(() async {
      final (:secret, :address) = await Session.startCodes();
      if (!mounted) return;
      // Not awaited, or the spinner would stay on top of it.
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CodesDialog(secret: secret, address: address),
      ).ignore();
    }, problem: (e) => authErrorMessage(e, loc));
  }

  Future<void> _stopCodes() {
    final loc = AppLocalizations.of(context)!;
    return askForCode(context,
        title: loc.codes_off_t, action: loc.codes_off, use: Session.stopCodes);
  }

  Future<void> _choosePicture() async {
    final showError = messageTo(context);
    final loc = AppLocalizations.of(context)!;
    final Uint8List picture;
    try {
      final file = await ImagePicker().pickImage(
          source: ImageSource.gallery, requestFullMetadata: false);
      if (file == null) return;
      picture = await squarePicture(await file.readAsBytes());
    } catch (e) {
      debugPrint('Reading the picture failed: $e');
      return showError(loc.picture_unusable);
    }
    if (mounted) await _save(() => Session.setPicture(picture));
  }

  Future<void> _rename() async {
    final loc = AppLocalizations.of(context)!;
    final old = Session.current!.name;
    final name = await askForText(context,
        title: loc.name, hint: loc.name, action: loc.save, initial: old);
    if (name == null || name.trim().isEmpty || name.trim() == old) return;
    if (mounted) await _save(() => Session.rename(name.trim()));
  }

  Future<void> _unlink(Provider provider) async {
    final loc = AppLocalizations.of(context)!;
    final sure = await confirm(context,
        title: loc.unlink_t(provider.name),
        message: loc.unlink_text(provider.name),
        action: loc.unlink);
    if (sure && mounted) {
      await _changeLinks(() => Session.unlink(provider.id));
    }
  }

  Widget _linkButton(Provider provider, bool canUnlink, AppLocalizations loc) {
    if (!_linked.contains(provider.id)) {
      return TextButton(
        onPressed: () => _changeLinks(() => Session.signInWith(provider.id)),
        child:
            Text(loc.link, semanticsLabel: '${loc.link}: ${provider.name}'),
      );
    }
    return TextButton(
      style: _grey,
      onPressed: canUnlink ? () => _unlink(provider) : null,
      child: Text(canUnlink ? loc.unlink : loc.linked,
          semanticsLabel: canUnlink
              ? '${loc.unlink}: ${provider.name}'
              : null),
    );
  }

  /// Whether there is another way to sign in if one of these goes.
  bool _canDoWithoutOne(Account account) =>
      account.hasPassword ||
      _providers.where((p) => _linked.contains(p.id)).length +
              (_passkeys?.length ?? 0) >
          1;

  Widget _codes(Account account, AppLocalizations loc) => ListTile(
        leading: const Icon(Icons.pin_outlined),
        title: Text(loc.codes),
        subtitle: Text(account.hasCodes ? loc.codes_on : loc.codes_desc),
        trailing: TextButton(
          style: account.hasCodes ? _grey : null,
          onPressed: account.hasCodes ? _stopCodes : _setUpCodes,
          child: Text(account.hasCodes ? loc.codes_off : loc.codes_set_up,
              semanticsLabel: '${loc.codes}: '
                  '${account.hasCodes ? loc.codes_off : loc.codes_set_up}'),
        ),
      );

  Widget _passkeyList(
      List<Passkey> passkeys, Account account, AppLocalizations loc) {
    final canRemove = _canDoWithoutOne(account);
    final dates = MaterialLocalizations.of(context);
    String name(Passkey passkey) =>
        passkey.name.isEmpty ? loc.passkey : passkey.name;
    return _Section(title: loc.passkeys, children: [
      for (final passkey in passkeys)
        ListTile(
          leading: const Icon(passkeyIcon),
          title: Text(name(passkey)),
          subtitle: Text(
              loc.passkey_added(dates.formatShortDate(passkey.created))),
          trailing: canRemove
              ? TextButton(
                  style: _grey,
                  onPressed: () => _removePasskey(passkey),
                  child: Text(loc.picture_remove,
                      semanticsLabel:
                          '${loc.picture_remove}: ${name(passkey)}'),
                )
              : null,
        ),
      if (hasPasskeys)
        ListTile(
          leading: const Icon(Icons.add),
          title: Text(loc.passkey_add),
          subtitle: passkeys.isEmpty ? Text(loc.passkey_desc) : null,
          onTap: () => _changePasskeys(Session.addPasskey),
        ),
    ]);
  }

  /// For taking something away: the main colour is red already.
  ButtonStyle get _grey {
    final grey = Theme.of(context).colorScheme.onSurfaceVariant;
    return TextButton.styleFrom(
        foregroundColor: grey, disabledForegroundColor: grey);
  }

  Widget _links(Account account, AppLocalizations loc) {
    final colors = Theme.of(context).colorScheme;
    final canUnlink = _canDoWithoutOne(account);
    return _Section(title: loc.linked_accounts, children: [
      for (final provider in _providers)
        ListTile(
          leading: ProviderIcon(provider.id, size: 26, color: colors.onSurface),
          title: Text(provider.name),
          trailing: _linkButton(provider, canUnlink, loc),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return StreamBuilder<void>(
      stream: Session.changes,
      builder: (context, _) {
        final account = Session.current;
        // Signed out, and about to be closed for that.
        if (account == null) return const Scaffold();
        return Scaffold(
          appBar: pageBar(context, title: Text(loc.profile)),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                    16, 24, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
                children: [
                  Center(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: _choosePicture,
                        excludeFromSemantics: true, // the button does the same
                        child: const ProfilePicture(size: 128),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder(
                    valueListenable: Session.picture,
                    builder: (context, picture, _) => Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        FilledButton.tonal(
                            onPressed: _choosePicture,
                            child: Text(picture == null
                                ? loc.picture_add
                                : loc.picture_choose)),
                        if (picture != null)
                          TextButton(
                              onPressed: () =>
                                  _save(() => Session.setPicture(null)),
                              child: Text(loc.picture_remove)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _Section(children: [
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(loc.name),
                      subtitle: Text(account.name),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: _rename,
                    ),
                    ListTile(
                      leading: const Icon(Icons.mail_outline),
                      title: Text(loc.email),
                      subtitle: Text(account.email),
                    ),
                    if (account.hasPassword)
                      ListTile(
                        leading: const Icon(Icons.password),
                        title: Text(loc.change_pw),
                        onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) => const PasswordDialog()),
                      ),
                    _codes(account, loc),
                  ]),
                  if (_passkeys case final passkeys?
                      when hasPasskeys || passkeys.isNotEmpty)
                    _passkeyList(passkeys, account, loc),
                  if (_providers.isNotEmpty) _links(account, loc),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(title!, style: TextStyle(color: colors.primary)),
        ),
      Material(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    ]);
  }
}

/// The user's picture in a circle, or their initials.
class ProfilePicture extends StatelessWidget {
  const ProfilePicture({super.key, required this.size});

  final double size;

  /// Of the first and the last name.
  static String initials(String name) {
    final names = name.trim().split(RegExp(r'\s+'));
    return [names.first, if (names.length > 1) names.last]
        .map((name) => name.characters.firstOrNull?.toUpperCase() ?? '')
        .join();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return StreamBuilder<void>(
      stream: Session.changes,
      builder: (context, _) => ValueListenableBuilder(
        valueListenable: Session.picture,
        builder: (context, picture, _) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          clipBehavior: Clip.antiAlias,
          decoration:
              BoxDecoration(shape: BoxShape.circle, color: colors.primary),
          child: picture != null
              ? Image.memory(picture,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium)
              : ExcludeSemantics(
                  child: Text(
                    initials(Session.current?.name ?? ''),
                    // Part of the picture, which does not grow with the text.
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                        color: colors.onPrimary,
                        fontSize: size * 0.4,
                        height: 1,
                        fontWeight: FontWeight.w600),
                  ),
                ),
        ),
      ),
    );
  }
}

/// The middle of a picture as a small square: the right way up, and without
/// what else is in the file, like where it was taken.
@visibleForTesting
Future<Uint8List> squarePicture(Uint8List file) async {
  const side = 384;
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(file),
    // Large photos would take up a lot of memory in full.
    getTargetSize: (width, height) => width < height
        ? const ui.TargetImageSize(width: 2 * side)
        : const ui.TargetImageSize(height: 2 * side),
  );
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  // Not left to the decoder either: browsers do not make small ones larger.
  final size = Size(image.width.toDouble(), image.height.toDouble());
  final whole = Offset.zero & Size.square(side.toDouble());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    // Behind pictures one can see through.
    ..drawColor(Colors.white, BlendMode.src)
    ..drawImageRect(
        image,
        Alignment.center
            .inscribe(Size.square(size.shortestSide), Offset.zero & size),
        whole,
        Paint()..filterQuality = FilterQuality.medium);
  final square = await recorder.endRecording().toImage(side, side);
  image.dispose();
  final png = await square.toByteData(format: ui.ImageByteFormat.png);
  square.dispose();
  return png!.buffer.asUint8List();
}

/// Asks for the old and the new password, and stays open until it has worked.
class PasswordDialog extends StatefulWidget {
  const PasswordDialog({super.key});

  @override
  State<PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<PasswordDialog> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _repeated = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _repeated.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final loc = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context)!;
    if (_new.text != _repeated.text) {
      return setState(() => _problem = loc.pw_mismatch);
    }
    try {
      await runWithSpinner(context,
          () => Session.changePassword(from: _old.text, to: _new.text));
      // Signing out closes everything, so it can be gone already.
      if (route.isCurrent) navigator.pop();
    } catch (e) {
      debugPrint('Changing the password failed: $e');
      if (mounted) setState(() => _problem = authErrorMessage(e, loc));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(loc.change_pw),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: AutofillGroup(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (controller, hint, kind) in [
              (_old, loc.pw_current, AutofillHints.password),
              (_new, loc.pw_new, AutofillHints.newPassword),
              (_repeated, loc.pw_repeat, AutofillHints.newPassword),
            ]) ...[
              FormContainer(
                controller: controller,
                hintText: hint,
                isPasswordField: true,
                autofillHints: [kind],
                onFieldSubmitted:
                    controller == _repeated ? (_) => _save() : null,
              ),
              const SizedBox(height: 10),
            ],
            Text(_problem ?? loc.pw_other_devices,
                style: TextStyle(
                    color: _problem == null
                        ? colors.onSurfaceVariant
                        : colors.error)),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(loc.cancel)),
        TextButton(onPressed: _save, child: Text(loc.save)),
      ],
    );
  }
}
