// Checks that a server has everything that was exported from Firebase, and that
// every WG gets the same rota as before for the next ten weeks.
//
//   dart run pocketbase/import/compare.dart https://chores.jeremydix.com
//
// Works out the old side the way the old app did, and shares nothing with the
// import on purpose: the same mistake in both would go unnoticed.
import 'dart:convert';
import 'dart:io';

import 'package:chores/utils/chore_assigner.dart';
import 'package:chores/utils/task_state.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:week_of_year/date_week_extensions.dart';

const _providers = {'google.com': 'google', 'github.com': 'github'};

/// The import makes the new ids out of the old ones.
String _newId(String id) =>
    id.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '').substring(0, 15);

/// What people see of a WG. [members] are ids in the order of the rota, of
/// those who take part in it.
typedef _Wg = ({
  String name,
  List<String> members,
  Map<String, String> names,
  TaskTicks ticks,
  List<dynamic> roles,
  String algorithm,
  int noRepeatWindow,
});

_Wg _oldWg(Map<String, dynamic> old, String id) {
  final wg = old['wgs'][id] as Map<String, dynamic>;
  final docs = (old['members'][id] as Map<String, dynamic>? ?? const {})
      .entries
      .where((doc) => doc.value['memberID'] is num)
      .toList()
    ..sort((a, b) {
      final bySlot =
          (a.value['memberID'] as num).compareTo(b.value['memberID'] as num);
      return bySlot != 0 ? bySlot : a.key.compareTo(b.key);
    });
  String person(MapEntry<String, dynamic> doc) =>
      _newId(doc.value['uid'] as String? ?? doc.key);
  final config = wg['rolesConfig'];
  return (
    name: wg['name'] as String,
    members: [
      for (final doc in docs)
        if (doc.value['active'] == true) person(doc),
    ],
    names: {
      for (final doc in docs)
        person(doc): (doc.value['username'] as String? ?? '').trim(),
    },
    ticks: orderTicksByConfig(
        config, wg['cw'] is num ? parseTaskTicks(wg['tasks']) : const {}),
    roles: config is List ? config : const [],
    algorithm:
        AssignmentAlgorithm.fromString(wg['algorithmType'] as String?).name,
    noRepeatWindow: (wg['noRepeatWindow'] as num?)?.toInt() ?? 1,
  );
}

_Wg _newWg(RecordModel wg, RecordModel plan, List<RecordModel> members) {
  final data = plan.toJson();
  final roles = data['roles'] as List? ?? const [];
  return (
    name: wg.get<String>('name'),
    members: [
      for (final member in members)
        if (member.get<bool>('active')) member.get<String>('user'),
    ],
    names: {
      for (final member in members)
        member.get<String>('user'): member.get<String>('name'),
    },
    ticks: orderTicksByConfig(roles, parseTaskTicks(data['ticks'])),
    roles: roles,
    algorithm: plan.get<String>('algorithm'),
    noRepeatWindow: plan.get<int>('noRepeatWindow'),
  );
}

/// week → person → roles, for the next ten weeks.
Map<int, Map<String, List<String>>> _rota(_Wg wg) {
  final today = DateTime.now();
  final assigner = RoleAssigner.create(
      AssignmentAlgorithm.fromString(wg.algorithm),
      wg.members,
      wg.ticks.keys.toList(),
      noRepeatWindow: wg.noRepeatWindow);
  return {
    for (var i = 0; i < 10; i++)
      if (DateTime(today.year, today.month, today.day + 7 * i).weekOfYear
          case final week)
        week: assigner.assignRoles(week),
  };
}

/// Roles with their chores and icons, in order.
List<Object?> _setup(List<dynamic> roles) => [
      for (final role in roles)
        [
          role['name'],
          role['iconCodePoint'],
          role['iconFontFamily'],
          for (final task in role['tasks'] as List? ?? const [])
            [task['name'], task['codePoint'], task['fontFamily']],
        ],
    ];

