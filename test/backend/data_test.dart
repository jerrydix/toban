@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';

import 'package:chores/data/backend.dart';
import 'package:chores/data/session.dart';
import 'package:chores/data/wg_repository.dart';
import 'package:chores/l10n/app_localizations_en.dart';
import 'package:chores/member_manager.dart';
import 'package:chores/user_auth/auth_flow.dart';
import 'package:chores/utils/chore_assigner.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server.dart';

// The app's data code against a real server:
//
//   pocketbase/build.sh          (once)
//   flutter test test/backend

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
  // Real time instead of the simulated one of widget tests.
  LiveTestWidgetsFlutterBinding.ensureInitialized();
  final loc = AppLocalizationsEn();
  final manager = MemberManager.instance;
  late TestServer server;
  setUpAll(() async => server = await TestServer.start());
  tearDownAll(() => server.stop());
  setUp(() => server.newDevice());

  Future<String> createWg() async => (await WgRepository.create(
      name: unique('Flat'), week: thisWeek, roles: roles));

  group('session', () {
    test('survives closing the app, until signing out', () async {
      final me = await server.signUp('Ann');
      expect(me.name, 'Ann');
      expect(me.wgId, isNull);
      await server.openApp();
      expect(Session.current, me);
      Session.signOut();
      expect(Session.current, isNull);
      await pumpEventQueue();
      await server.openApp();
      expect(Session.current, isNull);
    });

    test('signing up and in reports what is wrong', () async {
      await server.signUp('Ann');
      final email = pb.authStore.record!.get<String>('email');
      Session.signOut();
      Future<String> error(Future<void> attempt) async {
        try {
          await attempt;
        } catch (e) {
          return authErrorMessage(e, loc);
        }
        return 'no error';
      }

      Future<String> signUp(String email, String password) => error(
          Session.signUp(name: 'X', email: email, password: password));
      expect(await signUp(email, password), loc.email_taken);
      expect(await signUp('x@example.com', 'short'), loc.password_short);
      expect(await signUp('x@example.com', ''), loc.wrong_login);
      expect(await signUp('nonsense', password), loc.email_invalid);
      expect(await error(Session.signIn(email: email, password: 'wrong-one')),
          loc.wrong_login);
      expect(await error(Session.signIn(email: '', password: '')),
          loc.wrong_login);
      expect(await error(Session.requestPasswordReset('nonsense')),
          loc.email_invalid);
      expect(Session.current, isNull);

      await server.outage(() async {
        expect(await error(Session.signIn(email: email, password: password)),
            loc.no_connection);
      });
    });

    test('renewing keeps it, also without a connection', () async {
      final me = await server.signUp('Ann');
      await Session.renew();
      expect(Session.current, me);
      await server.outage(() async {
        await Session.renew();
        expect(Session.current, me);
      });
    });

    test('renewing ends it when the account is gone', () async {
      final me = await server.signUp('Ann');
      await server.admin.collection('users').delete(me.id);
      await Session.renew();
      expect(Session.current, isNull);
    });

    test('renewing ends it when the password was changed', () async {
      final me = await server.signUp('Ann');
      await server.admin.collection('users').update(me.id, body: {
        'password': 'another-one',
        'passwordConfirm': 'another-one',
      });
      await Session.renew();
      expect(Session.current, isNull);
    });

    test('ends on this device when the password is changed on another',
        () async {
      final me = await server.signUp('Ann');
      final wg = await createWg();
      final following = Session.follow();
      addTearDown(following.cancel);
      await until(() => pb.realtime.clientId.isNotEmpty, 'the connection');
      await server.admin.collection('users').update(me.id, body: {
        'password': 'another-one',
        'passwordConfirm': 'another-one',
      });
      expect(Session.current, isNotNull);
      // Whatever it asks for next, it learns that it is signed out.
      await expectLater(WgRepository.fetch(wg), throwsA(anything));
      await until(() => Session.current == null, 'signing out');
    });

    test('signing out while renewing stays signed out', () async {
      await server.signUp('Ann');
      final renewing = Session.renew();
      Session.signOut();
      await renewing;
      expect(Session.current, isNull);
    });

    test('follows changes made on another device', () async {
      final me = await server.signUp('Ann');
      final other = await server.other('Bob');
      final wg = await other.create(unique('Flat'), roles);
      final following = Session.follow();
      addTearDown(following.cancel);
      await until(() => pb.realtime.clientId.isNotEmpty, 'the connection');

      // The same account on another phone.
      final mine = await server.admin.collection('users').impersonate(me.id, 60);
      await Other(mine, me.id, '').joinWith(await other.invite());
      await until(() => Session.current?.wgId == wg, 'the join');
      await Other(mine, me.id, '').call('leave');
      await until(() => Session.current?.wgId == null, 'leaving');
    });

    test('notices what happened while the server was away', () async {
      final me = await server.signUp('Ann');
      final following = Session.follow();
      addTearDown(following.cancel);
      await until(() => pb.realtime.clientId.isNotEmpty, 'the connection');
      await server.outage(() async {
        await until(() => pb.realtime.clientId.isEmpty, 'losing it');
        // Done before the app can connect again, so no event tells it.
        await server.unnoticed((admin) => admin
            .collection('users')
            .update(me.id, body: {'name': 'Renamed'}));
      });
      await until(() => Session.current?.name == 'Renamed', 'the new name');
      // And afterwards it hears of changes again.
      await server.admin
          .collection('users')
          .update(me.id, body: {'name': 'Again'});
      await until(() => Session.current?.name == 'Again', 'the next one');
    });

    test('follows the second account after switching', () async {
      await server.signUp('Ann');
      var following = Session.follow();
      await until(() => pb.realtime.clientId.isNotEmpty, 'the connection');
      Session.signOut();
      unawaited(following.cancel());
      final second = await server.signUp('Bob');
      following = Session.follow();
      addTearDown(following.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await server.admin
          .collection('users')
          .update(second.id, body: {'name': 'Bobby'});
      await until(() => Session.current?.name == 'Bobby', 'the new name');
    });
  });

  group('profile', () {
    // The smallest picture there is.
    final picture = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
        'hgGAWjR9awAAAABJRU5ErkJggg==');

    /// Lets the page listen, as it does in the app.
    Future<void> follow() async {
      final following = Session.follow();
      addTearDown(following.cancel);
      await until(() => pb.realtime.clientId.isNotEmpty, 'the connection');
    }

    test('a new name reaches the housemates', () async {
      await server.signUp('Ann');
      final wg = await createWg();
      await Session.rename('Anna');
      expect(Session.current!.name, 'Anna');
      final data = await WgRepository.fetch(wg);
      expect(data!.members.single['name'], 'Anna');
    });

    test('the picture is kept, until signing out', () async {
      await server.signUp('Ann');
      expect(Session.picture.value, isNull);
      await Session.setPicture(picture);
      expect(Session.picture.value, picture);
      await pumpEventQueue();
      await server.outage(() async {
        await server.openApp();
        expect(Session.picture.value, picture);
      });
      Session.signOut();
      expect(Session.picture.value, isNull);
      await pumpEventQueue();
      await server.openApp();
      expect(Session.picture.value, isNull);
    });

    test('the picture arrives from and goes with other devices', () async {
      final me = await server.signUp('Ann');
      await Session.setPicture(picture);
      // A device that has never seen it.
      await server.newDevice();
      expect(Session.picture.value, isNull);
      await Session.signIn(email: me.email, password: password);
      await follow();
      await until(() => Session.picture.value != null, 'the picture');
      expect(Session.picture.value, picture);

      await server.admin
          .collection('users')
          .update(me.id, body: {'picture': null});
      await until(() => Session.picture.value == null, 'its removal');
    });

    test('the picture can be removed', () async {
      await server.signUp('Ann');
      await Session.setPicture(picture);
      await Session.setPicture(null);
      expect(Session.picture.value, isNull);
      expect(pb.authStore.record!.get<String>('picture'), isEmpty);
    });

    test('a new password keeps this device signed in, and listening', () async {
      final me = await server.signUp('Ann');
      expect(me.hasPassword, isTrue);
      await follow();
      Future<String> change(String from, String to) async {
        try {
          await Session.changePassword(from: from, to: to);
        } catch (e) {
          return authErrorMessage(e, loc);
        }
        return 'no error';
      }

      expect(await change('wrong-one', 'another-one'), loc.pw_wrong);
      expect(await change(password, 'short'), loc.password_short);
      expect(Session.current, me);

      // Not even for a moment, or it would go back to the login page.
      final changes =
          Session.changes.listen((_) => expect(Session.current, isNotNull));
      expect(await change(password, 'another-one'), 'no error');
      expect(Session.current, me);
      await Session.renew();
      expect(Session.current, me);
      // The server lets go of the connection from before.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await server.admin
          .collection('users')
          .update(me.id, body: {'name': 'Anna'});
      await until(() => Session.current?.name == 'Anna', 'the new name');

      await changes.cancel();
      Session.signOut();
      await expectLater(Session.signIn(email: me.email, password: password),
          throwsA(anything));
      await Session.signIn(email: me.email, password: 'another-one');
    });
  });

  group('WG', () {
    test('create, also with a name that others have', () async {
      await server.signUp('Ann');
      final name = unique('Flat');
      final wg =
          await WgRepository.create(name: name, week: thisWeek, roles: roles);
      // Known at once, without waiting for a live update.
      expect(Session.current!.wgId, wg);

      await server.newDevice();
      await server.signUp('Bob');
      final other =
          await WgRepository.create(name: name, week: thisWeek, roles: roles);
      expect(other, isNot(wg));
      expect(Session.current!.wgId, other);
    });

    test('join and leave', () async {
      final ann = await server.other('Ann');
      final name = unique('Flat');
      final wg = await ann.create(name, roles);
      final code = await ann.invite();
      await server.signUp('Bob');
      Matcher refused(InviteRefusal why) => throwsA(why);
      for (final wrong in ['ABCDEFGH', '', wg, '../../x?y#z']) {
        await expectLater(
            WgRepository.lookUp(wrong), refused(InviteRefusal.missing));
        await expectLater(
            WgRepository.join(wrong), refused(InviteRefusal.missing));
      }
      expect(await WgRepository.lookUp(code), name);
      expect(Session.current!.wgId, isNull);
      await WgRepository.join(code);
      expect(Session.current!.wgId, wg);
      await WgRepository.join(code);
      expect(Session.current!.wgId, wg);

      await WgRepository.leave();
      expect(Session.current!.wgId, isNull);
      final next = await ann.invite();
      for (var i = 0; i < 3; i++) {
        await (await server.other('P$i')).joinWith(next);
      }
      await expectLater(WgRepository.join(next), refused(InviteRefusal.full));
      expect(Session.current!.wgId, isNull);
    });

    test('invite somebody', () async {
      await server.signUp('Ann');
      await WgRepository.create(
          name: unique('Flat'), week: thisWeek, roles: roles);
      final first = await WgRepository.invite();
      expect('${first.link}', '${server.url}/join/${first.code}');
      expect(first.expires.difference(DateTime.now()).inHours, 7 * 24 - 1);
      expect((await WgRepository.invite()).code, first.code);
      final second = await WgRepository.invite(renew: true);
      expect(second.code, isNot(first.code));

      for (var i = 0; i < 3; i++) {
        await (await server.other('P$i')).joinWith(second.code);
      }
      await expectLater(
          WgRepository.invite(), throwsA(InviteRefusal.full));
    });

    test('a device that is wrong about the WG finds out', () async {
      final me = await server.signUp('Ann');
      final mine = await server.admin.collection('users').impersonate(me.id, 60);
      final wg = await Other(mine, me.id, '').create(unique('Flat'), roles);
      expect(Session.current!.wgId, isNull);
      await expectLater(
          WgRepository.create(name: 'Another', week: 1, roles: const []),
          throwsA(anything));
      expect(Session.current!.wgId, wg);
    });

    test('everybody gets the same rota', () async {
      final users = [
        for (final name in ['A', 'B', 'C']) await server.other(name)
      ];
      await users.first.create(unique('Flat'), roles);
      final code = await users.first.invite();
      for (final user in users.skip(1)) {
        await user.joinWith(code);
      }
      final rotas = <Map<String, List<String>>>[];
      for (final user in users) {
        await server.newDevice();
        await Session.signIn(email: user.email, password: password);
        await manager.fetchWGData();
        expect(manager.tasks.keys, ['Zeta', 'Alpha']);
        expect(manager.assigneeUids, [for (final u in users) u.id]);
        final rota = manager.buildAssigner().assignRoles(thisWeek);
        // What the overview shows has to be what the dashboard shows.
        expect(manager.primaryRoles, rota[user.id] ?? const []);
        rotas.add(rota);
      }
      expect(rotas[1], rotas[0]);
      expect(rotas[2], rotas[0]);
    });

    test('a new week clears the ticks', () async {
      await server.signUp('Ann');
      final wg = await createWg();
      await WgRepository.setTicks({
        'Zeta': {'z1': true}
      });
      final plan = await server.plan(wg);
      await server.admin.collection('wg_plans').update(plan.id,
          body: {'week': thisWeek == 1 ? 2 : thisWeek - 1});
      await manager.fetchWGData();
      expect(manager.tasks['Zeta'], {'z1': false, 'z2': false});
      expect((await server.plan(wg)).get<int>('week'), thisWeek);
    });

    test('what housemates change arrives by itself', () async {
      final me = await server.signUp('Ann');
      final wg = await createWg();
      final following = manager.follow();
      addTearDown(following.cancel);
      await until(() => manager.memberCount == 1, 'the WG');

      final bob = await server.other('Bob');
      await bob.joinWith((await WgRepository.invite()).code);
      await until(() => manager.members.join() == 'Bob', 'Bob');
      await bob.call('ticks', {
        'ticks': {
          'Alpha': {'a1': true}
        }
      });
      await until(() => manager.tasks['Alpha']!['a1']!, 'the tick');
      await bob.call('roles', {
        'roles': [
          {'name': 'Beta', 'was': 'Alpha', 'tasks': roles[1]['tasks']}
        ]
      });
      await until(() => manager.tasks.keys.join() == 'Beta', 'the new roles');
      expect(manager.tasks['Beta'], {'a1': true});
      await bob.client
          .collection('wg_plans')
          .update((await server.plan(wg)).id, body: {'algorithm': 'fixed'});
      await until(() => manager.algorithm == AssignmentAlgorithm.fixed,
          'the algorithm');
      await bob.call('leave');
      await until(() => manager.memberCount == 1, 'Bob leaving');

      // The same person on another device.
      final mine = await server.admin.collection('users').impersonate(me.id, 60);
      await Other(mine, me.id, '').call('leave');
      await until(() => Session.current?.wgId == null, 'the own leaving');
    });

    test('is not told about other WGs', () async {
      await server.signUp('Ann');
      await createWg();
      var loads = 0;
      final watching = WgRepository.watchOwn(() async => loads++).listen((_) {});
      addTearDown(watching.cancel);
      await until(() => pb.realtime.clientId.isNotEmpty, 'the connection');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final before = loads;
      final bob = await server.other('Bob');
      await bob.create(unique('Flat'), roles);
      await bob.call('ticks', {
        'ticks': {
          'Alpha': {'a1': true}
        }
      });
      await bob.call('leave');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(loads, before);
    });

    test('devices that disagree about the week do not take turns', () async {
      await server.signUp('Ann');
      final wg = await createWg();
      final other = thisWeek == 1 ? 2 : thisWeek - 1;
      final plan = await server.plan(wg);
      Future<void> set(Map<String, dynamic> body) =>
          server.admin.collection('wg_plans').update(plan.id, body: body);
      await set({'week': other});
      final following = manager.follow();
      addTearDown(following.cancel);
      await until(() => manager.memberCount == 1, 'the WG');
      expect((await server.plan(wg)).get<int>('week'), thisWeek);

      // Another device says it is another week, and has a tick for it.
      await set({
        'week': other,
        'ticks': {
          'Zeta': {'z1': true, 'z2': false},
          'Alpha': {'a1': false},
        }
      });
      await until(() => manager.tasks['Zeta']!['z1']!, 'the tick');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect((await server.plan(wg)).get<int>('week'), other);
      expect(manager.tasks['Zeta'], {'z1': true, 'z2': false});
    });

    test('settings are saved, or refused as a whole', () async {
      final me = await server.signUp('Ann');
      final wg = await createWg();
      await (await server.other('Bob'))
          .joinWith((await WgRepository.invite()).code);
      await manager.fetchWGData();
      await manager.updateAlgorithm(AssignmentAlgorithm.fixed);
      expect((await server.plan(wg)).get<String>('algorithm'), 'fixed');
      await manager.updateActive(false);
      expect(manager.active, isFalse);
      expect(manager.memberCount, 1);
      final member = await server.admin
          .collection('members')
          .getFirstListItem('user="${me.id}"');
      expect(member.get<bool>('active'), isFalse);

      await server.outage(() async {
        await expectLater(manager.updateAlgorithm(AssignmentAlgorithm.random),
            throwsA(predicate(isUnreachable)));
        await expectLater(
            manager.updateActive(true), throwsA(predicate(isUnreachable)));
        expect(manager.algorithm, AssignmentAlgorithm.fixed);
        expect(manager.active, isFalse);
      });
    });

    test('a fetch that finishes after a reset is dropped', () async {
      await server.signUp('Ann');
      await createWg();
      final fetch = manager.fetchWGData();
      manager.reset();
      await fetch;
      expect(manager.memberCount, -1);
      expect(manager.currentWgID, '-1');
      expect(manager.tasks, isEmpty);
    });

    test('switching WG on another device drops the old one', () async {
      await server.signUp('Ann');
      manager.useWg(await createWg());
      await manager.fetchWGData();
      expect(manager.memberCount, 1);
      manager.useWg('other');
      expect(manager.memberCount, -1);
      expect(manager.currentWgID, 'other');
    });

    test('leaving on another device is noticed when loading', () async {
      final me = await server.signUp('Ann');
      final wg = await createWg();
      await manager.fetchWGData();
      final mine = await server.admin.collection('users').impersonate(me.id, 60);
      await Other(mine, me.id, '').call('leave');
      await expectLater(
          manager.fetchWGData(), throwsA(isA<WgMissingException>()));
      expect(Session.current!.wgId, isNull);
      expect(await WgRepository.remembered(me.id, wg), isNull);
    });
  });

  group('ticks', () {
    late String wg;
    setUp(() async {
      await server.signUp('Ann');
      wg = await createWg();
      await manager.fetchWGData();
    });
    Future<Object?> stored() async => (await server.plan(wg)).data['ticks'];

    test('show at once and reach the server', () async {
      final saving = manager.setTicks({
        'Zeta': {'z1': true}
      });
      expect(manager.tasks['Zeta'], {'z1': true, 'z2': false});
      expect(await saving, isTrue);
      expect(await stored(), {
        'Zeta': {'z1': true, 'z2': false},
        'Alpha': {'a1': false},
      });
    });

    test('of housemates appear along with the own', () async {
      final bob = await server.other('Bob');
      await bob.joinWith((await WgRepository.invite()).code);
      await bob.call('ticks', {
        'ticks': {
          'Alpha': {'a1': true}
        }
      });
      await manager.setTicks({
        'Zeta': {'z1': true}
      });
      expect(manager.tasks, {
        'Zeta': {'z1': true, 'z2': false},
        'Alpha': {'a1': true},
      });
    });

    test('made quickly end up as last tapped, without jumping', () async {
      final seen = <bool>[];
      void look() => seen.add(manager.tasks['Zeta']!['z1']!);
      manager.addListener(look);
      addTearDown(() => manager.removeListener(look));
      final saves = [
        for (var i = 0; i < 15; i++)
          manager.setTicks({
            'Zeta': {'z1': i.isEven}
          })
      ];
      expect(await Future.wait(saves), everyElement(isTrue));
      expect(manager.tasks['Zeta']!['z1'], isTrue);
      expect((await stored() as Map)['Zeta']['z1'], isTrue);
      expect(seen, everyElement(isTrue));
    });

    test('do not jump back when the page refreshes meanwhile', () async {
      final seen = <bool>[];
      void look() => seen.add(manager.tasks['Zeta']!['z1']!);
      manager.addListener(look);
      addTearDown(() => manager.removeListener(look));
      final before = manager.reload();
      final tick = manager.setTicks({
        'Zeta': {'z1': true}
      });
      await Future.wait([before, tick, manager.reload()]);
      expect(seen, isNotEmpty);
      expect(seen, everyElement(isTrue));
    });

    test('that cannot be saved are undone', () async {
      await manager.setTicks({
        'Zeta': {'z1': true}
      });
      await server.outage(() async {
        final results = await Future.wait([
          manager.setTicks({
            'Zeta': {'z1': false}
          }),
          manager.setTicks({
            'Zeta': {'z2': true},
            'Alpha': {'a1': true},
          }),
        ]);
        expect(results, [false, false]);
        expect(manager.tasks, {
          'Zeta': {'z1': true, 'z2': false},
          'Alpha': {'a1': false},
        });
      });
      expect(
          await manager.setTicks({
            'Zeta': {'z2': true}
          }),
          isTrue);
      expect((await stored() as Map)['Zeta'], {'z1': true, 'z2': true});
    });

    test('still waiting when signing out are not sent as somebody else',
        () async {
      // Allowed to tick the same chores, so the server would not object.
      final bob = await server.other('Bob');
      await bob.joinWith((await WgRepository.invite()).code);
      final first = manager.setTicks({
        'Zeta': {'z1': true}
      });
      final second = manager.setTicks({
        'Zeta': {'z2': true}
      });
      Session.signOut();
      manager.reset();
      final store = bob.client.authStore;
      pb.authStore.save(store.token, store.record);
      await Future.wait([first, second]);
      expect((await stored() as Map)['Zeta']['z2'], isFalse);
    });

    test('survive opening the app without a connection', () async {
      await manager.setTicks({
        'Zeta': {'z1': true}
      });
      await pumpEventQueue();
      await server.outage(() async {
        await server.openApp();
        await manager.reload();
        expect(manager.memberCount, 1);
        expect(manager.primaryRoles, ['Zeta', 'Alpha']);
        expect(manager.tasks['Zeta'], {'z1': true, 'z2': false});
      });
    });

    test('of last week are not shown as done offline', () async {
      await manager.setTicks({
        'Zeta': {'z1': true}
      });
      final plan = await server.plan(wg);
      await server.admin.collection('wg_plans').update(plan.id,
          body: {'week': thisWeek == 1 ? 2 : thisWeek - 1});
      await WgRepository.fetch(wg); // stored as if last opened back then
      await server.outage(() async {
        await server.openApp();
        await manager.reload();
        expect(manager.tasks['Zeta'], {'z1': false, 'z2': false});
      });
    });

    test('are not shown to the next person on the same device', () async {
      Session.signOut();
      manager.reset();
      final bob = await server.signUp('Bob');
      expect(await WgRepository.remembered(bob.id, wg), isNull);
      await manager.reload();
      expect(manager.memberCount, -1);
    });
  });
}
