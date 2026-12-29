import 'dart:async';

import 'package:chores/app_router.dart';
import 'package:chores/data/browser.dart';
import 'package:chores/data/session.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations.dart';
import 'package:chores/member_manager.dart';
import 'package:chores/user_auth/pages/login.dart';
import 'package:chores/views/wg_selection.dart';
import 'package:chores/widgets/adaptive.dart';
import 'package:chores/widgets/navigation_bar.dart';
import 'package:flutter/material.dart';

/// Shows the page that fits the session: login, joining a WG or the WG itself.
///
/// The only place that decides this. Signing in, joining or leaving just change
/// the session, here or on another device, and this follows.
class Wrapper extends StatefulWidget {
  const Wrapper({super.key, required this.router, required this.tab});

  final AppRouter router;

  /// What to show of the WG.
  final Place tab;

  @override
  State<Wrapper> createState() => _WrapperState();
}

class _WrapperState extends State<Wrapper> {
  Account? _account;
  StreamSubscription<void>? _changes;
  StreamSubscription<void>? _following;

  @override
  void initState() {
    super.initState();
    _changes = Session.changes.listen((_) {
      if (!mounted) return;
      setState(_sync);
      widget.router.check();
    });
    _sync();
    Session.renew();
    if (_account != null && Session.answer != null) _finishLinking();
  }

  /// Back from a provider while signed in: they were linking it on their
  /// profile page, which goes on with it.
  Future<void> _finishLinking() async {
    if (!await Session.isLinking()) {
      Session.answer = null; // nobody here asked for it
    } else if (mounted) {
      widget.router.open(Place.profile);
    }
  }

  @override
  void dispose() {
    _changes?.cancel();
    _following?.cancel();
    super.dispose();
  }

  void _sync() {
    final next = Session.current;
    if (next?.id != _account?.id) {
      // Signed out or switched account: drop the cached household with the
      // session, also from the device.
      if (_account != null) {
        MemberManager.instance.reset();
        WgRepository.forget();
        // The settings may still be open: it can happen at any time, for
        // example after a new password was set on another device.
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      _following?.cancel();
      _following = next == null ? null : Session.follow();
    }
    _account = next;
    MemberManager.instance.useWg(next?.wgId);
    if (next?.wgId != null && openedInvite != null) _refuseInvite();
  }

  /// They have opened the link of an invite, but cannot live in two places.
  void _refuseInvite() {
    openedInvite = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      messageTo(context)(AppLocalizations.of(context)!.invite_elsewhere);
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account == null) return const LoginPage();
    if (account.wgId == null) return const WGSelection();
    // Keyed by WG so switching to another one loads it from scratch.
    return NavBar(key: ValueKey(account.wgId), tab: widget.tab);
  }
}
