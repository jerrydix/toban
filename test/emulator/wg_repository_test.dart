@TestOn('browser')
library;

import 'package:chores/data/user_repository.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/member_manager.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week_of_year/date_week_extensions.dart';

import 'emulators.dart';

// Runs the repository against the real security rules. From the project root:
//
//   npx firebase-tools emulators:exec --only firestore,auth \
//     --project chores-test \
//     'flutter test --platform chrome test/emulator'

const roles = [
  {
    'name': 'Zeta',
    'tasks': [
      {'name': 'z1'},
      {'name': 'z2'}
    ]
  },
  {
    'name': 'Alpha',
    'tasks': [
      {'name': 'a1'}
    ]
  },
];

void main() {
  late final db = FirebaseFirestore.instance;
  setUpAll(connectToEmulators);
  setUp(() => MemberManager.instance.reset());

  Future<String> createWg(String uid) async => (await WgRepository.create(
        name: unique('Flat'),
        uid: uid,
        username: 'A',
        week: DateTime.now().weekOfYear,
        rolesConfig: roles,
      ))!;
  Future<Map<String, dynamic>?> wgDoc(String id) async =>
      (await db.collection('wgs').doc(id).get()).data();
  Future<JoinResult> join(String wg, String uid, String name) =>
      WgRepository.join(wgID: wg, uid: uid, username: name);

  test('create sets up the WG, the member and the user together', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    final data = (await wgDoc(wg))!;
    expect(data['memberIDs'], [0]);
    expect(data['tasks'], {
      'Zeta': {'z1': false, 'z2': false},
      'Alpha': {'a1': false},
    });
    expect(await UserRepository.fetchWgId(a.uid), wg);

    final b = await newUser('B');
    expect(
        await WgRepository.create(
            name: data['name'] as String,
            uid: b.uid,
            username: 'B',
            week: 1,
            rolesConfig: const []),
        isNull,
        reason: 'the name is taken');
    expect(await UserRepository.fetchWgId(b.uid), isNull);
  });

  test('others can join until the WG is full', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    for (var i = 1; i < kDefaultMaxWgMembers; i++) {
      final b = await newUser('B$i');
      expect(await join(wg, b.uid, 'B$i'), JoinResult.joined);
      expect((await wgDoc(wg))!['memberIDs'], List.generate(i + 1, (n) => n));
    }
    final late = await newUser('Late');
    expect(await join(wg, late.uid, 'Late'), JoinResult.full);
    expect(await join('no-such-wg', late.uid, 'Late'), JoinResult.missing);
  });

  test('joining works without a profile document', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    final b = await newUser('B');
    await db.collection('users').doc(b.uid).delete();
    expect(await join(wg, b.uid, 'B'), JoinResult.joined);
    expect(await UserRepository.fetchWgId(b.uid), wg);
  });

  test('joining again keeps the slot', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    final b = await newUser('B');
    await join(wg, b.uid, 'B');
    await UserRepository.clearWgId(b.uid);
    expect(await join(wg, b.uid, 'B'), JoinResult.joined);
    expect((await wgDoc(wg))!['memberIDs'], [0, 1]);
    final me = await db.doc('wgs/$wg/members/${b.uid}').get();
    expect(me.data()!['memberID'], 1);
    expect(await UserRepository.fetchWgId(b.uid), wg);
  });

  test('a WG from before memberIDs existed can be joined', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    await db.doc('wgs/$wg').update({'memberIDs': FieldValue.delete()});
    final b = await newUser('B');
    expect(await join(wg, b.uid, 'B'), JoinResult.joined);
    expect((await wgDoc(wg))!['memberIDs'], [0, 1]);
  });

  test('leaving frees the slot, the last one out removes the WG', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    final b = await newUser('B');
    await join(wg, b.uid, 'B');

    await signInAs(a);
    await WgRepository.leave(wgID: wg, uid: a.uid);
    expect((await wgDoc(wg))!['memberIDs'], [1]);
    expect((await wgDoc(wg))!['count'], 1);
    expect(await UserRepository.fetchWgId(a.uid), isNull);

    await signInAs(b);
    await WgRepository.leave(wgID: wg, uid: b.uid);
    expect(await wgDoc(wg), isNull);
    expect(await UserRepository.fetchWgId(b.uid), isNull);
  });

  test('ticking one chore leaves the others alone', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    // Names with characters that mean something in a dotted field path.
    await WgRepository.setTicks(wg, {
      'Zeta': {'z1': true}
    });
    await WgRepository.setTicks(wg, {
      'Alpha': {'a1': true}
    });
    expect((await wgDoc(wg))!['tasks'], {
      'Zeta': {'z1': true, 'z2': false},
      'Alpha': {'a1': true},
    });
    await WgRepository.setTicks(wg, {
      'Bad. `role`/': {'a.b [c]*': true}
    });
    expect((await wgDoc(wg))!['tasks']['Bad. `role`/'], {'a.b [c]*': true});
  });

  test('saving roles keeps ticks made meanwhile', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    await WgRepository.setTicks(wg, {
      'Zeta': {'z1': true}
    });
    await WgRepository.saveRoles(
      wgID: wg,
      rolesConfig: const [],
      mergeTicks: (current) => {'Renamed': current['Zeta']!},
    );
    expect((await wgDoc(wg))!['tasks'], {
      'Renamed': {'z1': true, 'z2': false}
    });
  });

  test('everybody gets the same rota', () async {
    final manager = MemberManager.instance;
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    final b = await newUser('B');
    await join(wg, b.uid, 'B');
    final c = await newUser('C');
    await join(wg, c.uid, 'C');

    final week = DateTime.now().weekOfYear;
    final rotas = <Map<String, List<String>>>[];
    for (final user in [a, b, c]) {
      await signInAs(user);
      manager.reset();
      await manager.fetchWGData();
      expect(manager.tasks.keys, ['Zeta', 'Alpha']);
      expect(manager.assigneeUids, [a.uid, b.uid, c.uid]);
      final rota = manager.buildAssigner().assignRoles(week);
      // What the overview shows has to be what the dashboard shows.
      expect(manager.primaryRoles, rota[user.uid] ?? const []);
      rotas.add(rota);
    }
    expect(rotas[1], rotas[0]);
    expect(rotas[2], rotas[0]);
  });

  test('a new week clears the ticks', () async {
    final a = await newUser('A');
    final wg = await createWg(a.uid);
    await WgRepository.setTicks(wg, {
      'Zeta': {'z1': true}
    });
    await db.doc('wgs/$wg').update({'cw': 0});
    await MemberManager.instance.fetchWGData();
    expect(MemberManager.instance.tasks['Zeta'], {'z1': false, 'z2': false});
    expect((await wgDoc(wg))!['cw'], DateTime.now().weekOfYear);
  });

  test('a fetch that finishes after a reset is dropped', () async {
    final a = await newUser('A');
    await createWg(a.uid);
    final manager = MemberManager.instance;
    final fetch = manager.fetchWGData();
    manager.reset();
    await fetch;
    expect(manager.memberCount, -1);
    expect(manager.currentWgID, '-1');
    expect(manager.tasks, isEmpty);
  });

  test('switching WG on another device drops the old one', () async {
    final a = await newUser('A');
    final first = await createWg(a.uid);
    final manager = MemberManager.instance..useWg(first);
    await manager.fetchWGData();
    expect(manager.memberCount, 1);
    manager.useWg('other');
    expect(manager.memberCount, -1);
    expect(manager.currentWgID, 'other');
  });
}
