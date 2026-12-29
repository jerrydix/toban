// What the server functions do, including two people doing it at once.
import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { household, inviteOf, ROLES, startServer, WEEK, weekIn } from './server.mjs';

let server;
before(async () => { server = await startServer(); });
after(() => server?.stop());

const people = (n) => Promise.all(Array.from({ length: n }, (_, i) => server.user(`P${i}`)));
const wgOf = async (user) => (await user.get('users', user.id)).body.wg;
const count = async (wg) => (await server.admin.get('wgs', wg)).body.count;
const slots = async (wg) => (await server.members(wg)).map((m) => m.slot);
const tick = (user, role, chore, done = true) =>
  user.call('ticks', { ticks: { [role]: { [chore]: done } } });

describe('create', () => {
  it('sets up the WG, the plan, the member and the user', async () => {
    const [anna] = await people(1);
    const { status, body } = await anna.call('wgs',
      { name: '  Sunny flat ', week: WEEK, roles: ROLES });
    assert.equal(status, 200);
    const wg = (await server.admin.get('wgs', body.id)).body;
    assert.deepEqual([wg.name, wg.count, wg.maxMembers], ['Sunny flat', 1, 4]);
    const plan = await server.plan(body.id);
    assert.deepEqual(plan.ticks,
      { Kitchen: { Dishes: false, Stove: false }, Bathroom: { Sink: false } });
    assert.deepEqual(plan.roles.map((r) => r.name), ['Kitchen', 'Bathroom']);
    assert.deepEqual([plan.week, plan.algorithm, plan.noRepeatWindow], [WEEK, 'rotating', 1]);
    const [member] = await server.members(body.id);
    assert.deepEqual([member.user, member.slot, member.name, member.active],
      [anna.id, 0, 'P0', true]);
    assert.equal(await wgOf(anna), body.id);
  });
  it('works without any roles', async () => {
    const [anna] = await people(1);
    const { body } = await anna.call('wgs', { name: 'Empty', week: WEEK, roles: [] });
    const plan = await server.plan(body.id);
    assert.deepEqual([plan.ticks, plan.roles], [{}, []]);
  });
  it('does not tell that somebody else has the same name', async () => {
    const answers = await Promise.all((await people(2)).map((u) =>
      u.call('wgs', { name: 'Same name', week: WEEK, roles: [] })));
    assert.deepEqual(answers.map((a) => a.status), [200, 200]);
    assert.notEqual(answers[0].body.id, answers[1].body.id);
  });
  it('leaves nothing behind when something is wrong', async () => {
    const [anna] = await people(1);
    for (const bad of [{ name: '', week: 1 }, { name: 'Bad', week: 0 }, { name: 'Bad', week: 54 },
      { name: 'Bad' }, { name: 'Bad', week: 1, roles: 'x' }, { name: 'x'.repeat(101), week: 1 },
      { name: 'Bad', week: 1, roles: [{ name: 'R' }] },
      { name: 'Bad', week: 1, roles: [{ name: 'R', tasks: [{}] }] }]) {
      assert.equal((await anna.call('wgs', bad)).status, 400, JSON.stringify(bad));
    }
    const { body } = await server.admin.send('GET',
      `/api/collections/wgs/records?filter=${encodeURIComponent('name="Bad"')}`);
    assert.equal(body.totalItems, 0);
    assert.equal(await wgOf(anna), '');
  });
  it('is refused while you live somewhere else', async () => {
    const [anna] = await people(1);
    const wg = await household(anna);
    assert.deepEqual(await anna.call('wgs', { name: 'Second', week: 1, roles: [] }),
      { status: 409, body: { result: 'already_in_wg' } });
    assert.equal(await wgOf(anna), wg);
  });
});

