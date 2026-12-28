import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'browser.dart';

typedef Account = ({
  String id,
  String name,
  String email,

  /// Whether there is a password to change. Whoever came through Google or the
  /// like has none.
  bool hasPassword,

  /// Whether signing in takes a code from an authenticator app as well.
  bool hasCodes,
  String? wgId,
});

/// Somebody else who can vouch for a user, like Google. [id] is what the
/// server calls it, [name] is for people.
typedef Provider = ({String id, String name});

/// Something on a device that signs the user in once they have unlocked it.
/// [name] says where it is kept, and is empty if that is unknown.
typedef Passkey = ({String id, String name, DateTime created});

/// The password was right, or a provider has vouched for the user, but the
/// server wants to see a code as well: [Session.enterCode].
class CodeNeeded implements Exception {
  const CodeNeeded(this._id);

  final String _id;
}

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
      email: record.get<String>('email'),
      hasPassword: record.get<bool>('hasPassword'),
      hasCodes: record.get<bool>('hasCodes'),
      wgId: wg.isEmpty ? null : wg,
    );
  }

  /// Fires on every change of [current], and sometimes without one.
  static Stream<void> get changes => pb.authStore.onChange;

  static Future<void> signIn(
          {required String email, required String password}) =>
      _firstStep(() => _users.authWithPassword(email, password));

  static Future<void> _firstStep(Future<void> Function() signIn) async {
    try {
      await signIn();
    } on ClientException catch (e) {
      final id = e.response['mfaId'];
      if (e.statusCode == 401 && id is String) throw CodeNeeded(id);
      rethrow;
    }
  }

  /// Finishes a sign-in with a code from the authenticator app, or a recovery
  /// code.
  static Future<void> enterCode(CodeNeeded first, String code) =>
      _enter('codes/sign-in', {'mfaId': first._id, 'code': code});

  static Future<Map<String, dynamic>> _call(String function,
          [Map<String, dynamic> body = const {}]) =>
      pb.send<Map<String, dynamic>>('/api/toban/$function',
          method: 'POST', body: body);

  /// Calls a function in pocketbase/pb_hooks that answers with a session.
  static Future<void> _enter(String function, Map<String, dynamic> body) async {
    final answer = RecordAuth.fromJson(await _call(function, body));
    pb.authStore.save(answer.token, answer.record);
  }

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

  /// The providers that are switched on, in the server's order.
  static Future<List<Provider>> providers() async => [
        for (final p in (await _users.listAuthMethods()).oauth2.providers)
          (id: p.name, name: p.displayName),
      ];

  // Entered at every provider as the place to send people back to.
  static String get _returnUrl =>
      pb.buildURL('/api/toban/signed-in').toString();
  static const _attemptKey = 'sign_in_attempt';

  /// Sends the user to [provider] and signs in with the answer. Throws
  /// [SignInCancelled] if they come back without one.
  ///
  /// If somebody is signed in, this links the provider to their account, and
  /// they can use either from then on.
  ///
  /// On the web this leaves the page. What follows happens when it is opened
  /// again with the answer, see [finishSignIn].
  static Future<void> signInWith(String provider) async {
    final methods = await _users.listAuthMethods();
    final method =
        methods.oauth2.providers.firstWhere((p) => p.name == provider);
    // The server reads the start of this to know where to send the answer.
    final state = '${kIsWeb ? 'web' : 'app'}-${method.state}';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _attemptKey,
        jsonEncode({
          'provider': provider,
          'state': state,
          'verifier': method.codeVerifier,
          'user': current?.id,
        }));

    final url = Uri.parse(method.authURL);
    await finishSignIn(await visitProvider(url.replace(queryParameters: {
      ...url.queryParameters,
      'redirect_uri': _returnUrl,
      'state': state,
      // Otherwise they pick whoever is signed in to the browser without
      // asking, and nobody else could use the app on a shared device.
      if (provider == 'google' || provider == 'github')
        'prompt': 'select_account',
    })));
  }

  /// The address the web app was opened with, if the user has just come back to
  /// it from a provider. The login page passes it on to [finishSignIn], or the
  /// profile page if they were signed in already.
  static Uri? answer;

  /// Whether the user has gone to a provider to link it, and not come back yet.
  static Future<bool> isLinking() async {
    final noted =
        (await SharedPreferences.getInstance()).getString(_attemptKey);
    return noted != null &&
        current != null &&
        (jsonDecode(noted) as Map)['user'] == current!.id;
  }

  /// Signs in with the address the user has come back with.
  static Future<void> finishSignIn(Uri address) async {
    final prefs = await SharedPreferences.getInstance();
    final noted = prefs.getString(_attemptKey);
    await prefs.remove(_attemptKey);
    final attempt = noted == null ? null : jsonDecode(noted) as Map;
    final answer = address.queryParameters;
    // Without this a prepared link could sign somebody in to an account that
    // is not theirs.
    if (attempt == null || answer['state'] != attempt['state']) {
      throw StateError('Nobody on this device asked for this sign-in');
    }
    // Nor may it end up in another account than the one it was meant for.
    if (attempt['user'] != current?.id) {
      throw StateError('Somebody else is signed in by now');
    }
    if (answer['error'] == 'access_denied') throw const SignInCancelled();
    final code = answer['code'];
    if (code == null) throw StateError('The provider said ${answer['error']}');
    await _firstStep(() => _users.authWithOAuth2Code(
        attempt['provider'] as String,
        code,
        attempt['verifier'] as String,
        _returnUrl));
  }

  /// Signs in with a passkey, which also says whose it is. Throws
  /// [SignInCancelled] if the user changes their mind, like the next two.
  static Future<void> signInWithPasskey() async =>
      _enter('passkeys/sign-in', await _passkey('use', 'sign-in'));

  /// Creates an account that has a passkey instead of a password.
  static Future<void> signUpWithPasskey(
          {required String name, required String email}) async =>
      _enter('passkeys/sign-up',
          await _passkey('create', 'sign-up', {'name': name, 'email': email}));

  static Future<void> addPasskey() async =>
      _call('passkeys/add', await _passkey('create', 'add'));

  static Future<Map<String, dynamic>> _passkey(String action, String goal,
      [Map<String, dynamic> body = const {}]) async {
    final options = await _call('passkeys/ask-to-$goal', body);
    final answer = await askForPasskey(pb.buildURL('/'), {action: options});
    final error = answer['error'];
    if (error == 'cancelled') throw const SignInCancelled();
    if (error != null) throw PasskeyRefused('$error');
    return answer;
  }

  /// Those of the user, the oldest first.
  static Future<List<Passkey>> passkeys() async => [
        for (final record
            in await pb.collection('passkeys').getFullList(sort: 'created'))
          (
            id: record.id,
            name: record.get<String>('name'),
            created: DateTime.parse(record.get<String>('created')).toLocal(),
          ),
      ];

  static Future<void> removePasskey(Passkey passkey) =>
      pb.collection('passkeys').delete(passkey.id);

  static Future<void> requestPasswordReset(String email) =>
      _users.requestPasswordReset(email);

  static void signOut() {
    _show(null);
    pb.authStore.clear();
  }

  /// Housemates see the new name as well.
  static Future<void> rename(String name) async =>
      _keep(await _users.update(current!.id, body: {'name': name}));

  /// The time in which this device's token is no longer valid, but a new one is
  /// on its way.
  static bool _changingPassword = false;

  /// Signs out all other devices, as they only know the old password.
  static Future<void> changePassword(
      {required String from, required String to}) async {
    _changingPassword = true;
    try {
      await _enter('password', {'oldPassword': from, 'password': to});
    } finally {
      _changingPassword = false;
    }
    reconnect();
  }

  /// Gets a new secret for an authenticator app: as text, and as an address that
  /// opens the app or goes into a QR code. Nothing changes before
  /// [confirmCodes].
  static Future<({String secret, Uri address})> startCodes() async {
    final answer = await _call('codes/start');
    return (
      secret: answer['secret'] as String,
      address: Uri.parse(answer['uri'] as String),
    );
  }

  /// Has the server ask for codes from now on, as [code] shows that the app is
  /// set up. Returns the recovery codes, which cannot be seen again.
  static Future<List<String>> confirmCodes(String code) async {
    final answer = await _call('codes/confirm', {'code': code});
    _note({'hasCodes': true});
    return [for (final each in answer['recovery'] as List) each as String];
  }

  static Future<void> stopCodes(String code) async {
    await _call('codes/stop', {'code': code});
    _note({'hasCodes': false});
  }

  static Future<List<RecordModel>> _links() =>
      pb.collection('_externalAuths').getFullList(
          filter: pb.filter('recordRef = {:user}', {'user': current!.id}));

  /// The ids of the providers the user can sign in with.
  static Future<Set<String>> linkedProviders() async =>
      {for (final link in await _links()) link.get<String>('provider')};

  static Future<void> unlink(String provider) async {
    for (final link in await _links()) {
      if (link.get<String>('provider') != provider) continue;
      await pb.collection('_externalAuths').delete(link.id);
    }
  }

  // The picture on this device, which can be an older one than the account says
  // until the new one has arrived.
  static final _picture = ValueNotifier<Uint8List?>(null);
  static String _pictureFile = '';
  static const _pictureKey = 'picture';

  /// The user's picture, if they have chosen one.
  static ValueListenable<Uint8List?> get picture => _picture;

  /// Changes the picture to [png], or removes it.
  static Future<void> setPicture(Uint8List? png) async {
    final id = current!.id;
    final record = png == null
        ? await _users.update(id, body: {'picture': null})
        : await _users.update(id, files: [
            http.MultipartFile.fromBytes('picture', png,
                filename: 'picture.png')
          ]);
    if (current?.id != id) return;
    _show(png, record.get<String>('picture'));
    _keep(record);
  }

  /// Brings back the picture from the last time, so that it is there before the
  /// server has answered.
  static Future<void> rememberPicture() async {
    final noted =
        (await SharedPreferences.getInstance()).getString(_pictureKey);
    if (current == null || noted == null) return _show(null);
    try {
      final copy = jsonDecode(noted) as Map;
      _pictureFile = copy['file'] as String;
      _picture.value = base64Decode(copy['data'] as String);
    } catch (_) {
      _show(null);
    }
  }

  /// Gets the picture that the account names, unless it is here already.
  /// Without a connection the old one stays until the next try.
  static Future<void> _loadPicture() async {
    final record = pb.authStore.record;
    final file = record?.get<String>('picture') ?? '';
    if (record == null || file == _pictureFile) return;
    if (file.isEmpty) return _show(null);
    final client = pb.httpClientFactory();
    try {
      // Nobody else gets to see it, so opening the file takes a key.
      final key = await pb.files.getToken();
      final answer =
          await client.get(pb.files.getURL(record, file, token: key));
      if (answer.statusCode != 200) return;
      // They may have signed out or chosen another one in the meantime.
      final now = pb.authStore.record;
      if (now?.id != record.id || now!.get<String>('picture') != file) return;
      _show(answer.bodyBytes, file);
    } catch (e) {
      debugPrint('Loading the picture failed: $e');
    } finally {
      client.close();
    }
  }

  static void _show(Uint8List? picture, [String file = '']) {
    _pictureFile = file;
    _picture.value = picture;
    SharedPreferences.getInstance().then((prefs) => picture == null
        ? prefs.remove(_pictureKey)
        : prefs.setString(_pictureKey,
            jsonEncode({'file': file, 'data': base64Encode(picture)})));
  }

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
      if (e.response['status'] == 401 &&
          pb.authStore.token == token &&
          !_changingPassword) {
        signOut();
      }
    }
  }

  /// Keeps [current] up to date with what happens on other devices, until the
  /// subscription is cancelled.
  static StreamSubscription<void> follow() {
    final id = current!.id;
    // Finds out whether the session is really over, and ends it here too.
    onTokenRefused = renew;
    return watch(['users/$id'], () => _users.getOne(id)).listen(
      (record) {
        _keep(record);
        _loadPicture();
      },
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
  static void movedTo(String? wgId) => _note({'wg': wgId ?? ''});

  static void _note(Map<String, dynamic> changes) {
    final record = pb.authStore.record;
    if (record == null) return;
    _keep(RecordModel.fromJson({...record.toJson(), ...changes}));
  }

  static void _keep(RecordModel record) {
    // The answer may be for somebody who has signed out by now.
    if (current?.id != record.id) return;
    pb.authStore.save(pb.authStore.token, record);
  }
}
