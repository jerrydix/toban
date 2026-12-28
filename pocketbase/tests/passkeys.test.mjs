// Passkeys and codes from an authenticator app.
import assert from 'node:assert/strict';
import { generateKeyPairSync, randomBytes } from 'node:crypto';
import { after, before, beforeEach, describe, it } from 'node:test';
import { code as show, newDevice, now } from './authenticator.mjs';
import { startProvider } from './provider.mjs';
import { startServer } from './server.mjs';

let server, provider, origin;
before(async () => {
  [server, provider] = await Promise.all([startServer(), startProvider()]);
  await provider.connect(server.admin, server.url);
  origin = server.url.replace('127.0.0.1', 'localhost');
  await server.admin.send('PATCH', '/api/settings', { meta: { appURL: `${origin}/` } });
});
after(() => Promise.all([server?.stop(), provider?.stop()]));

const ok = ({ status, body }) => {
  assert.equal(status, 200, JSON.stringify(body));
  return body;
};
const refused = ({ status, body }, result) => {
  assert.equal(status, 400, JSON.stringify(body));
  if (result) assert.deepEqual(body, { result });
};

/** Adds a passkey to the account of [user]. */
const add = async (user, device, changes) => user.call('passkeys/add',
  device.create(ok(await user.call('passkeys/ask-to-add')), changes));
const askToSignIn = async () => ok(await server.anonymous.call('passkeys/ask-to-sign-in'));
const enter = async (device, changes) => server.anonymous.call('passkeys/sign-in',
  device.use(await askToSignIn(), changes));
const passkeys = async (user) => (await user.list('passkeys')).body.items;
const withPassword = (user, password = server.PASSWORD, as = server.anonymous) => as.send('POST',
  '/api/collections/users/auth-with-password', { identity: user.email, password });

/** Signs in with the provider, and links it to [user] if there is one. */
const withProvider = async (user = server.anonymous) => {
  const { body } = await server.anonymous.send('GET', '/api/collections/users/auth-methods');
  const [method] = body.oauth2.providers;
  const back = `${server.url}/api/toban/signed-in`;
  let url = method.authURL + encodeURIComponent(back);
  for (let i = 0; i < 2; i++) {
    url = (await fetch(url, { redirect: 'manual' })).headers.get('location');
  }
  return user.send('POST', '/api/collections/users/auth-with-oauth2', {
    provider: 'oidc', code: new URL(url, back).searchParams.get('code'),
    codeVerifier: method.codeVerifier, redirectURL: back,
  });
};
let counter = 0;
beforeEach(() => {
  provider.person = {
    sub: `sub-${counter}`, email: `provided${counter++}@example.com`, email_verified: true, name: 'P',
  };
});

describe('a passkey', () => {
  for (const kind of ['ec', 'rsa']) {
    it(`signs in to the account it was added to (${kind})`, async () => {
      const [me, other] = [await server.user('Me'), await server.user('Other')];
      const device = newDevice({ origin, kind });
      ok(await add(me, device));
      ok(await add(other, newDevice({ origin, kind })));
      for (let i = 0; i < 2; i++) {
        const { token, record } = ok(await enter(device));
        assert.equal(record.id, me.id);
        assert.equal((await server.holder(token).get('users', me.id)).status, 200);
      }
    });
  }
  it('says who keeps it, and nothing else about it', async () => {
    const me = await server.user();
    ok(await add(me, newDevice({ origin, keeper: Buffer.from('fbfc3007154e4ecc8c0b6e020557d7bd', 'hex') })));
    const device = newDevice({ origin });
    ok(await add(me, device));
    ok(await enter(device));
    const [apple, unknown] = await passkeys(me);
    assert.deepEqual(Object.keys(apple).sort(),
      ['collectionId', 'collectionName', 'created', 'id', 'lastUsed', 'name', 'user']);
    assert.deepEqual([apple.name, unknown.name], ['Apple Passwords', '']);
    assert.equal(apple.lastUsed, '');
    assert.ok(unknown.lastUsed);
  });
  it('is offered once for each device', async () => {
    const [me, device] = [await server.user(), newDevice({ origin })];
    ok(await add(me, device));
    const { excludeCredentials } = ok(await me.call('passkeys/ask-to-add'));
    assert.deepEqual(excludeCredentials,
      [{ type: 'public-key', id: device.passkeys[0].id.toString('base64url') }]);
    assert.equal((await add(me, device, { id: device.passkeys[0].id })).status, 400);
  });
  it('can be removed, by nobody else, and is of no use then', async () => {
    const [me, other, device] = [await server.user(), await server.user(), newDevice({ origin })];
    ok(await add(me, device));
    const [{ id }] = await passkeys(me);
    assert.deepEqual(await passkeys(other), []);
    assert.equal((await other.remove('passkeys', id)).status, 404);
    assert.equal((await me.edit('passkeys', id, { user: other.id })).status, 403);
    assert.equal((await me.remove('passkeys', id)).status, 204);
    refused(await enter(device), 'unknown_passkey');
  });
  it('goes with the account', async () => {
    const [me, device] = [await server.user(), newDevice({ origin })];
    ok(await add(me, device));
    await server.admin.remove('users', me.id);
    refused(await enter(device), 'unknown_passkey');
  });
  it('cannot be written by hand', async () => {
    const me = await server.user();
    assert.equal((await me.add('passkeys', { user: me.id, credential: 'x', data: {} })).status, 403);
    assert.equal((await server.anonymous.call('passkeys/ask-to-add')).status, 401);
    assert.equal((await server.anonymous.call('passkeys/add', {})).status, 401);
  });
});

