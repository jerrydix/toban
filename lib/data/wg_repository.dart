import 'dart:convert';

import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/task_state.dart';
import 'backend.dart';
import 'session.dart';

/// Why nobody can move in: the WG is full, or there is none for the code. The
/// names are what the server calls it.
enum InviteRefusal implements Exception { full, missing }

/// What lets others move in with the user: a code to type, and a [link] with it.
typedef Invite = ({String code, Uri link, DateTime expires});

/// The code in [text], which can also be the link. Null if there is nothing.
String? inviteCodeIn(String text) {
  final link = RegExp(r'/join/([\w-]+)').firstMatch(text);
  final code = (link?[1] ?? text)
      .toUpperCase()
      .replaceAll(RegExp('[^A-Z0-9]'), '');
  return code.isEmpty ? null : code;
}

/// How long the codes of pb_hooks/wg.js are.
const inviteCodeLength = 8;

/// What there is of a code once somebody has turned [before] into [text], by
/// typing or by pasting.
String enteredCode(String text, {String before = ''}) {
  // A whole code or link that was pasted replaces what was there.
  final added = text.startsWith(before) ? text.substring(before.length) : text;
  final pasted = inviteCodeIn(added) ?? '';
  final code =
      pasted.length >= inviteCodeLength ? pasted : inviteCodeIn(text) ?? '';
  return code.length > inviteCodeLength
      ? code.substring(0, inviteCodeLength)
      : code;
}

/// [code] in two parts, which are easier to read and to type.
String readableCode(String code) {
  final half = code.length ~/ 2;
  return '${code.substring(0, half)}-${code.substring(half)}';
}

/// Everything about the user's own WG, as the server sent it.
class WgData {
  /// The `wg_plans` record, with the `wgs` record under `expand.wg`.
  final Map<String, dynamic> plan;

  /// The `members` records in slot order, which is what the rota goes by.
  final List<Map<String, dynamic>> members;

  const WgData(this.plan, this.members);

  String get planId => plan['id'] as String;
  String get name => plan['expand']?['wg']?['name'] as String? ?? '';
  int get week => (plan['week'] as num?)?.toInt() ?? -1;
  TaskTicks get ticks => parseTaskTicks(plan['ticks']);
  List<dynamic> get roles => plan['roles'] as List? ?? const [];
}

/// Reads and changes WGs.
///
/// Whatever touches more than one record or could overwrite a housemate's
/// change is done by the server in one step, see pocketbase/pb_hooks/wg.js. It
/// knows who is asking, so none of these need to say.
class WgRepository {
  WgRepository._();

  static Future<Map<String, dynamic>> _call(String path,
      [Map<String, dynamic> body = const {}]) async {
    try {
      return await pb.send<Map<String, dynamic>>('/api/toban/$path',
          method: 'POST', body: body);
    } on ClientException catch (e) {
      // This device is wrong about where the user lives. Put that right, and
      // Wrapper shows the page that fits.
      if (const {'no_wg', 'already_in_wg'}.contains(e.response['result'])) {
        await Session.refresh();
      }
      rethrow;
    }
  }

  /// Creates a WG with the user as its first member and returns its id.
  static Future<String> create({
    required String name,
    required int week,
    required List<Map<String, dynamic>> roles,
  }) async {
    final answer =
        await _call('wgs', {'name': name, 'week': week, 'roles': roles});
    final id = answer['id'] as String;
    Session.movedTo(id);
    return id;
  }

  /// What lets others move in with the user. The same for all housemates, until
  /// [renew] replaces it or nobody has asked for it for a week. Throws an
  /// [InviteRefusal], like the next two.
  static Future<Invite> invite({bool renew = false}) =>
      _withInvite('invite', {'renew': renew}, (answer) {
        final code = answer['code'] as String;
        return (
          code: code,
          link: pb.buildURL('/join/$code'),
          expires: DateTime.parse(answer['expires'] as String).toLocal(),
        );
      });

  /// The name of the WG that [code] is for.
  static Future<String> lookUp(String code) =>
      _withInvite('invited', {'code': code}, (answer) => answer['name'] as String);

  static Future<void> join(String code) => _withInvite('join', {'code': code},
      (answer) => Session.movedTo(answer['id'] as String));

