@TestOn('vm')
library;

import 'dart:convert';

import 'package:chores/utils/chore_assigner.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../pocketbase/import/compare.dart';
import 'server.dart';

// The import from Firebase, checked with the same comparison that is run after
// the real one. pocketbase/tests/import.test.mjs has the cases where the old
// data does not add up.

String uid(String name) => '${name}AbCdEfGhIjKlMnOpQrStUvWxYz'.substring(0, 28);
String wgId(String name) => '${name}ZyXwVuTsRqPoNmLkJiHg'.substring(0, 20);
String newId(String id) => id.toLowerCase().substring(0, 15);

/// One WG per kind of rota. Not everybody takes part, slots have gaps, and the
/// members are not stored in their order.
Map<String, dynamic> firebase() {
  final wgs = {
    for (final algorithm in AssignmentAlgorithm.values)
      wgId(algorithm.name): {
        'name': 'Flat ${algorithm.name}',
        'count': 4,
        'maxMembers': 5,
        'cw': thisWeek,
        'algorithmType': algorithm.name,
        'noRepeatWindow': 2,
        'rolesConfig': [
          for (final role in ['Zeta', 'Alpha', 'Mid', 'Beta', 'Omega'])
            {
              'name': role,
              'iconCodePoint': 57690,
              'iconFontFamily': 'MaterialIcons',
              'tasks': [
                {'name': '$role 2', 'codePoint': 57691, 'fontFamily': 'X'},
                {'name': '$role 1', 'codePoint': null, 'fontFamily': null},
              ],
            },
        ],
        'tasks': {
          'Alpha': {'Alpha 1': true, 'Alpha 2': false},
          'Zeta': {'Zeta 1': false, 'Zeta 2': true},
        },
      },
  };
  final people = {
    for (final algorithm in AssignmentAlgorithm.values)
      for (final (slot, name) in ['Dan', 'Cat', 'Ben', 'Ann'].indexed)
        '$name${algorithm.name}': (
          wg: wgId(algorithm.name),
          slot: slot == 3 ? 4 : slot,
          active: name != 'Cat'
        ),
  };
  return {
    'project': 'chores-test',
    'accounts': [
      for (final name in people.keys)
        {
          'localId': uid(name),
          'email': '${name.toLowerCase()}@example.com',
          'emailVerified': name.startsWith('Ann'),
          'providerUserInfo': [
            {'providerId': 'google.com', 'rawId': 'google-$name'},
            {'providerId': 'password', 'rawId': '$name@example.com'},
          ],
        },
    ],
    'users': {
      for (final MapEntry(key: name, value: person) in people.entries)
        uid(name): {'username': name, 'wg': person.wg},
    },
    'wgs': wgs,
    'members': {
      for (final wg in wgs.keys)
        wg: {
          for (final MapEntry(key: name, value: person) in people.entries)
            if (person.wg == wg)
              uid(name): {
                'uid': uid(name),
                'memberID': person.slot,
                'username': name,
                'active': person.active,
              },
        },
    },
  };
}

void main() {
  final old = firebase();
  final flat = newId(wgId('rotating'));
  late TestServer server;
  setUpAll(() async => server = await TestServer.start(firebase: old));
  tearDownAll(() => server.stop());

  test('everything is the same afterwards, the rota too', () async {
    expect(await compare(old, server.admin), isEmpty);
  });

  /// Changes a record, and says what the comparison finds until it is undone.
  Future<List<String>> after(
      String collection, String filter, Map<String, dynamic> change) async {
    final records = server.admin.collection(collection);
    final record = await records.getFirstListItem(filter);
    final before = {
      for (final key in change.keys) key: record.toJson()[key],
    };
    await records.update(record.id, body: change);
    try {
      return await compare(old, server.admin);
    } finally {
      await records.update(record.id, body: before);
    }
  }

  group('notices', () {
    test('a tick', () async {
      final ticks =
          jsonDecode(jsonEncode((await server.plan(flat)).toJson()['ticks']))
              as Map;
      ticks['Alpha']['Alpha 1'] = false;
      final found = await after('wg_plans', 'wg="$flat"', {'ticks': ticks});
      expect(found.single, startsWith('WG "Flat rotating", chores and ticks'));
    });

    test('another order of the roles', () async {
      final roles = (await server.plan(flat)).toJson()['roles'] as List;
      final found = await after(
          'wg_plans', 'wg="$flat"', {'roles': roles.reversed.toList()});
      expect(found, hasLength(3));
      expect(found.last, contains('rota from week $thisWeek on'));
    });

    test('another kind of rota', () async {
      final found =
          await after('wg_plans', 'wg="$flat"', {'algorithm': 'fixed'});
      expect(found.first, contains('kind of rota'));
      expect(found.last, contains('rota from week'));
    });

    test('another slot', () async {
      final found =
          await after('members', 'wg="$flat" && name~"Dan"', {'slot': 9});
      expect(found.last, contains('rota from week'));
    });

    test('somebody taking part who did not', () async {
      final found =
          await after('members', 'wg="$flat" && name~"Cat"', {'active': true});
      expect(found.single, contains('rota from week'));
    });

    test('another name', () async {
      final found =
          await after('members', 'wg="$flat" && name~"Ben"', {'name': 'Bob'});
      expect(found.single, startsWith('WG "Flat rotating", members'));
    });

    test('an account that is not linked, confirmed or in its WG', () async {
      final who = await server.admin
          .collection('users')
          .getFirstListItem('id="${newId(uid('Annrotating'))}"');
      final link = await server.admin
          .collection('_externalAuths')
          .getFirstListItem('recordRef="${who.id}"');
      await server.admin.collection('_externalAuths').delete(link.id);
      final found =
          await after('users', 'id="${who.id}"', {'verified': false, 'wg': ''});
      expect(found, [
        contains('address confirmed: was true, is false'),
        contains('signs in with: was ["google google-Annrotating"], is []'),
        contains('WG: was "Flat rotating", is ""'),
      ]);
      await server.admin
          .collection('_externalAuths')
          .create(body: link.toJson());
      expect(await compare(old, server.admin), isEmpty);
    });

    test('something missing or too much', () async {
      final less = firebase();
      (less['wgs'] as Map).remove(wgId('fixed'));
      (less['accounts'] as List).removeWhere(
          (account) => (account['localId'] as String).startsWith('Annfixed'));
      expect(
          await compare(less, server.admin),
          containsAll([
            'Account annfixed@example.com: not from Firebase',
            'WG "Flat fixed": not from Firebase',
          ]));
      final more = firebase();
      more['wgs'][wgId('another')] = more['wgs'][wgId('fixed')];
      (more['accounts'] as List)
          .add({'localId': uid('Zoe'), 'email': 'zoe@example.com'});
      expect(await compare(more, server.admin), [
        'Account zoe@example.com: missing',
        'WG "Flat fixed": missing',
      ]);
    });
  });
}