describe('invite', () => {
  /** As if the code had been made some days ago. */
  const expireIn = async (wg, ms) => {
    const { body } = await server.admin.send('GET',
      `/api/collections/invites/records?filter=${encodeURIComponent(`wg="${wg}"`)}`);
    await server.admin.edit('invites', body.items[0].id,
      { expires: new Date(Date.now() + ms).toISOString() });
  };

  it('is the same code for everybody who lives there, for a week', async () => {
    const [a, b] = await people(2);
    await household(a, b);
    const answers = await Promise.all([a, b, a].map((u) => u.call('invite')));
    const [{ code }] = answers.map((x) => x.body);
    assert.match(code, /^[2-9B-DF-HJKMNP-TV-Z]{8}$/);
    for (const { status, body } of answers) {
      assert.deepEqual([status, body.code], [200, code]);
      const days = (Date.parse(body.expires) - Date.now()) / 864e5;
      assert.ok(days > 6.99 && days <= 7, `${days}`);
    }
  });
  it('is different for each WG', async () => {
    const [a, b] = await people(2);
    await Promise.all([household(a), household(b)]);
    assert.notEqual(await inviteOf(a), await inviteOf(b));
  });
  it('says where it leads, however it was typed', async () => {
    const [a, guest] = await people(2);
    const wg = await household(a);
    const { name } = (await server.admin.get('wgs', wg)).body;
    const code = await inviteOf(a);
    for (const typed of [code, code.toLowerCase(), `${code.slice(0, 4)}-${code.slice(4)}`,
      ` ${code.slice(0, 4)} ${code.slice(4)}\n`]) {
      assert.deepEqual(await guest.call('invited', { code: typed }),
        { status: 200, body: { name } }, typed);
    }
    // Asking is not joining.
    assert.equal(await wgOf(guest), '');
  });
  it('a wrong code leads nowhere', async () => {
    const [a, guest] = await people(2);
    const wg = await household(a);
    const code = await inviteOf(a);
    for (const wrong of ['', undefined, null, 'ABCDEFGH', code.slice(1), `${code}2`, wg, '%', {}, [code, code]]) {
      for (const path of ['invited', 'join']) {
        assert.deepEqual(await guest.call(path, { code: wrong }),
          { status: 404, body: { result: 'missing' } }, `${path} ${JSON.stringify(wrong)}`);
      }
    }
    assert.equal(await wgOf(guest), '');
  });
  it('a new code replaces the old one', async () => {
    const [a, guest] = await people(2);
    await household(a);
    const old = await inviteOf(a);
    const { body } = await a.call('invite', { renew: true });
    assert.notEqual(body.code, old);
    assert.equal((await guest.call('join', { code: old })).body.result, 'missing');
    assert.equal(await inviteOf(a), body.code);
    assert.equal((await guest.call('join', { code: body.code })).status, 200);
  });
  it('runs out, and asking again makes a new one', async () => {
    const [a, guest] = await people(2);
    const wg = await household(a);
    const old = await inviteOf(a);
    await expireIn(wg, -1000);
    for (const path of ['invited', 'join']) {
      assert.equal((await guest.call(path, { code: old })).body.result, 'missing');
    }
    assert.notEqual(await inviteOf(a), old);
  });
  it('asking again before that gives it another week', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    const code = await inviteOf(a);
    await expireIn(wg, 3600e3);
    const { body } = await a.call('invite');
    assert.equal(body.code, code);
    assert.ok(Date.parse(body.expires) - Date.now() > 6.99 * 864e5);
  });
  it('whoever moves out cannot come back with it', async () => {
    const [a, b] = await people(2);
    await household(a, b);
    const code = await inviteOf(b);
    await b.call('leave');
    assert.equal((await b.call('join', { code })).body.result, 'missing');
    assert.notEqual(await inviteOf(a), code);
  });
  it('there is none for a full WG, and none without a WG', async () => {
    const [a, b, c, d, late] = await people(5);
    await household(a, b, c);
    const code = await inviteOf(a);
    await d.call('join', { code });
    assert.deepEqual(await a.call('invite'), { status: 409, body: { result: 'full' } });
    assert.deepEqual(await late.call('invited', { code }),
      { status: 409, body: { result: 'full' } });
    assert.deepEqual(await late.call('invite'), { status: 409, body: { result: 'no_wg' } });
  });
});