  static Future<T> _withInvite<T>(String path, Map<String, dynamic> body,
      T Function(Map<String, dynamic> answer) read) async {
    try {
      return read(await _call(path, body));
    } on ClientException catch (e) {
      final refusal =
          InviteRefusal.values.asNameMap()[e.response['result']];
      if (refusal != null) throw refusal;
      rethrow;
    }
  }

  /// Leaves the WG, which is deleted when nobody is left.
  static Future<void> leave() async {
    await _call('leave');
    await forget();
    Session.movedTo(null);
  }

  /// Saves just the given ticks. Returns all ticks of the WG, including what
  /// housemates have ticked in the meantime.
  static Future<TaskTicks> setTicks(TaskTicks changes) async =>
      _rememberTicks(await _call('ticks', {'ticks': changes}));

  /// Saves the role setup. A role or chore that got a new name carries the old
  /// one under `was`, so that it keeps its tick.
  static Future<void> saveRoles(List<Map<String, dynamic>> roles) =>
      _call('roles', {'roles': roles});

  /// Emits what [load] returns, now and whenever something changes in the
  /// user's own WG. The server reports no other one.
  static Stream<T> watchOwn<T>(Future<T> Function() load) =>
      watch(const ['wg_plans/*', 'members/*'], load);

  /// Clears the ticks for a new [week], unless a housemate's app already has or
  /// the server knows that it is another week. Returns the ticks as they are
  /// now.
  static Future<TaskTicks> startWeek(int week) async =>
      _rememberTicks(await _call('week', {'week': week}));

  static Future<void> setAlgorithm(String planId, String algorithm) =>
      pb.collection('wg_plans').update(planId, body: {'algorithm': algorithm});

  static Future<void> setActive(String memberId, bool active) =>
      pb.collection('members').update(memberId, body: {'active': active});

  /// Loads the user's own WG and keeps a copy on the device. Null when it is
  /// gone, or the user no longer lives there.
  static Future<WgData?> fetch(String wgID) async {
    final uid = Session.current?.id;
    final filter = pb.filter('wg = {:wg}', {'wg': wgID});
    final (planRequest, memberRequest) = (
      pb
          .collection('wg_plans')
          .getList(perPage: 1, filter: filter, expand: 'wg', skipTotal: true),
      pb.collection('members').getFullList(filter: filter, sort: 'slot'),
    );
    // Not (…).wait: that wraps errors, and isUnreachable() has to see them.
    await Future.wait<void>([planRequest, memberRequest]);
    final plans = await planRequest;
    final members = await memberRequest;
    if (plans.items.isEmpty) return null;

    final data = WgData(plans.items.single.toJson(),
        [for (final member in members) member.toJson()]);
    if (uid != null && uid == Session.current?.id) {
      await _remember(uid, wgID, data);
    }
    return data;
  }

  static const _cacheKey = 'wg';

  static Future<void> _remember(String uid, String wgID, WgData data) async =>
      (await SharedPreferences.getInstance()).setString(
          _cacheKey,
          jsonEncode({
            'user': uid,
            'wg': wgID,
            'plan': data.plan,
            'members': data.members,
          }));

  /// What [fetch] returned last on this device, if that was for the same user
  /// and WG.
  static Future<WgData?> remembered(String uid, String wgID) async {
    final raw = (await SharedPreferences.getInstance()).getString(_cacheKey);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['user'] != uid || data['wg'] != wgID) return null;
      return WgData(data['plan'] as Map<String, dynamic>,
          (data['members'] as List).cast<Map<String, dynamic>>());
    } catch (_) {
      return null; // written by a version that stored it differently
    }
  }

  /// Brings the copy up to date with [answer], so that the app does not open
  /// with a chore unticked that was ticked a moment ago.
  static Future<TaskTicks> _rememberTicks(Map<String, dynamic> answer) async {
    final account = Session.current;
    if (account != null && account.wgId != null) {
      final known = await remembered(account.id, account.wgId!);
      if (known != null) {
        known.plan.addAll(answer);
        await _remember(account.id, account.wgId!, known);
      }
    }
    return parseTaskTicks(answer['ticks']);
  }

  static Future<void> forget() async =>
      (await SharedPreferences.getInstance()).remove(_cacheKey);
}
