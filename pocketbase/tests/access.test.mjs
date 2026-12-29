// Who may read and write what, straight through the API and past the app.
import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { household, inviteOf, startServer } from './server.mjs';

let server, alice, bob, carol, dave, wg, otherWg, plan;

// Alice and Bob share a WG. Carol lives alone in another, Dave in none.
before(async () => {
  server = await startServer();
  [alice, bob, carol, dave] =
    await Promise.all(['Alice', 'Bob', 'Carol', 'Dave'].map((n) => server.user(n)));
  wg = await household(alice, bob);
  otherWg = await household(carol);
  plan = await server.plan(wg);
});
after(() => server?.stop());

const memberOf = async (user) =>
  (await server.members(wg)).find((m) => m.user === user.id);

/** PocketBase answers 404 for what a rule hides, 403 for what nobody may do. */
const refused = ({ status }) => assert.ok([400, 401, 403, 404].includes(status), `got ${status}`);

describe('users', () => {
  it('you can read yourself', async () => {
    const { status, body } = await alice.get('users', alice.id);
    assert.equal(status, 200);
    assert.equal(body.wg, wg);
  });
  it('you cannot read anybody else, not even a housemate', async () => {
    refused(await alice.get('users', bob.id));
    assert.deepEqual((await alice.list('users')).body.items.map((u) => u.id), [alice.id]);
  });
  it('without signing in you see nobody', async () => {
    refused(await server.anonymous.get('users', alice.id));
    assert.deepEqual((await server.anonymous.list('users')).body.items, []);
  });
  it('you can rename yourself but nobody else', async () => {
    assert.equal((await dave.edit('users', dave.id, { name: 'David' })).status, 200);
    refused(await alice.edit('users', bob.id, { name: 'Bobby' }));
    refused(await server.anonymous.edit('users', bob.id, { name: 'Bobby' }));
  });
  // `wg` decides what a user can read, so this must hold for every spelling
  // PocketBase knows.
  for (const key of ['wg', 'wg+', '+wg', 'wg-']) {
    it(`you cannot move yourself into a WG with "${key}"`, async () => {
      refused(await dave.edit('users', dave.id, { [key]: wg }));
      assert.equal((await dave.get('users', dave.id)).body.wg, '');
    });
    it(`you cannot sign up straight into a WG with "${key}"`, async () => {
      refused(await server.anonymous.add('users', {
        email: `sneaky${key.length}${key.charCodeAt(0)}@example.com`, name: 'Sneaky',
        password: server.PASSWORD, passwordConfirm: server.PASSWORD, [key]: wg,
      }));
    });
  }
  it('you cannot get there with a form upload either', async () => {
    const form = new FormData();
    form.set('@jsonPayload', JSON.stringify({ wg }));
    const res = await fetch(`${server.url}/api/collections/users/records/${dave.id}`,
      { method: 'PATCH', headers: { Authorization: dave.token }, body: form });
    refused(res);
    assert.equal((await dave.get('users', dave.id)).body.wg, '');
  });
  it('you cannot mark your own address as confirmed', async () => {
    await dave.edit('users', dave.id, { verified: true });
    assert.equal((await dave.get('users', dave.id)).body.verified, false);
  });
  it('accounts cannot be deleted through the API', async () => {
    refused(await dave.remove('users', dave.id));
    refused(await alice.remove('users', bob.id));
  });
});