describe('join and leave', () => {
  it('fills the slots in order, then says full', async () => {
    const [a, b, c, d, late] = await people(5);
    const wg = await household(a);
    const code = await inviteOf(a);
    for (const user of [b, c, d]) {
      assert.deepEqual(await user.call('join', { code }),
        { status: 200, body: { result: 'joined', id: wg } });
    }
    assert.deepEqual(await slots(wg), [0, 1, 2, 3]);
    assert.deepEqual(await late.call('join', { code }),
      { status: 409, body: { result: 'full' } });
    assert.equal(await wgOf(late), '');
  });
  it('ten people at once: three get in, each with their own slot', async () => {
    const [owner, ...rest] = await people(11);
    const wg = await household(owner);
    const code = await inviteOf(owner);
    const answers = await Promise.all(rest.map((u) => u.call('join', { code })));
    assert.equal(answers.filter((a) => a.body.result === 'joined').length, 3);
    assert.equal(answers.filter((a) => a.body.result === 'full').length, 7);
    assert.deepEqual(await slots(wg), [0, 1, 2, 3]);
    assert.equal(await count(wg), 4);
  });
  it('the same person joining five times at once takes one slot', async () => {
    const [a, b] = await people(2);
    const wg = await household(a);
    const code = await inviteOf(a);
    await Promise.all(Array.from({ length: 5 }, () => b.call('join', { code })));
    assert.deepEqual(await slots(wg), [0, 1]);
    assert.equal(await count(wg), 2);
  });
  it('knowing the id of a WG is not enough', async () => {
    const [a, b] = await people(2);
    const wg = await household(a);
    assert.equal((await b.call(`wgs/${wg}/join`)).status, 404);
    assert.equal(await wgOf(b), '');
  });
  it('you cannot be in two WGs', async () => {
    const [a, b] = await people(2);
    const [first] = [await household(a), await household(b)];
    const code = await inviteOf(b);
    assert.equal((await a.call('join', { code })).body.result, 'already_in_wg');
    assert.equal(await wgOf(a), first);
  });
  it('leaving frees the slot for the next one', async () => {
    const [a, b, c, d] = await people(4);
    const wg = await household(a, b, c);
    assert.equal((await b.call('leave')).status, 200);
    assert.equal(await wgOf(b), '');
    assert.deepEqual([await slots(wg), await count(wg)], [[0, 2], 2]);
    await d.call('join', { code: await inviteOf(a) });
    assert.equal((await server.members(wg)).find((m) => m.user === d.id).slot, 1);
  });
  it('the last one out takes the WG and the plan along', async () => {
    const [a, b] = await people(2);
    const wg = await household(a, b);
    await Promise.all([a.call('leave'), b.call('leave')]);
    assert.equal((await server.admin.get('wgs', wg)).status, 404);
    assert.equal(await server.plan(wg), undefined);
    const { body } = await server.admin.list('invites');
    assert.ok(!body.items.some((invite) => invite.wg === wg));
    assert.deepEqual([await wgOf(a), await wgOf(b)], ['', '']);
  });
  it('leaving twice is harmless', async () => {
    const [a] = await people(1);
    await household(a);
    await a.call('leave');
    assert.equal((await a.call('leave')).status, 200);
  });
  it('deleting an account counts as leaving', async () => {
    const [a, b] = await people(2);
    const wg = await household(a, b);
    assert.equal((await server.admin.remove('users', a.id)).status, 204);
    assert.deepEqual([await slots(wg), await count(wg)], [[1], 1]);
    assert.equal((await server.admin.remove('users', b.id)).status, 204);
    assert.equal((await server.admin.get('wgs', wg)).status, 404);
  });
});

describe('ticks', () => {
  it('ticking one chore leaves the others alone', async () => {
    const [a, b] = await people(2);
    const wg = await household(a, b);
    await tick(a, 'Kitchen', 'Dishes');
    const { body } = await tick(b, 'Bathroom', 'Sink');
    const expected = { Kitchen: { Dishes: true, Stove: false }, Bathroom: { Sink: true } };
    assert.deepEqual(body.ticks, expected);
    assert.deepEqual((await server.plan(wg)).ticks, expected);
    await tick(b, 'Kitchen', 'Dishes', false);
    assert.equal((await server.plan(wg)).ticks.Kitchen.Dishes, false);
  });
  it('nothing is lost when everybody ticks at the same moment', async () => {
    const users = await people(4);
    const wg = await household(...users);
    const chores = Array.from({ length: 24 }, (_, i) => `Chore ${i}`);
    await users[0].call('roles',
      { roles: [{ name: 'All', tasks: chores.map((name) => ({ name })) }] });
    const answers = await Promise.all(chores.map((c, i) => tick(users[i % 4], 'All', c)));
    assert.ok(answers.every((a) => a.status === 200));
    assert.ok(Object.values((await server.plan(wg)).ticks.All).every((done) => done));
  });
  it('a chore that is gone does not come back', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    for (const [role, chore] of [['Kitchen', 'Old'], ['Old', 'Dishes'], ['constructor', 'name'],
      ['__proto__', 'x']]) {
      assert.equal((await tick(a, role, chore)).status, 200);
    }
    assert.deepEqual((await server.plan(wg)).ticks,
      { Kitchen: { Dishes: false, Stove: false }, Bathroom: { Sink: false } });
  });
  it('rubbish is refused', async () => {
    const [a] = await people(1);
    await household(a);
    for (const ticks of [undefined, null, [], 'x', { Kitchen: true }, { Kitchen: null },
      { Kitchen: { Dishes: 'yes' } }, { Kitchen: { Dishes: 1 } }]) {
      assert.equal((await a.call('ticks', { ticks })).status, 400, JSON.stringify(ticks));
    }
  });
});

