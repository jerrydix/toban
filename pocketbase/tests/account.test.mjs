// Accounts and live updates.
import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { household, listen, startServer, until } from './server.mjs';

let server;
before(async () => { server = await startServer(); });
after(() => server?.stop());

// The smallest PNG there is.
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');

const signUp = (body) => server.anonymous.add('users',
  { password: server.PASSWORD, passwordConfirm: server.PASSWORD, ...body });

describe('accounts', () => {
  it('without a name you are called like your address', async () => {
    assert.equal((await signUp({ email: 'greta@example.com' })).body.name, 'greta');
    assert.equal((await signUp({ email: 'emil@example.com', name: '  ' })).body.name, 'emil');
    assert.equal((await signUp({ email: 'ida@example.com', name: ' Ida ' })).body.name, 'Ida');
  });
  it('an address can be used once', async () => {
    await signUp({ email: 'once@example.com' });
    assert.equal((await signUp({ email: 'once@example.com' })).status, 400);
  });
  it('you stay signed in for a year', async () => {
    const { token } = await server.user();
    const { exp } = JSON.parse(Buffer.from(token.split('.')[1], 'base64url'));
    const days = (exp - Date.now() / 1000) / 86400;
    assert.ok(days > 364 && days <= 365, `${days} days`);
  });
  it('mails come from toban and link to the real address', async () => {
    const { meta } = (await server.admin.send('GET', '/api/settings')).body;
    assert.deepEqual([meta.appName, meta.senderName, meta.appURL, meta.senderAddress],
      ['toban', 'toban', 'https://toban.jeremydix.com', 'chores@jeremydix.com']);
  });
});

describe('your name', () => {
  it('housemates see the new one, right away', async () => {
    const [a, b] = [await server.user('Ann'), await server.user('Ben')];
    const wg = await household(a, b);
    const live = await listen(server.url, b, ['members/*']);
    const { status, body } = await a.edit('users', a.id, { name: '  Anna ' });
    assert.deepEqual([status, body.name], [200, 'Anna']);
    await until(() => live.events.some((e) => e.record.name === 'Anna'), 'the new name');
    assert.deepEqual((await server.members(wg)).map((m) => m.name), ['Anna', 'Ben']);
    live.close();
  });
  it('cannot be empty, and then nothing changes', async () => {
    const a = await server.user('Ann');
    const wg = await household(a);
    for (const name of ['', '   ', 'x'.repeat(256)]) {
      const { status, body } = await a.edit('users', a.id, { name });
      assert.equal(status, 400);
      assert.ok(body.data.name, JSON.stringify(body));
    }
    assert.equal((await a.get('users', a.id)).body.name, 'Ann');
    assert.equal((await server.members(wg))[0].name, 'Ann');
  });
  it('changing something else leaves the housemates alone', async () => {
    const a = await server.user('Ann');
    const wg = await household(a);
    const [before] = await server.members(wg);
    await a.edit('users', a.id, { emailVisibility: false });
    assert.equal((await server.members(wg))[0].updated, before.updated);
  });
});

describe('your picture', () => {
  const upload = (user, bytes, type = 'image/png') => {
    const form = new FormData();
    form.set('picture', new Blob([bytes], { type }), 'me.png');
    return fetch(`${server.url}/api/collections/users/records/${user.id}`,
      { method: 'PATCH', headers: { Authorization: user.token }, body: form });
  };
  const open = async (owner, file, viewer) => {
    const token = viewer && (await viewer.send('POST', '/api/files/token')).body.token;
    return fetch(`${server.url}/api/files/users/${owner.id}/${file}?token=${token ?? ''}`);
  };

  it('can be set, replaced and removed', async () => {
    const a = await server.user();
    const first = (await (await upload(a, PNG)).json()).picture;
    assert.match(first, /\.png$/);
    const shown = await open(a, first, a);
    assert.equal(shown.status, 200);
    assert.deepEqual(Buffer.from(await shown.arrayBuffer()), PNG);

    const second = (await (await upload(a, PNG)).json()).picture;
    assert.notEqual(second, first);
    assert.equal((await open(a, first, a)).status, 404);
    const { body } = await a.edit('users', a.id, { picture: null });
    assert.equal(body.picture, '');
    assert.equal((await open(a, second, a)).status, 404);
  });
  it('nobody else sees it, not even a housemate', async () => {
    const [a, b] = [await server.user(), await server.user()];
    await household(a, b);
    const { picture } = await (await upload(a, PNG)).json();
    assert.equal((await open(a, picture, a)).status, 200);
    assert.equal((await open(a, picture, b)).status, 404);
    assert.equal((await open(a, picture)).status, 404);
  });
  it('has to be a picture, and a small one', async () => {
    const a = await server.user();
    assert.equal((await upload(a, '<svg onload="alert(1)"></svg>')).status, 400);
    assert.equal((await upload(a, Buffer.concat([PNG, Buffer.alloc(2 ** 21)]))).status, 400);
    assert.equal((await a.get('users', a.id)).body.picture, '');
  });
  it('nobody else can change it', async () => {
    const [a, b] = [await server.user(), await server.user()];
    assert.equal((await upload({ id: a.id, token: b.token }, PNG)).status, 404);
  });
});

