// Accounts and live updates.
import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { household, listen, startServer, until } from './server.mjs';

let server;
before(async () => { server = await startServer(); });
after(() => server?.stop());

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