describe('roles', () => {
  it('keeps ticks through renames, new chores start open', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    await tick(a, 'Kitchen', 'Dishes');
    const { status } = await a.call('roles', { roles: [
      { name: 'Hall', tasks: [{ name: 'Floor' }] },
      { name: 'Cooking', was: 'Kitchen', iconCodePoint: 57, iconFontFamily: 'MaterialIcons',
        tasks: [{ name: 'Plates', was: 'Dishes', codePoint: 58, fontFamily: 'MaterialIcons' },
          { name: 'Stove' }, { name: 'New' }] },
    ] });
    assert.equal(status, 200);
    const plan = await server.plan(wg);
    assert.deepEqual(plan.ticks,
      { Hall: { Floor: false }, Cooking: { Plates: true, Stove: false, New: false } });
    assert.deepEqual(plan.roles[1], { name: 'Cooking', iconCodePoint: 57,
      iconFontFamily: 'MaterialIcons', tasks: [
        { name: 'Plates', codePoint: 58, fontFamily: 'MaterialIcons' },
        { name: 'Stove', codePoint: null, fontFamily: null },
        { name: 'New', codePoint: null, fontFamily: null }] });
  });
  it('swapping two names swaps their ticks', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    await a.call('roles', { roles: [{ name: 'A', tasks: [{ name: 'x' }] },
      { name: 'B', tasks: [{ name: 'x' }] }] });
    await tick(a, 'A', 'x');
    await a.call('roles', { roles: [{ name: 'B', was: 'A', tasks: [{ name: 'x' }] },
      { name: 'A', was: 'B', tasks: [{ name: 'x' }] }] });
    assert.deepEqual((await server.plan(wg)).ticks, { B: { x: true }, A: { x: false } });
  });
  it('a tick made during the edit survives the save', async () => {
    const [a, b] = await people(2);
    const wg = await household(a, b);
    await Promise.all([tick(b, 'Bathroom', 'Sink'), a.call('roles', { roles: ROLES })]);
    assert.equal((await server.plan(wg)).ticks.Bathroom.Sink, true);
  });
  it('keeps the order of the roles', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    const names = ['Z', 'a', 'M', '10', '2', 'ä'];
    await a.call('roles', { roles: names.map((name) => ({ name, tasks: [] })) });
    assert.deepEqual((await server.plan(wg)).roles.map((r) => r.name), names);
  });
  it('rubbish is refused and changes nothing', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    for (const roles of [undefined, null, {}, 'x', [null], [{ name: '', tasks: [] }],
      [{ name: 1, tasks: [] }], [{ name: 'R', tasks: [{ name: '' }] }]]) {
      assert.equal((await a.call('roles', { roles })).status, 400, JSON.stringify(roles));
    }
    assert.equal((await server.plan(wg)).roles.length, 2);
  });
});

describe('new week', () => {
  const now = weekIn(0);

  it('clears the ticks once, whoever comes first', async () => {
    const users = await people(4);
    const wg = await household(...users);
    await tick(users[0], 'Kitchen', 'Dishes');
    const first = await users[0].call('week', { week: now });
    assert.deepEqual(first.body, { week: now,
      ticks: { Kitchen: { Dishes: false, Stove: false }, Bathroom: { Sink: false } } });
    await tick(users[1], 'Bathroom', 'Sink');
    // The others only open the app now. The new tick must survive that.
    const later = await Promise.all(users.slice(1).map((u) => u.call('week', { week: now })));
    for (const { body } of later) assert.equal(body.ticks.Bathroom.Sink, true);
    assert.equal((await server.plan(wg)).ticks.Bathroom.Sink, true);
  });
  it('a phone with a wrong clock clears nothing', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    await a.call('week', { week: now });
    await tick(a, 'Kitchen', 'Dishes');
    for (const days of [-7, 7, 28]) {
      const { status, body } = await a.call('week', { week: weekIn(days) });
      assert.deepEqual([status, body.week, body.ticks.Kitchen.Dishes], [200, now, true], `${days}`);
    }
    assert.equal((await server.plan(wg)).week, now);
  });
  it('a week that does not exist is refused', async () => {
    const [a] = await people(1);
    const wg = await household(a);
    await tick(a, 'Kitchen', 'Dishes');
    for (const week of [undefined, null, 0, 54, 1.5, 'x', String(WEEK)]) {
      assert.equal((await a.call('week', { week })).status, 400, String(week));
    }
    const plan = await server.plan(wg);
    assert.deepEqual([plan.week, plan.ticks.Kitchen.Dishes], [WEEK, true]);
  });
});
