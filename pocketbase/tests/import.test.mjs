// Moving over from Firebase: reading it, importing that, and signing in after.
// What the import should do is compared with the old app's own logic in
// test/backend/import_test.dart.
import assert from 'node:assert/strict';
import { createVerify, generateKeyPairSync } from 'node:crypto';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, it } from 'node:test';
import { plain, readFirebase, signIn } from '../import/export.mjs';
import { startProvider } from './provider.mjs';
import { importFile, startServer } from './server.mjs';

const cleanUp = [];
after(async () => { for (const step of cleanUp.reverse()) await step(); });
function folder() {
  const dir = mkdtempSync(join(tmpdir(), 'chores-import-'));
  cleanUp.push(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

// Firebase's ids are this long, and differ in upper and lower case.
const uid = (name) => `${name}AbCdEfGhIjKlMnOpQrStUvWxYz`.slice(0, 28);
const wgId = (name) => `${name}ZyXwVuTsRqPoNmLkJiHg`.slice(0, 20);
const newId = (id) => id.toLowerCase().slice(0, 15);

const account = (name, more = {}) => ({
  localId: uid(name),
  email: `${name.toLowerCase()}@example.com`,
  emailVerified: false,
  providerUserInfo: [{ providerId: 'password', rawId: `${name.toLowerCase()}@example.com` }],
  ...more,
});
const member = (name, memberID, more = {}) =>
  ({ [uid(name)]: { uid: uid(name), memberID, username: name, active: true, ...more } });
const ROLES = [
  {
    name: 'Kitchen', iconCodePoint: 58732, iconFontFamily: 'MaterialIcons',
    tasks: [{ name: 'Dishes', codePoint: 57690, fontFamily: 'MaterialIcons' }, { name: 'Stove' }],
  },
  { name: 'Bathroom', tasks: [{ name: 'Sink' }] },
];
const wg = (name, more = {}) => ({
  name, count: 2, memberIDs: [0, 1], maxMembers: 4, cw: 40,
  tasks: { Bathroom: { Sink: true }, Kitchen: { Dishes: true, Stove: false } },
  rolesConfig: ROLES, algorithmType: 'fixed', noRepeatWindow: 2, ...more,
});
/** Two people in one flat, nothing wrong with it. */
const simple = (more = {}) => ({
  project: 'chores-test',
  accounts: [account('Ann'), account('Ben')],
  users: {
    [uid('Ann')]: { username: 'Ann', wg: wgId('Flat') },
    [uid('Ben')]: { username: 'Ben', wg: wgId('Flat') },
  },
  wgs: { [wgId('Flat')]: wg('Flat') },
  members: { [wgId('Flat')]: { ...member('Ben', 1), ...member('Ann', 0) } },
  ...more,
});

async function load(dir, data, ...flags) {
  const file = join(folder(), 'firebase.json');
  writeFileSync(file, JSON.stringify(data));
  return importFile(dir, file, ...flags);
}
/** A server with [data] imported, and what the import said. */
async function imported(data) {
  const dir = folder();
  const { status, output } = await load(dir, data);
  assert.equal(status, 0, output);
  const server = await startServer({ dir });
  cleanUp.push(() => server.stop());
  return { server, output, dir };
}
const names = async (server, id) =>
  (await server.members(newId(id))).map((m) => [m.name, m.slot, m.active]);
const userOf = async (server, name) =>
  (await server.admin.get('users', newId(uid(name)))).body;

describe('reading Firebase', () => {
  /** Answers like Google, one entry per page. */
  async function google(pages) {
    const asked = [];
    const server = createServer(async (req, res) => {
      let body = '';
      for await (const chunk of req) body += chunk;
      const url = new URL(req.url, 'http://localhost');
      asked.push({ url, body, method: req.method, token: req.headers.authorization });
      const answer = pages(url, body);
      res.writeHead(answer ? 200 : 403).end(JSON.stringify(answer ?? { error: 'no access' }));
    });
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    cleanUp.push(() => new Promise((resolve) => server.close(resolve)));
    return { url: `http://127.0.0.1:${server.address().port}`, asked };
  }
  const doc = (path, fields) =>
    ({ name: `projects/p/databases/(default)/documents/${path}`, fields });

  it('signs in with the key', async () => {
    const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
    const { url, asked } = await google(() => ({ access_token: 'an-hour' }));
    const key = {
      client_email: 'export@example.com', token_uri: `${url}/token`,
      private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
    };
    assert.equal(await signIn(key), 'an-hour');
    const [head, claim, signature] = new URLSearchParams(asked[0].body).get('assertion').split('.');
    assert.ok(createVerify('RSA-SHA256').update(`${head}.${claim}`)
      .verify(publicKey, signature, 'base64url'));
    const { iss, aud, iat, exp } = JSON.parse(Buffer.from(claim, 'base64url'));
    assert.deepEqual([iss, aud, exp - iat], [key.client_email, key.token_uri, 3600]);
  });

  it('gets every page, never writes, and does not ask for passwords', async () => {
    const { url, asked } = await google((u) => {
      const page = u.searchParams.get('nextPageToken') ?? u.searchParams.get('pageToken');
      if (u.pathname.endsWith('accounts:batchGet')) {
        return page ? { users: [{ localId: 'b', passwordHash: 'secret', salt: 'secret' }] }
          : { users: [{ localId: 'a' }], nextPageToken: 'more' };
      }
      if (u.pathname.endsWith('/users')) {
        return page ? { documents: [doc('users/b', { wg: { integerValue: '-1' } })] }
          : { documents: [doc('users/a', { wg: { stringValue: 'w' } })], nextPageToken: 'more' };
      }
      if (u.pathname.endsWith('/wgs')) return {}; // what an empty collection looks like
      return [
        { document: doc('wgs/w/members/a', { memberID: { integerValue: '0' } }) },
        { document: doc('wgs/w/members/b', { memberID: { integerValue: '1' } }) },
        { readTime: '2026-12-27T00:00:00Z' },
      ];
    });
    const data = await readFirebase({ project: 'p', token: 't', accountsAt: url, firestoreAt: url });
    assert.deepEqual(JSON.parse(JSON.stringify(data.accounts)), [{ localId: 'a' }, { localId: 'b' }]);
    assert.deepEqual(data.users, { a: { wg: 'w' }, b: { wg: -1 } });
    assert.deepEqual(data.wgs, {});
    assert.deepEqual(data.members, { w: { a: { memberID: 0 }, b: { memberID: 1 } } });

    assert.ok(asked.every((r) => r.token === 'Bearer t'));
    assert.deepEqual(asked.filter((r) => r.method !== 'GET').map((r) => r.url.pathname),
      ['/v1/projects/p/databases/(default)/documents:runQuery']);
    const fields = asked[0].url.searchParams.get('fields');
    assert.match(fields, /^nextPageToken,users\(/);
    assert.doesNotMatch(fields, /password|salt/i);
  });

  it('stops when it may not read something', async () => {
    const { url } = await google(() => null);
    await assert.rejects(
      readFirebase({ project: 'p', token: 't', accountsAt: url, firestoreAt: url }),
      /Accounts: Google answered 403[^]*no access/);
  });

  it('unwraps values', () => {
    assert.deepEqual(plain({ mapValue: { fields: {
      list: { arrayValue: { values: [{ integerValue: '3' }, { doubleValue: 1.5 }] } },
      none: { arrayValue: {} },
      empty: { mapValue: {} },
      yes: { booleanValue: true },
      text: { stringValue: '3' },
      nothing: { nullValue: null },
    } } }), { list: [3, 1.5], none: [], empty: {}, yes: true, text: '3', nothing: null });
    assert.throws(() => plain({ timestampValue: 'x' }), /timestampValue/);
  });
});

describe('a WG', () => {
  it('moves over with members, slots, roles and ticks', async () => {
    const { server, output } = await imported(simple());
    assert.equal(output, 'Imported 2 accounts and 1 WGs.\n'
      + '2 of the accounts only sign in by email and need a new password.');
    const id = newId(wgId('Flat'));
    const { body } = await server.admin.get('wgs', id);
    assert.deepEqual([body.name, body.count, body.maxMembers], ['Flat', 2, 4]);
    assert.deepEqual(await names(server, wgId('Flat')), [['Ann', 0, true], ['Ben', 1, true]]);
    assert.equal((await userOf(server, 'Ann')).wg, id);

    const plan = await server.plan(id);
    assert.equal(plan.week, 40);
    assert.equal(plan.algorithm, 'fixed');
    assert.equal(plan.noRepeatWindow, 2);
    assert.deepEqual(plan.ticks, { Kitchen: { Dishes: true, Stove: false }, Bathroom: { Sink: true } });
    assert.deepEqual(plan.roles.map((r) => r.name), ['Kitchen', 'Bathroom']);
    assert.deepEqual(plan.roles[0], {
      name: 'Kitchen', iconCodePoint: 58732, iconFontFamily: 'MaterialIcons',
      tasks: [{ name: 'Dishes', codePoint: 57690, fontFamily: 'MaterialIcons' },
        { name: 'Stove', codePoint: null, fontFamily: null }],
    });
  });

  it('has exactly the ticks its roles need', async () => {
    const { server } = await imported(simple({ wgs: { [wgId('Flat')]: wg('Flat', {
      tasks: { Kitchen: { Dishes: true, Gone: true }, Attic: { Dust: true } },
    }) } }));
    // "Stove" and "Sink" were missing, and could then not be ticked here.
    assert.deepEqual((await server.plan(newId(wgId('Flat')))).ticks,
      { Kitchen: { Dishes: true, Stove: false }, Bathroom: { Sink: false } });
  });

  it('keeps who is away, and the names used in the WG', async () => {
    const { server } = await imported(simple({ members: { [wgId('Flat')]: {
      ...member('Ann', 0, { active: false }), ...member('Ben', 1, { username: 'Benny' }),
    } } }));
    assert.deepEqual(await names(server, wgId('Flat')), [['Ann', 0, false], ['Benny', 1, true]]);
    assert.equal((await userOf(server, 'Ben')).name, 'Ben');
  });

  it('starts without ticks when it is not known which week they are from', async () => {
    const { server } = await imported(simple({ wgs: { [wgId('Flat')]: wg('Flat', { cw: -1 }) } }));
    const plan = await server.plan(newId(wgId('Flat')));
    assert.deepEqual([plan.week, plan.ticks],
      [1, { Kitchen: { Dishes: false, Stove: false }, Bathroom: { Sink: false } }]);
  });

  it('from 2023 gets defaults for what did not exist then', async () => {
    const { server } = await imported(simple({ wgs: { [wgId('Flat')]: {
      name: 'Flat', count: 7, tasks: [true, false],
    } } }));
    const id = newId(wgId('Flat'));
    const { body } = await server.admin.get('wgs', id);
    assert.deepEqual([body.count, body.maxMembers], [2, 4]);
    const plan = await server.plan(id);
    assert.deepEqual([plan.week, plan.ticks, plan.roles, plan.algorithm, plan.noRepeatWindow],
      [1, {}, [], 'rotating', 1]);
  });
});

describe('what does not add up', () => {
  /** The notes, and who is in the flat afterwards. */
  async function result(data) {
    const { server, output } = await imported(data);
    return { server, notes: output.split('\n').filter((l) => l.startsWith('- ')) };
  }

  it('somebody without an account', async () => {
    const { server, notes } = await result(simple({ accounts: [account('Ben')] }));
    assert.deepEqual(notes, ['- "Flat": Ann has no account and is left out.'
      + ' The rota changes, as they had a place in it.']);
    // The others keep their slots, so the next one to join gets the free one.
    assert.deepEqual(await names(server, wgId('Flat')), [['Ben', 1, true]]);
    assert.equal((await server.admin.get('wgs', newId(wgId('Flat')))).body.count, 1);
  });

  it('a WG that no longer exists, and one nobody lives in', async () => {
    const data = simple();
    data.accounts.push(account('Cat'));
    data.users[uid('Cat')] = { username: 'Cat', wg: wgId('Gone') };
    data.members[wgId('Gone')] = member('Cat', 0);
    data.wgs[wgId('Empty')] = wg('Empty');
    const { server, notes } = await result(data);
    assert.deepEqual(notes, [
      '- Cat (cat@example.com) is in no WG now. Their account points at a WG that no longer exists.',
      '- "Empty" has no members and is left out.']);
    assert.equal((await userOf(server, 'Cat')).wg, '');
    assert.equal((await server.admin.list('wgs')).body.totalItems, 1);
  });

  it('listed as a member, but the account says otherwise', async () => {
    const data = simple();
    data.users[uid('Ann')].wg = -1;
    data.users[uid('Ben')].wg = '-1';
    const { server, notes } = await result(data);
    assert.equal(notes.length, 2);
    assert.match(notes[0], /^- "Flat": Ann .* They stay in/);
    assert.deepEqual(await names(server, wgId('Flat')), [['Ann', 0, true], ['Ben', 1, true]]);
    assert.equal((await userOf(server, 'Ben')).wg, newId(wgId('Flat')));
  });

  it('listed in two WGs', async () => {
    const data = simple();
    // Before November, whoever had created a WG stayed listed after leaving.
    data.wgs[wgId('Old')] = wg('Old');
    data.members[wgId('Old')] = {
      someRandomId12345678: { uid: uid('Ann'), memberID: 0, username: 'Ann', active: true },
      ...member('Cat', 1),
    };
    data.accounts.push(account('Cat'));
    data.users[uid('Cat')] = { username: 'Cat', wg: wgId('Old') };
    const { server, notes } = await result(data);
    assert.deepEqual(notes, ['- "Old": Ann (ann@example.com) was still listed and is left out.'
      + ' The rota changes, as they had a place in it.']);
    assert.deepEqual(await names(server, wgId('Old')), [['Cat', 1, true]]);
    assert.deepEqual(await names(server, wgId('Flat')), [['Ann', 0, true], ['Ben', 1, true]]);
  });

  it('listed in several, and the account points at none', async () => {
    const data = simple();
    data.wgs[wgId('Old')] = wg('Old');
    data.members[wgId('Old')] = member('Ann', 0);
    data.users[uid('Ann')].wg = -1;
    const { server, notes } = await result(data);
    assert.match(notes[0], /Ann .* is in no WG now\. .* none, but several list them/);
    assert.equal(notes.length, 4); // out of both, and one of them is empty now
    assert.equal((await userOf(server, 'Ann')).wg, '');
  });

  it('the same slot twice, listed twice, or no slot at all', async () => {
    const data = simple({ accounts: ['Ann', 'Ben', 'Cat'].map((n) => account(n)) });
    data.users[uid('Cat')] = { username: 'Cat', wg: wgId('Flat') };
    data.members[wgId('Flat')] = {
      ...member('Cat', undefined),
      zRandomId12345678901: { uid: uid('Ann'), memberID: 3, username: 'Ann', active: true },
      ...member('Ben', 0),
      ...member('Ann', 0),
    };
    const { server, notes } = await result(data);
    assert.equal(notes.length, 2);
    assert.match(notes[0], /Ann .* was in there twice/);
    assert.match(notes[1], /Cat .* had no place in the rota/);
    // Equal slots in the order the old app used: by id.
    assert.deepEqual(await names(server, wgId('Flat')),
      [['Ann', 0, true], ['Ben', 1, true], ['Cat', 2, false]]);
  });

  it('two WGs with the same name', async () => {
    const data = simple({ accounts: ['Ann', 'Ben', 'Cat'].map((n) => account(n)) });
    data.wgs[wgId('Same')] = wg('Flat');
    data.members[wgId('Same')] = member('Cat', 0);
    data.users[uid('Cat')] = { username: 'Cat', wg: wgId('Same') };
    const { server, notes } = await result(data);
    assert.deepEqual(notes, ['- There is more than one "Flat". One is now called "Flat (2)".']);
    assert.equal((await server.admin.get('wgs', newId(wgId('Same')))).body.name, 'Flat (2)');
  });

  it('accounts nobody can or may sign in to', async () => {
    const data = simple();
    data.accounts.push(account('Dan', { disabled: true }),
      { localId: uid('Eve'), providerUserInfo: [] },
      account('Fay', { providerUserInfo: [{ providerId: 'apple.com', rawId: '1' }] }));
    const { server, notes } = await result(data);
    assert.match(notes[0], /^- dan .* is blocked/);
    assert.match(notes[1], /^- User .* neither an address nor/);
    assert.match(notes[2], /^- fay .* signs in with apple\.com/);
    assert.equal((await server.admin.list('users')).body.totalItems, 3);
  });
});

describe('on a server that is in use', () => {
  it('nothing happens without --replace, which makes a backup first', async () => {
    const { server, dir } = await imported(simple());
    const other = { ...simple(), accounts: [account('Zoe')], users: {}, wgs: {}, members: {} };
    const refused = await load(dir, other);
    assert.equal(refused.status, 1);
    assert.match(refused.output, /^Nothing was imported\. There are 2 accounts and 1 WGs/);
    assert.equal((await server.admin.list('users')).body.totalItems, 2);

    // The server goes on running meanwhile, as it would in its container.
    const { status, output } = await load(dir, other, '--replace');
    assert.equal(status, 0, output);
    const backup = output.match(/^Backup made: (before_import_\d{14}\.zip)$/m)[1];
    for (const [collection, left] of [['users', 1], ['wgs', 0], ['wg_plans', 0], ['members', 0], ['_externalAuths', 0]]) {
      assert.equal((await server.admin.list(collection)).body.totalItems, left, collection);
    }
    const { body } = await server.admin.send('GET', '/api/backups');
    assert.deepEqual(body.map((b) => b.key), [backup]);
  });

  it('it is all or nothing', async () => {
    const { server, dir } = await imported(simple());
    const broken = simple();
    broken.wgs[wgId('Flat')].name = 'x'.repeat(101);
    const { status, output } = await load(dir, broken, '--replace');
    assert.equal(status, 1);
    assert.match(output, /Nothing was imported\. The WG "x+" cannot be saved: name: /);
    assert.deepEqual(await names(server, wgId('Flat')), [['Ann', 0, true], ['Ben', 1, true]]);
  });

  it('a second import gives everybody the same id', async () => {
    const { server, dir } = await imported(simple());
    const before = await userOf(server, 'Ann');
    assert.equal((await load(dir, simple(), '--replace')).status, 0);
    const now = await userOf(server, 'Ann');
    assert.deepEqual([now.id, now.wg], [before.id, before.wg]);
  });
});

describe('signing in afterwards', () => {
  /** Signs [person] in with a stand-in for the provider [name]. */
  async function signInWith(name, server, person) {
    const provider = await startProvider({ person });
    cleanUp.push(() => provider.stop());
    await provider.connect(server.admin, server.url, { name });
    const { body } = await server.anonymous.send('GET', '/api/collections/users/auth-methods');
    const [method] = body.oauth2.providers;
    const redirectURL = provider.returnTo;
    const there = await fetch(method.authURL + encodeURIComponent(redirectURL), { redirect: 'manual' });
    const code = new URL(there.headers.get('location')).searchParams.get('code');
    return server.anonymous.send('POST', '/api/collections/users/auth-with-oauth2',
      { provider: name, code, codeVerifier: method.codeVerifier, redirectURL });
  }
  const linked = (providerId, rawId) => ({ providerUserInfo: [{ providerId, rawId }] });

  it('Google finds the account by its id, even with a new address', async () => {
    const { server } = await imported(simple({
      accounts: [account('Ann', { ...linked('google.com', '1122'), emailVerified: true }), account('Ben')],
    }));
    const { status, body } = await signInWith('google', server,
      { sub: '1122', email: 'new@example.com', email_verified: true, name: 'Somebody' });
    assert.equal(status, 200, JSON.stringify(body));
    assert.equal(body.record.id, newId(uid('Ann')));
    assert.equal(body.record.wg, newId(wgId('Flat')));
    assert.equal(body.record.name, 'Ann');
  });

  it('GitHub too, when it kept the address to itself so far', async () => {
    const { server } = await imported(simple({
      accounts: [account('Ann', { ...linked('github.com', '777'), email: undefined }), account('Ben')],
    }));
    assert.equal((await userOf(server, 'Ann')).email, '');
    const { status, body } = await signInWith('github', server, {
      id: 777, login: 'ann', name: 'Ann',
      emails: [{ email: 'ann@example.com', primary: true, verified: true }],
    });
    assert.equal(status, 200, JSON.stringify(body));
    assert.equal(body.record.id, newId(uid('Ann')));
    assert.equal(body.record.email, 'ann@example.com');
    // Leaving saves the account, which does not work without an address.
    const ann = await fetch(`${server.url}/api/chores/leave`,
      { method: 'POST', headers: { Authorization: body.token } });
    assert.equal(ann.status, 200);
  });

  it('by email only after setting a new password', async () => {
    const { server } = await imported(simple());
    const { status } = await server.anonymous.send('POST',
      '/api/collections/users/auth-with-password',
      { identity: 'ann@example.com', password: server.PASSWORD });
    assert.equal(status, 400);
    assert.equal((await userOf(server, 'Ann')).verified, false);
  });
});
