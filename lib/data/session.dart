import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';

typedef Account = ({String id, String name, String? wgId});

/// Who is signed in on this device, and which WG they live in.
///
/// Kept on the device, so the app opens on the right page without asking the
/// server first. [follow] and the changes made in WgRepository keep it current.
class Session {
  Session._();

  static RecordService get _users => pb.collection('users');

  /// Null while nobody is signed in.
  static Account? get current {
    final store = pb.authStore;
    final record = store.record;
    if (record == null || !store.isValid) return null;
    final wg = record.get<String>('wg');
    return (
      id: record.id,
      name: record.get<String>('name'),
      wgId: wg.isEmpty ? null : wg,
    );
  }

  /// Fires on every change of [current], and sometimes without one.
  static Stream<void> get changes => pb.authStore.onChange;

  static Future<void> signIn(
          {required String email, required String password}) =>
      _users.authWithPassword(email, password);

  /// Creates an account and signs in with it. The server fills in a missing
  /// [name] from the email address.
  static Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    await _users.create(body: {
      'name': name,
      'email': email,
      'password': password,
      'passwordConfirm': password,
    });
    await signIn(email: email, password: password);
  }

  // TODO(phase 3): phones need the way through the system browser and back,
  // see docs/pocketbase-migration.md.
  static Future<void> signInWith(String provider) =>
      _users.authWithOAuth2(provider, launchUrl);

  static Future<void> requestPasswordReset(String email) =>
      _users.requestPasswordReset(email);

  static void signOut() => pb.authStore.clear();

  /// Extends the session, which otherwise ends a year after signing in. Signs
  /// out when the server no longer accepts it, for example because the account
  /// is gone or its password was changed.
  static Future<void> renew() async {
    final token = pb.authStore.token;
    if (current == null) return;
    try {
      // Not _users.authRefresh(): that one saves the answer even if the user
      // has signed out in the meantime, and so would sign them in again.
      final answer = RecordAuth.fromJson(await pb.send<Map<String, dynamic>>(
          '/api/collections/users/auth-refresh',
          method: 'POST'));
      if (pb.authStore.token == token) {
        pb.authStore.save(answer.token, answer.record);
      }
    } on ClientException catch (e) {
      debugPrint('Renewing the session failed: $e');
      // Checked in the body: a proxy in front of the server has 401s as well.
      if (e.response['status'] == 401 && pb.authStore.token == token) signOut();
    }
  }

  /// Keeps [current] up to date with what happens on other devices, until the
  /// subscription is cancelled.
  static StreamSubscription<void> follow() {
    final id = current!.id;
    return watch('users/$id', () => _users.getOne(id)).listen(
      _keep,
      // Already logged. What is stored on the device stays valid.
      onError: (_) {},
    );
  }

  /// Asks the server once what [follow] would have reported.
  static Future<void> refresh() async {
    final id = current?.id;
    if (id != null) _keep(await _users.getOne(id));
  }

  /// Notes a move the server has just confirmed, without waiting for it to
  /// come back as a live change.
  static void movedTo(String? wgId) {
    final record = pb.authStore.record;
    if (record == null) return;
    _keep(RecordModel.fromJson({...record.toJson(), 'wg': wgId ?? ''}));
  }

  static void _keep(RecordModel record) {
    // The answer may be for somebody who has signed out by now.
    if (current?.id != record.id) return;
    pb.authStore.save(pb.authStore.token, record);
  }
}