/// Everything that is not the same, one line each. [server] has to be signed in
/// as administrator.
Future<List<String>> compare(
    Map<String, dynamic> old, PocketBase server) async {
  final differences = <String>[];
  Future<List<RecordModel>> all(String collection, [String sort = 'id']) =>
      server.collection(collection).getFullList(sort: sort);
  final [users, links, wgs, plans, members] = [
    await all('users'),
    await all('_externalAuths'),
    await all('wgs'),
    await all('wg_plans'),
    await all('members', 'slot'),
  ];

  void check(String what, Object? before, Object? now) {
    // As text, which also compares what is inside lists, and their order.
    final (a, b) = (jsonEncode(before), jsonEncode(now));
    if (a != b) differences.add('$what: was $a, is $b');
  }

  final accounts = {
    for (final account
        in (old['accounts'] as List).cast<Map<String, dynamic>>())
      _newId(account['localId'] as String): account,
  };
  final usersById = {for (final user in users) user.id: user};
  for (final MapEntry(key: id, value: account) in accounts.entries) {
    final who = 'Account ${account['email'] ?? account['localId']}';
    final user = usersById.remove(id);
    if (user == null) {
      differences.add('$who: missing');
      continue;
    }
    check('$who, address', account['email'] ?? '', user.get<String>('email'));
    check('$who, address confirmed', account['emailVerified'] ?? false,
        user.get<bool>('verified'));
    check(
        '$who, signs in with',
        [
          for (final provider
              in account['providerUserInfo'] as List? ?? const [])
            if (_providers[provider['providerId']] case final name?)
              '$name ${provider['rawId']}',
        ]..sort(),
        [
          for (final link in links)
            if (link.get<String>('recordRef') == id)
              '${link.get<String>('provider')} ${link.get<String>('providerId')}',
        ]..sort());
    final wg = old['users'][account['localId']]?['wg'];
    check(
        '$who, WG',
        old['wgs'][wg]?['name'] ?? '',
        wgs
                .where((entry) => entry.id == user.get<String>('wg'))
                .firstOrNull
                ?.get<String>('name') ??
            '');
  }
  for (final user in usersById.values) {
    differences.add('Account ${user.get<String>('email')}: not from Firebase');
  }

  final wgsById = {for (final wg in wgs) wg.id: wg};
  for (final oldId in (old['wgs'] as Map<String, dynamic>).keys) {
    final before = _oldWg(old, oldId);
    final what = 'WG "${before.name}"';
    final id = _newId(oldId);
    final wg = wgsById.remove(id);
    if (wg == null) {
      differences.add('$what: missing');
      continue;
    }
    final own = members.where((m) => m.get<String>('wg') == id).toList();
    final now = _newWg(
        wg, plans.singleWhere((plan) => plan.get<String>('wg') == id), own);
    check('$what, name', before.name, now.name);
    if (jsonEncode(before.names) != jsonEncode(now.names)) {
      differences.add('$what, members: was ${before.names.values.join(', ')}, '
          'is ${now.names.values.join(', ')}');
    }
    check('$what, number of members', own.length, wg.get<int>('count'));
    check('$what, chores and ticks', before.ticks, now.ticks);
    check('$what, roles and icons', _setup(before.roles), _setup(now.roles));
    check('$what, kind of rota', [before.algorithm, before.noRepeatWindow],
        [now.algorithm, now.noRepeatWindow]);

    String named(Map<String, List<String>> week, _Wg wg) => [
          for (final MapEntry(:key, :value) in week.entries)
            '${wg.names[key]}: ${value.join(', ')}',
        ].join('; ');
    final (rotaBefore, rotaNow) = (_rota(before), _rota(now));
    for (final week in rotaBefore.keys) {
      if (jsonEncode(rotaBefore[week]) == jsonEncode(rotaNow[week])) continue;
      differences.add('$what, rota from week $week on: '
          'was ${named(rotaBefore[week]!, before)}, '
          'is ${named(rotaNow[week]!, now)}');
      break;
    }
  }
  for (final wg in wgsById.values) {
    differences.add('WG "${wg.get<String>('name')}": not from Firebase');
  }
  return differences;
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('Which server? For example https://chores.jeremydix.com');
    exit(1);
  }
  final file = args.length > 1
      ? File(args[1])
      : File.fromUri(Platform.script.resolve('data/firebase.json'));
  final old = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

  // Set by trial.mjs. For a real server they are asked for.
  var email = Platform.environment['ADMIN_EMAIL'];
  var password = Platform.environment['ADMIN_PASSWORD'];
  if (email == null || password == null) {
    stdout.write('Administrator: ');
    email = stdin.readLineSync() ?? '';
    stdout.write('Password: ');
    stdin.echoMode = false;
    password = stdin.readLineSync() ?? '';
    stdin.echoMode = true;
    stdout.writeln();
  }

  final server = PocketBase(args.first);
  try {
    await server.collection('_superusers').authWithPassword(email, password);
    final differences = await compare(old, server);
    if (differences.isEmpty) {
      stdout.writeln(
          'Everything is the same: ${(old['accounts'] as List).length}'
          ' accounts, ${(old['wgs'] as Map).length} WGs, and the rota for the'
          ' next 10 weeks.');
    } else {
      stdout.writeln('Not the same (${differences.length}):');
      for (final difference in differences) {
        stdout.writeln('- $difference');
      }
      exitCode = 1;
    }
  } on ClientException catch (e) {
    stderr.writeln('${args.first} answered: ${e.response['message'] ?? e}');
    exitCode = 1;
  }
  server.close();
}
