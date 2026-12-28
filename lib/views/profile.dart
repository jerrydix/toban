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

/// The user's own account: their picture, their name and how they sign in.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Provider> _providers = const [];
  Set<String> _linked = const {};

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
        if (!mounted) return;
        return setState(() {
          _providers = providers;
          _linked = linked;
        });
      } catch (e) {
        debugPrint('Loading the linked accounts failed: $e');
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
    final grey = Theme.of(context).colorScheme.onSurfaceVariant;
    if (!_linked.contains(provider.id)) {
      return TextButton(
        onPressed: () => _changeLinks(() => Session.signInWith(provider.id)),
        child:
            Text(loc.link, semanticsLabel: '${loc.link}: ${provider.name}'),
      );
    }
    return TextButton(
      // Grey, as the main colour is red already.
      style: TextButton.styleFrom(
          foregroundColor: grey, disabledForegroundColor: grey),
      onPressed: canUnlink ? () => _unlink(provider) : null,
      child: Text(canUnlink ? loc.unlink : loc.linked,
          semanticsLabel: canUnlink
              ? '${loc.unlink}: ${provider.name}'
              : null),
    );
  }

  Widget _links(Account account, AppLocalizations loc) {
    final colors = Theme.of(context).colorScheme;
    // Whoever has no password needs at least one of them.
    final linked = _providers.where((p) => _linked.contains(p.id)).length;
    final canUnlink = account.hasPassword || linked > 1;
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
                  ]),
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