describe('wgs', () => {
  it('you see the one you live in and no other', async () => {
    for (const [user, own] of [[alice, wg], [bob, wg], [carol, otherWg]]) {
      assert.deepEqual((await user.list('wgs')).body.items.map((w) => w.id), [own]);
    }
    refused(await carol.get('wgs', wg));
  });
  it('without a WG you see none, not even with its id or name', async () => {
    refused(await dave.get('wgs', wg));
    for (const query of ['', `?filter=${encodeURIComponent('name ~ "Flat"')}`,
      `?filter=${encodeURIComponent(`id = "${wg}"`)}`, '?sort=name&skipTotal=1']) {
      const { body } = await dave.send('GET', `/api/collections/wgs/records${query}`);
      assert.deepEqual(body.items, [], query);
    }
  });
  it('without signing in you see none', async () => {
    assert.deepEqual((await server.anonymous.list('wgs')).body.items, []);
    refused(await server.anonymous.get('wgs', wg));
  });
  it('nobody creates, changes or deletes one directly, not even a member', async () => {
    for (const user of [alice, carol, dave, server.anonymous]) {
      refused(await user.add('wgs', { name: 'Mine', count: 1, maxMembers: 99 }));
      refused(await user.edit('wgs', wg, { name: 'Renamed' }));
      refused(await user.edit('wgs', wg, { count: 0 }));
      refused(await user.edit('wgs', wg, { maxMembers: 99 }));
      refused(await user.remove('wgs', wg));
    }
  });
});

describe('invites', () => {
  it('nobody gets to see or change them past the server, not even a member', async () => {
    const code = await inviteOf(alice);
    const { body } = await server.admin.list('invites');
    const { id } = body.items.find((invite) => invite.code === code);
    for (const user of [alice, carol, dave, server.anonymous]) {
      refused(await user.list('invites'));
      refused(await user.get('invites', id));
      refused(await user.edit('invites', id, { code: 'MINE' }));
      refused(await user.remove('invites', id));
      refused(await user.add('invites',
        { wg: otherWg, code: 'MINE', expires: '2099-01-01 00:00:00.000Z' }));
    }
  });
  it('cannot be guessed with a filter', async () => {
    const code = await inviteOf(alice);
    for (const user of [alice, dave]) {
      const { status, body } = await user.send('GET', '/api/collections/wgs/records?filter='
        + encodeURIComponent(`invites_via_wg.code ~ "${code.slice(0, 1)}"`));
      assert.ok(status !== 200 || body.items.length === 0);
    }
  });
});

describe('wg_plans', () => {
  it('members can read their own plan and no other', async () => {
    for (const user of [alice, bob]) {
      assert.deepEqual((await user.list('wg_plans')).body.items.map((p) => p.wg), [wg]);
    }
  });
  it('outsiders cannot read the chores', async () => {
    refused(await carol.get('wg_plans', plan.id));
    refused(await dave.get('wg_plans', plan.id));
    refused(await server.anonymous.get('wg_plans', plan.id));
    assert.deepEqual((await dave.list('wg_plans')).body.items, []);
    assert.deepEqual((await server.anonymous.list('wg_plans')).body.items, []);
  });
  it('outsiders cannot read them through another collection', async () => {
    for (const user of [dave, carol]) {
      const { body } = await user.send('GET',
        '/api/collections/wgs/records?expand=wg_plans_via_wg,members_via_wg');
      assert.ok(!JSON.stringify(body.items).includes(wg));
    }
  });
  it('outsiders cannot guess them with a filter', async () => {
    const filter = encodeURIComponent('wg_plans_via_wg.roles ~ "Kitchen"');
    const { status, body } = await dave.send('GET',
      `/api/collections/wgs/records?filter=${filter}`);
    assert.ok(status !== 200 || body.items.length === 0,
      `a filter gave away ${body.items?.length} WGs`);
  });
  it('members can change the algorithm and the repeat window', async () => {
    assert.equal((await bob.edit('wg_plans', plan.id,
      { algorithm: 'fixed', noRepeatWindow: 2 })).status, 200);
    refused(await bob.edit('wg_plans', plan.id, { algorithm: 'whatever' }));
  });
  it('outsiders cannot change anything', async () => {
    for (const user of [carol, dave, server.anonymous]) {
      refused(await user.edit('wg_plans', plan.id, { algorithm: 'random' }));
    }
  });
  for (const change of [{ ticks: {} }, { roles: [] }, { week: 1 }, { 'week+': 1 },
    { 'week-': 1 }, { wg: 'x' }, { 'wg-': 'x' }]) {
    it(`members cannot overwrite ${Object.keys(change)[0]} directly`, async () => {
      refused(await alice.edit('wg_plans', plan.id, change));
    });
  }
  it('nobody creates or deletes a plan', async () => {
    for (const user of [alice, dave]) {
      refused(await user.add('wg_plans', { wg, week: 1, algorithm: 'fixed' }));
      refused(await user.remove('wg_plans', plan.id));
    }
  });
});