describe('cheating with a passkey', () => {
  let me, device;
  before(async () => {
    [me, device] = [await server.user('Me'), newDevice({ origin, counts: true })];
    ok(await add(me, device));
  });
  const wrong = {
    'from another website': { client: { origin: 'https://evil.example' } },
    'from another port': { client: { origin: 'http://localhost:1' } },
    'inside another website': { client: { crossOrigin: true } },
    'for another website': { host: 'evil.example' },
    'nobody unlocked the device': { flags: 1 },
    'nobody was there': { flags: 4 },
    'signed with another key': {
      privateKey: generateKeyPairSync('ec', { namedCurve: 'P-256' }).privateKey,
    },
    'an answer to something else': { client: { type: 'webauthn.create' } },
    'for another account': { user: Buffer.from('somebodyelse123') },
    'for no account': { user: Buffer.alloc(0) },
    'a challenge of their own': { client: { challenge: randomBytes(32).toString('base64url') } },
  };
  for (const [name, changes] of Object.entries(wrong)) {
    it(name, async () => refused(await enter(device, changes)));
  }
  it('the same answer twice', async () => {
    const answer = device.use(await askToSignIn());
    ok(await server.anonymous.call('passkeys/sign-in', answer));
    refused(await server.anonymous.call('passkeys/sign-in', answer));
  });
  it('a changed answer', async () => {
    for (const value of [undefined, '', '!', 'AAAA', 5, null, {}]) {
      for (const part of ['clientDataJSON', 'authenticatorData', 'signature', 'userHandle']) {
        const answer = device.use(await askToSignIn());
        answer.response[part] = value;
        refused(await server.anonymous.call('passkeys/sign-in', answer));
      }
      for (const part of ['id', 'rawId', 'type', 'response']) {
        refused(await server.anonymous.call('passkeys/sign-in',
          { ...device.use(await askToSignIn()), [part]: value }));
      }
    }
    refused(await server.anonymous.call('passkeys/sign-in', {}));
  });
  it('a key of their own under the name of another', async () => {
    const mine = newDevice({ origin });
    ok(await add(await server.user(), mine));
    const answer = mine.use(await askToSignIn(), { user: device.passkeys[0].user });
    refused(await server.anonymous.call('passkeys/sign-in',
      { ...answer, id: device.passkeys[0].id.toString('base64url') }));
  });
  it('a copy of the device', async () => {
    const passkey = { ...device.passkeys[0] };
    ok(await enter(device));
    refused(await enter(device, { passkey }));
    ok(await enter(device));
  });
  it('a question that was meant for somebody or something else', async () => {
    const other = await server.user();
    const mine = newDevice({ origin });
    const forMe = mine.create(ok(await me.call('passkeys/ask-to-add')));
    assert.equal((await other.call('passkeys/add', forMe)).status, 403);
    const signIn = await askToSignIn();
    refused(await other.call('passkeys/add', mine.create(
      { ...signIn, rp: { id: 'localhost' }, user: { id: 'x' } })));
    refused(await server.anonymous.call('passkeys/sign-in', device.use(
      { ...ok(await me.call('passkeys/ask-to-add')), rpId: 'localhost' })));
    refused(await server.anonymous.call('passkeys/sign-up',
      mine.create(ok(await me.call('passkeys/ask-to-add')))));
    assert.deepEqual(await passkeys(other), []);
  });
  it('a passkey that somebody else has already', async () => {
    const other = await server.user();
    // Pretends to have the one of [me].
    const { status } = await add(other, newDevice({ origin }), { id: device.passkeys[0].id });
    assert.equal(status, 400);
    assert.equal(ok(await enter(device)).record.id, me.id);
  });
  it('a new passkey from another website, or without unlocking', async () => {
    const other = await server.user();
    for (const changes of [{ client: { origin: 'https://evil.example' } }, { host: 'evil.example' },
      { flags: 65 }, { flags: 5 }, { client: { type: 'webauthn.get' } }]) {
      refused(await add(other, newDevice({ origin }), changes));
    }
    assert.deepEqual(await passkeys(other), []);
  });
});