describe('your password', () => {
  const change = (user, oldPassword, password) => user.edit('users', user.id,
    { oldPassword, password, passwordConfirm: password });
  const signIn = async (identity, password) => (await server.anonymous.send('POST',
    '/api/collections/users/auth-with-password', { identity, password })).status;

  it('changes with the old one, and signs out everywhere', async () => {
    const a = await server.user();
    assert.equal((await change(a, server.PASSWORD, 'another-one')).status, 200);
    assert.equal(await signIn(a.email, 'another-one'), 200);
    assert.equal(await signIn(a.email, server.PASSWORD), 400);
    assert.equal((await a.send('POST', '/api/collections/users/auth-refresh')).status, 401);
  });
  it('says what is wrong', async () => {
    const a = await server.user();
    assert.equal((await change(a, 'wrong', 'another-one')).body.data.oldPassword.code,
      'validation_invalid_old_password');
    assert.equal((await change(a, server.PASSWORD, 'short')).body.data.password.code,
      'validation_min_text_constraint');
    assert.equal((await a.edit('users', a.id,
      { password: 'another-one', passwordConfirm: 'another-one' })).status, 400);
    assert.equal(await signIn(a.email, server.PASSWORD), 200);
  });
  it('whether there is one is for the server to say', async () => {
    const a = await server.user();
    assert.equal((await a.get('users', a.id)).body.hasPassword, true);
    assert.equal((await a.edit('users', a.id, { hasPassword: false })).status, 404);
  });
});

describe('live updates', () => {
  it('your own record says when you join and leave', async () => {
    const [a, b] = [await server.user(), await server.user()];
    const wg = await household(a);
    const live = await listen(server.url, b, [`users/${b.id}`]);
    await b.call(`wgs/${wg}/join`);
    await until(() => live.events.some((e) => e.record.wg === wg), 'the join');
    await b.call('leave');
    await until(() => live.events.at(-1).record.wg === '', 'leaving');
    live.close();
  });
  it('it also says so when the WG disappears with you', async () => {
    const a = await server.user();
    await household(a);
    const live = await listen(server.url, a, [`users/${a.id}`]);
    await a.call('leave');
    await until(() => live.events.at(-1)?.record.wg === '', 'leaving');
    live.close();
  });
  it('the WG list follows new, changed and deleted WGs', async () => {
    const [watcher, a, b] = [await server.user(), await server.user(), await server.user()];
    const live = await listen(server.url, watcher, ['wgs/*']);
    const wg = await household(a, b);
    await a.call('leave');
    await b.call('leave');
    const mine = () => live.events.filter((e) => e.record.id === wg);
    await until(() => mine().some((e) => e.action === 'delete'), 'the deletion');
    assert.deepEqual(mine().filter((e) => e.action !== 'delete').map((e) => e.record.count),
      [1, 2, 1]);
    live.close();
  });
  it('chores and housemates reach members only, and only while they live there', async () => {
    const [a, b, outsider] = [await server.user(), await server.user(), await server.user()];
    const topics = ['wg_plans/*', 'members/*', `users/${a.id}`];
    // Everybody listens before anything happens, so what they may see has to
    // change while they are connected.
    const [liveB, liveOutsider] = await Promise.all(
      [b, outsider].map((u) => listen(server.url, u, topics)));
    const wg = await household(a, b);
    const plans = (live) => live.events.filter((e) => e.topic === 'wg_plans/*');

    await a.call('ticks', { ticks: { Kitchen: { Dishes: true } } });
    await until(() => plans(liveB).some((e) => e.record.ticks.Kitchen.Dishes), 'the tick');

    await b.call('leave');
    const before = plans(liveB).length;
    await a.call('ticks', { ticks: { Kitchen: { Stove: true } } });
    // Something both may see, to know that the tick would have arrived by now.
    const marks = await Promise.all([b, outsider].map((u) =>
      listen(server.url, u, [`users/${u.id}`])));
    await Promise.all([b, outsider].map((u) => u.edit('users', u.id, { name: 'Mark' })));
    await until(() => marks.every((m) => m.events.length), 'the marker');
    await new Promise((r) => setTimeout(r, 200));

    assert.equal(plans(liveB).length, before);
    assert.deepEqual(liveOutsider.events, []);
    assert.ok(!liveB.events.some((e) => e.topic.startsWith('users/')));
    assert.equal((await server.plan(wg)).ticks.Kitchen.Stove, true);
    for (const live of [liveB, liveOutsider, ...marks]) live.close();
  });
});