describe('members', () => {
  it('members see each other', async () => {
    const { body } = await alice.list('members');
    assert.deepEqual(body.items.map((m) => m.name).sort(), ['Alice', 'Bob']);
  });
  it('outsiders see nobody', async () => {
    const id = (await memberOf(alice)).id;
    for (const user of [carol, dave, server.anonymous]) {
      refused(await user.get('members', id));
      assert.ok(!(await user.list('members')).body.items.some((m) => m.wg === wg));
    }
  });
  it('you can set your own availability', async () => {
    const id = (await memberOf(bob)).id;
    assert.equal((await bob.edit('members', id, { active: false })).body.active, false);
    assert.equal((await bob.edit('members', id, { active: true })).body.active, true);
  });
  it('you cannot set a housemate\'s', async () => {
    refused(await alice.edit('members', (await memberOf(bob)).id, { active: false }));
  });
  for (const change of [{ slot: 0 }, { 'slot-': 1 }, { 'slot+': 1 }, { name: 'X' },
    { user: 'x' }, { 'user-': 'x' }, { wg: 'x' }, { 'wg+': 'x' }]) {
    it(`you cannot change your own ${Object.keys(change)[0]}`, async () => {
      refused(await bob.edit('members', (await memberOf(bob)).id, change));
    });
  }
  it('you cannot move your membership to another WG', async () => {
    refused(await bob.edit('members', (await memberOf(bob)).id, { wg: otherWg }));
  });
  it('you cannot add yourself or anybody else past the server', async () => {
    for (const user of [dave, alice, server.anonymous]) {
      refused(await user.add('members', { wg, user: dave.id, slot: 2, name: 'Dave', active: true }));
    }
  });
  it('you cannot throw out a housemate', async () => {
    refused(await alice.remove('members', (await memberOf(bob)).id));
    refused(await dave.remove('members', (await memberOf(bob)).id));
    assert.equal((await server.members(wg)).length, 2);
  });
});

describe('server functions', () => {
  const calls = () => [['wgs', { name: 'X', week: 1, roles: [] }], ['join', { code: 'X' }],
    ['invited', { code: 'X' }], ['leave'], ['invite'], ['ticks', { ticks: {} }], ['roles', { roles: [] }], ['week', { week: 1 }]];
  it('need a signed-in user', async () => {
    for (const [path, body] of calls()) {
      assert.equal((await server.anonymous.call(path, body)).status, 401, path);
    }
  });
  it('work on your own WG only, whatever else the request says', async () => {
    const { status } = await carol.call('ticks',
      { wg, id: wg, ticks: { Kitchen: { Dishes: true } } });
    assert.equal(status, 200);
    assert.equal((await server.plan(wg)).ticks.Kitchen.Dishes, false);
    assert.equal((await server.plan(otherWg)).ticks.Kitchen.Dishes, true);
  });
  it('say so when you have no WG', async () => {
    for (const [path, body] of calls().slice(4)) {
      assert.deepEqual(await dave.call(path, body),
        { status: 409, body: { result: 'no_wg' } }, path);
    }
  });
});

it('after leaving, the WG is closed to you', async () => {
  const guest = await server.user('Guest');
  await guest.call('join', { code: await inviteOf(alice) });
  assert.equal((await guest.get('wg_plans', plan.id)).status, 200);
  await guest.call('leave');
  refused(await guest.get('wg_plans', plan.id));
  refused(await guest.edit('wg_plans', plan.id, { algorithm: 'random' }));
  assert.deepEqual((await guest.list('members')).body.items, []);
});