describe('a new account with a passkey', () => {
  const ask = (body) => server.anonymous.call('passkeys/ask-to-sign-up', body);
  it('has no password, and everything else', async () => {
    const device = newDevice({ origin });
    const options = ok(await ask({ name: ' Ann ', email: ' ann@example.com ' }));
    assert.deepEqual([options.user.name, options.user.displayName], ['ann@example.com', 'Ann']);
    const { record, token } = ok(await server.anonymous.call('passkeys/sign-up', device.create(options)));
    assert.deepEqual([record.name, record.email, record.hasPassword, record.hasCodes, record.verified],
      ['Ann', 'ann@example.com', false, false, false]);
    assert.equal(Buffer.from(options.user.id, 'base64url').toString(), record.id);
    assert.equal((await passkeys(server.holder(token))).length, 1);
    assert.equal(ok(await enter(device)).record.id, record.id);
  });
  it('without a name you are called like your address', async () => {
    const options = ok(await ask({ email: 'greta.g@example.com' }));
    const { record } = ok(await server.anonymous.call('passkeys/sign-up',
      newDevice({ origin }).create(options)));
    assert.equal(record.name, 'greta.g');
  });
  it('hears about a wrong address before there is a passkey', async () => {
    const { email } = await server.user();
    for (const [address, code] of [['', 'validation_required'], ['a@b', 'validation_is_email'],
      [email, 'validation_not_unique']]) {
      const { status, body } = await ask({ name: 'A', email: address });
      assert.deepEqual([status, body.data?.email?.code], [400, code], address);
    }
  });
  it('is not made twice, or for an address that is taken by now', async () => {
    const options = [ok(await ask({ email: 'late@example.com' })), ok(await ask({ email: 'late@example.com' }))];
    const answers = options.map((o) => newDevice({ origin }).create(o));
    ok(await server.anonymous.call('passkeys/sign-up', answers[0]));
    refused(await server.anonymous.call('passkeys/sign-up', answers[0]));
    const { status, body } = await server.anonymous.call('passkeys/sign-up', answers[1]);
    assert.deepEqual([status, body.data.email.code], [400, 'validation_not_unique']);
  });
  it('is not possible while signing up is switched off', async () => {
    const { body: { createRule } } = await server.admin.send('GET', '/api/collections/users');
    await server.admin.send('PATCH', '/api/collections/users', { createRule: null });
    assert.equal((await ask({ email: 'closed@example.com' })).status, 403);
    await server.admin.send('PATCH', '/api/collections/users', { createRule });
  });
});

/** Lets the server forget which code was the last one, instead of waiting. */
const reset = async (user, changes = { step: 0 }) => {
  const { body } = await server.admin.send('GET',
    `/api/collections/codes/records?filter=${encodeURIComponent(`user="${user.id}"`)}`);
  await server.admin.edit('codes', body.items[0].id, changes);
};
/** Somebody with codes switched on. */
const withCodes = async () => {
  const me = await server.user('Me');
  const { secret } = ok(await me.call('codes/start'));
  const { recovery } = ok(await me.call('codes/confirm', { code: show(secret) }));
  await reset(me);
  return Object.assign(me, { secret, recovery });
};
/** The first step. Returns the id for the second one. */
const first = (answer) => {
  assert.equal(answer.status, 401, JSON.stringify(answer.body));
  assert.deepEqual(Object.keys(answer.body), ['mfaId']);
  return answer.body.mfaId;
};
const second = (mfaId, code) => server.anonymous.call('codes/sign-in', { mfaId, code });

describe('codes as a second step', () => {
  it('are asked for after the password, once they are switched on', async () => {
    const me = await server.user('Me');
    const { secret, uri } = ok(await me.call('codes/start'));
    assert.equal(uri, `otpauth://totp/toban:${encodeURIComponent(me.email)}?secret=${secret}&issuer=toban`);
    ok(await withPassword(me)); // not yet
    refused(await me.call('codes/confirm', { code: '000000' }), 'wrong_code');
    ok(await withPassword(me));
    ok(await me.call('codes/confirm', { code: ` ${show(secret).replace(/^.../, '$& ')} ` }));
    assert.equal((await me.get('users', me.id)).body.hasCodes, true);
    await reset(me);

    const id = first(await withPassword(me));
    refused(await second(id, '12'), 'wrong_code');
    const { record, token } = ok(await second(id, show(secret)));
    assert.equal(record.id, me.id);
    assert.equal((await server.holder(token).get('users', me.id)).status, 200);
    // A session lasts as long as before, without any codes.
    ok(await server.holder(token).send('POST', '/api/collections/users/auth-refresh'));
  });
  it('are not asked for without the right password', async () => {
    const me = await withCodes();
    const { status, body } = await withPassword(me, 'wrong-password');
    assert.deepEqual([status, body.mfaId], [400, undefined]);
  });
  it('work once, and only while they are fresh', async () => {
    const me = await withCodes();
    const step = now();
    ok(await second(first(await withPassword(me)), show(me.secret, step)));
    const id = first(await withPassword(me));
    refused(await second(id, show(me.secret, step)), 'wrong_code');
    refused(await second(id, show(me.secret, step - 1)), 'wrong_code');
    await reset(me);
    for (const far of [-3, 4]) refused(await second(id, show(me.secret, now() + far)), 'wrong_code');
    ok(await second(id, show(me.secret, now() - 1)));
    // The first step does not last for a second session either.
    await reset(me);
    refused(await second(id, show(me.secret)), 'sign_in_again');
  });
  it('one code lets one in, however many try at once', async () => {
    const me = await withCodes();
    const ids = [];
    for (let i = 0; i < 5; i++) ids.push(first(await withPassword(me)));
    const code = show(me.secret);
    const all = await Promise.all(ids.map((id) => second(id, code)));
    assert.equal(all.filter(({ status }) => status === 200).length, 1);
  });
  it('cannot be guessed', async () => {
    const me = await withCodes();
    const id = first(await withPassword(me));
    for (let i = 0; i < 5; i++) refused(await second(id, 'no'), 'wrong_code');
    // Not even the right one, and not after starting over.
    for (const each of [id, first(await withPassword(me))]) {
      const { status, body } = await second(each, show(me.secret));
      assert.deepEqual([status, body], [429, { result: 'too_many_codes' }]);
    }
    await reset(me, { blockedUntil: '' });
    refused(await second(id, 'no'), 'wrong_code');
    assert.equal((await second(id, show(me.secret))).status, 429);
    await reset(me, { blockedUntil: '' });
    ok(await second(id, show(me.secret)));
    // And from then on it starts at the beginning.
    const next = first(await withPassword(me));
    refused(await second(next, 'no'), 'wrong_code');
    refused(await second(next, 'no'), 'wrong_code');
  });
  it('belong to one account', async () => {
    const [a, b] = [await withCodes(), await withCodes()];
    refused(await second(first(await withPassword(a)), show(b.secret)), 'wrong_code');
    for (const nonsense of [undefined, null, '', 'x', 5, {}]) {
      refused(await second(nonsense, show(b.secret)), 'sign_in_again');
    }
  });
  it('a recovery code does it too, once', async () => {
    const me = await withCodes();
    assert.equal(new Set(me.recovery).size, 8);
    for (const code of me.recovery) assert.match(code, /^[a-z]{5}-[a-z]{5}$/);
    const [one, two] = me.recovery;
    ok(await second(first(await withPassword(me)), one));
    refused(await second(first(await withPassword(me)), one), 'wrong_code');
    ok(await second(first(await withPassword(me)), ` ${two.toUpperCase().replace('-', ' ')}`));
  });
  it('are asked for after signing in with a provider, but not when linking one', async () => {
    const me = await withCodes();
    ok(await withProvider(me));
    const id = first(await withProvider());
    assert.equal(ok(await second(id, show(me.secret))).record.id, me.id);
  });
  it('are not asked for with a passkey', async () => {
    const [me, device] = [await withCodes(), newDevice({ origin })];
    ok(await add(me, device));
    assert.equal(ok(await enter(device)).record.id, me.id);
  });
  it('nobody gets around them with a session or a context of their own', async () => {
    const [me, stranger] = [await withCodes(), await server.user('Stranger')];
    first(await withPassword(me, server.PASSWORD, stranger));
    for (const extra of ['infoContext=passkey', 'context=passkey', 'mfaId=x']) {
      const { status } = await server.anonymous.send('POST',
        `/api/collections/users/auth-with-password?${extra}`,
        { identity: me.email, password: server.PASSWORD, infoContext: 'passkey', context: 'passkey' });
      assert.ok(status === 401 || status === 400, `${extra}: ${status}`);
    }
    // Nor with the password twice.
    const mfaId = first(await withPassword(me));
    refused(await server.anonymous.send('POST', '/api/collections/users/auth-with-password',
      { identity: me.email, password: server.PASSWORD, mfaId }));
  });
  it('stay when the password changes, which needs no code', async () => {
    const me = await withCodes();
    const { token, record } = ok(await me.call('password',
      { oldPassword: server.PASSWORD, password: 'another-one' }));
    assert.equal(record.id, me.id);
    assert.equal((await server.holder(token).get('users', me.id)).status, 200);
    assert.equal((await me.get('users', me.id)).status, 401);
    first(await withPassword(me, 'another-one'));
  });
  it('take a code to switch them off, and then they are gone', async () => {
    const me = await withCodes();
    assert.equal((await me.call('codes/start')).status, 409);
    assert.equal((await me.call('codes/confirm', { code: show(me.secret) })).status, 409);
    refused(await me.call('codes/stop', { code: 'no' }), 'wrong_code');
    first(await withPassword(me));
    ok(await me.call('codes/stop', { code: show(me.secret) }));
    assert.equal((await me.get('users', me.id)).body.hasCodes, false);
    ok(await withPassword(me));
    // A new start has a new secret.
    const { secret } = ok(await me.call('codes/start'));
    assert.notEqual(secret, me.secret);
    refused(await me.call('codes/confirm', { code: show(me.secret) }), 'wrong_code');
  });
  it('can be switched off in the dashboard by deleting them', async () => {
    const me = await withCodes();
    const { body } = await server.admin.send('GET',
      `/api/collections/codes/records?filter=${encodeURIComponent(`user="${me.id}"`)}`);
    assert.equal((await server.admin.remove('codes', body.items[0].id)).status, 204);
    ok(await withPassword(me));
    // And they do not keep an account from being deleted.
    assert.equal((await server.admin.remove('users', (await withCodes()).id)).status, 204);
  });
  it('are nobody\'s to read or write directly', async () => {
    const me = await withCodes();
    assert.equal((await me.list('codes')).status, 403);
    assert.equal((await me.add('codes', { user: me.id, secret: 'x' })).status, 403);
    await me.edit('users', me.id, { hasCodes: false });
    assert.equal((await me.get('users', me.id)).body.hasCodes, true);
    assert.equal((await server.anonymous.call('codes/start')).status, 401);
    assert.notEqual((await server.anonymous.add('users', {
      email: 'x@example.com', password: server.PASSWORD, passwordConfirm: server.PASSWORD, hasCodes: true,
    })).status, 200);
  });
});

describe('an address that turns out to be somebody else\'s', () => {
  it('their provider gets them in, and the stranger\'s passkey does not', async () => {
    const [stranger, device] = [await server.user('Stranger'), newDevice({ origin })];
    ok(await add(stranger, device));
    provider.person.email = stranger.email;
    assert.equal(ok(await withProvider()).record.id, stranger.id);
    refused(await enter(device), 'unknown_passkey');
    // From now on it is theirs, and so are the passkeys.
    const owner = server.holder(ok(await withProvider()).token);
    ok(await add(owner, device));
    ok(await withProvider());
    ok(await enter(device));
  });
});
