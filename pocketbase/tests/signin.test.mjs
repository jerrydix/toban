// Signing in with a provider, the way the app does it: ask the server what
// there is, send the person there, and hand in what they come back with.
import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { startProvider } from './provider.mjs';
import { household, startServer } from './server.mjs';

const APP = 'com.jeremydix.chores://signed-in';
const PERSON = { sub: '1', email: 'pat@example.com', email_verified: true, name: 'Pat' };

let server, provider, returnTo;
before(async () => {
  [server, provider] = await Promise.all([startServer(), startProvider()]);
  returnTo = `${server.url}/api/toban/signed-in`;
  await provider.connect(server.admin, server.url);
});
after(() => Promise.all([server?.stop(), provider?.stop()]));

let counter = 0;
beforeEach(() => {
  provider.person = { ...PERSON, sub: `person-${counter}`, email: `pat${counter++}@example.com` };
});

const offered = async () => (await server.anonymous.send('GET',
  '/api/collections/users/auth-methods')).body.oauth2.providers;

/** Follows one redirect and says where it leads. */
const redirect = async (url) => {
  const res = await fetch(url, { redirect: 'manual' });
  assert.equal(res.status, 302, `${url}: ${await res.text()}`);
  return res.headers.get('location');
};

/** Out to the provider and back. Returns the address the app is opened with. */
async function visit(from = 'app') {
  const [method] = await offered();
  const url = new URL(method.authURL + encodeURIComponent(returnTo));
  const state = `${from}-${method.state}`;
  url.searchParams.set('state', state);
  const back = await redirect(await redirect(url));
  return { back, state, verifier: method.codeVerifier };
}

const handIn = (code, verifier, extra = {}, user = server.anonymous) => user.send('POST',
  '/api/collections/users/auth-with-oauth2',
  { provider: 'oidc', code, codeVerifier: verifier, redirectURL: returnTo, ...extra });

/** As [user], who is signed in already, this links the provider to them. */
async function signIn(user) {
  const { back, verifier } = await visit();
  return handIn(new URL(back).searchParams.get('code'), verifier, {}, user);
}

describe('the way back', () => {
  it('leads into the app or to the web page, whichever asked', async () => {
    for (const [from, start] of [['app', `${APP}?`], ['web', '/?']]) {
      const { back, state } = await visit(from);
      assert.ok(back.startsWith(start), back);
      const answer = new URL(back, server.url).searchParams;
      assert.equal(answer.get('state'), state);
      assert.ok(answer.get('code'));
    }
  });
  it('says so when somebody cancels', async () => {
    provider.person = null;
    const { back, state } = await visit();
    assert.equal(back, `${APP}?state=${state}&error=access_denied`);
  });
  it('leads nowhere else, whatever is asked for', async () => {
    const go = (query) => redirect(`${returnTo}?${query}`);
    assert.equal(await go('state=//evil.example&code=1'),
      '/?code=1&state=%2F%2Fevil.example');
    assert.equal(await go('state=app-1%26x%3D2%23y&code=1%0d%0aX:1&next=https://evil.example'),
      `${APP}?code=1%0D%0AX%3A1&state=app-1%26x%3D2%23y`);
    assert.equal(await go(''), '/?');
  });
});

describe('signing in with a provider', () => {
  it('makes an account the first time and finds it after that', async () => {
    const first = await signIn();
    assert.equal(first.status, 200, JSON.stringify(first.body));
    assert.equal(first.body.record.name, 'Pat');
    assert.equal(first.body.record.wg, '');
    const again = await signIn();
    assert.equal(again.body.record.id, first.body.record.id);
    // Known by the provider's id, so a new address is still the same person.
    provider.person.email = `moved${counter}@example.com`;
    assert.equal((await signIn()).body.record.id, first.body.record.id);
  });
  it('without a name you are called like your address', async () => {
    delete provider.person.name;
    const { body } = await signIn();
    assert.equal(body.record.name, provider.person.email.split('@')[0]);
  });
  it('keeps the name chosen before', async () => {
    const me = await server.user('Chosen');
    provider.person.email = me.email;
    assert.equal((await signIn()).body.record.name, 'Chosen');
  });
  it('the same confirmed address is the same account, WG and all', async () => {
    const me = await server.user('Me');
    const wg = await household(me);
    provider.person.email = me.email;
    const { body } = await signIn();
    assert.equal(body.record.id, me.id);
    assert.equal(body.record.wg, wg);
  });
  it('does not work with an address the provider has not confirmed', async () => {
    const me = await server.user('Me');
    for (const claim of [{ email_verified: false }, { email_verified: undefined }]) {
      for (const email of [me.email, `new${counter++}@example.com`]) {
        Object.assign(provider.person, { email }, claim);
        const { status, body } = await signIn();
        assert.equal(status, 400);
        assert.equal(body.data.email.code, 'validation_required');
      }
    }
  });
  it('locks out whoever signed up earlier with somebody else\'s address', async () => {
    // Nobody has to confirm an address to sign up, so the password may belong
    // to a stranger who was waiting for the real owner to turn up.
    const squatter = await server.user();
    provider.person.email = squatter.email;
    assert.equal((await signIn()).body.record.id, squatter.id);
    const { status } = await server.anonymous.send('POST',
      '/api/collections/users/auth-with-password',
      { identity: squatter.email, password: server.PASSWORD });
    assert.equal(status, 400);
    // Where they were signed in already, that ends as well.
    assert.equal((await squatter.get('users', squatter.id)).status, 401);
  });
  it('nobody is offered to change a password they never had', async () => {
    const hasPassword = async (id) => (await server.admin.get('users', id)).body.hasPassword;
    const { body } = await signIn();
    assert.equal(body.record.hasPassword, false);
    assert.equal((await signIn()).body.record.hasPassword, false);
    // One they set in the dashboard counts, and stays with the next sign-in.
    await server.admin.edit('users', body.record.id,
      { password: 'another-one', passwordConfirm: 'another-one' });
    assert.equal((await signIn()).body.record.hasPassword, true);

    // PocketBase replaces the one of somebody who never confirmed the address.
    const squatter = await server.user();
    assert.equal(await hasPassword(squatter.id), true);
    provider.person = { ...PERSON, sub: 'owner', email: squatter.email };
    assert.equal((await signIn()).body.record.hasPassword, false);
    assert.equal(await hasPassword(squatter.id), false);

    // And keeps it if they have.
    const me = await server.user();
    await server.admin.edit('users', me.id, { verified: true });
    provider.person = { ...PERSON, sub: 'me', email: me.email };
    assert.equal((await signIn()).body.record.hasPassword, true);
  });
  it('an answer is good once, and only for the device that asked', async () => {
    const { back, verifier } = await visit();
    const code = new URL(back).searchParams.get('code');
    const [other] = await offered();
    assert.equal((await handIn(code, other.codeVerifier)).status, 400);
    const fresh = await visit();
    const freshCode = new URL(fresh.back).searchParams.get('code');
    assert.equal((await handIn(freshCode, fresh.verifier)).status, 200);
    assert.equal((await handIn(freshCode, fresh.verifier)).status, 400);
    assert.notEqual(verifier, fresh.verifier);
  });
  it('does not let anybody pick their WG on the way in', async () => {
    const wg = await household(await server.user());
    const { back, verifier } = await visit();
    const { status, body } = await handIn(new URL(back).searchParams.get('code'), verifier,
      { createData: { wg } });
    assert.ok(status !== 200 || body.record.wg === '', JSON.stringify(body));
  });
});

describe('the picture of somebody who comes through a provider', () => {
  // Two different ones, as small as they get.
  const [ONE, TWO] = ['mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==']
    .map((end) => Buffer.from(
      `iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42${end}`, 'base64'));
  const pictureOf = async (user) => {
    const { body } = await user.get('users', user.id);
    if (!body.picture) return null;
    const { token } = (await user.send('POST', '/api/files/token')).body;
    const res = await fetch(`${server.url}/api/files/users/${user.id}/${body.picture}?token=${token}`);
    assert.equal(res.status, 200);
    return Buffer.from(await res.arrayBuffer());
  };
  const has = (picture) => {
    provider.pictures = { '/me': picture };
    provider.person.picture = `${provider.url}/me`;
  };
  /** The same account on the device that has just signed in. */
  const enter = async (user) => {
    const { status, body } = await signIn(user);
    assert.equal(status, 200, JSON.stringify(body));
    return Object.assign(server.holder(body.token),
      { id: body.record.id, picture: body.record.picture });
  };

  it('comes along with a new account, at once', async () => {
    has(ONE);
    const me = await enter();
    assert.match(me.picture, /\.png$/);
    assert.deepEqual(await pictureOf(me), ONE);
  });
  it('is not taken again, whatever happens to either of them', async () => {
    has(ONE);
    const me = await enter();
    has(TWO);
    assert.equal((await enter()).picture, me.picture);
    assert.deepEqual(await pictureOf(me), ONE);
    // Above all not when the user has removed it.
    await me.edit('users', me.id, { picture: null });
    assert.equal((await enter()).picture, '');
    assert.equal(await pictureOf(me), null);
  });
  it('leaves alone what the user has chosen, or has chosen to remove', async () => {
    const me = await server.user();
    const form = new FormData();
    form.set('picture', new Blob([TWO], { type: 'image/png' }), 'me.png');
    await fetch(`${server.url}/api/collections/users/records/${me.id}`,
      { method: 'PATCH', headers: { Authorization: me.token }, body: form });
    has(ONE);
    await enter(me);
    assert.deepEqual(await pictureOf(me), TWO);
    await me.edit('users', me.id, { picture: null });
    await enter();
    assert.equal(await pictureOf(me), null);
  });
  it('comes from the first provider that has one, also when linking it', async () => {
    const me = await server.user();
    await enter(me);
    assert.equal(await pictureOf(me), null);
    has(ONE);
    await enter();
    assert.deepEqual(await pictureOf(me), ONE);
    // That is no reason to believe that the address is theirs.
    assert.equal((await me.get('users', me.id)).body.verified, false);

    const other = await server.user();
    provider.person = { ...provider.person, sub: 'linked-with-picture' };
    await enter(other);
    assert.deepEqual(await pictureOf(other), ONE);
  });
  it('that cannot be had keeps nobody out, and is tried again', async () => {
    for (const broken of [undefined, Buffer.from('<svg></svg>')]) {
      has(broken);
      assert.equal((await enter()).picture, '');
    }
    has(ONE);
    assert.notEqual((await enter()).picture, '');
  });
  it('nobody is told, or can say, whether there has been one', async () => {
    has(ONE);
    const me = await enter();
    const { status, body } = await me.edit('users', me.id, { picture: null, hadPicture: false });
    assert.equal(status, 200);
    assert.equal('hadPicture' in body, false);
    assert.equal((await server.admin.get('users', me.id)).body.hadPicture, true);
  });
});

describe('linking a provider to an account', () => {
  const links = async (user) => (await user.list('_externalAuths')).body.items;
  const passwordWorks = async (user) => (await server.anonymous.send('POST',
    '/api/collections/users/auth-with-password',
    { identity: user.email, password: server.PASSWORD })).status === 200;

  it('lets you sign in either way, whatever address the provider has', async () => {
    const me = await server.user('Me');
    assert.deepEqual(await links(me), []);
    const { status, body } = await signIn(me);
    assert.deepEqual([status, body.record.id], [200, me.id]);
    assert.deepEqual([body.record.email, body.record.name], [me.email, 'Me']);
    assert.deepEqual((await links(me)).map((l) => l.provider), ['oidc']);

    for (let i = 0; i < 2; i++) assert.equal((await signIn()).body.record.id, me.id);
    // Neither the password nor the other devices are any worse off.
    assert.ok(await passwordWorks(me));
    const { body: account } = await me.get('users', me.id);
    assert.equal(account.hasPassword, true);
    // Google cannot know whether this other address is theirs.
    assert.equal(account.verified, false);
  });
  it('does not work twice, and leads into nobody else\'s account', async () => {
    const [a, b] = [await server.user('Ann'), await server.user('Ben')];
    await signIn(a);
    const { status, body } = await signIn(b);
    assert.deepEqual([status, body], [409, { result: 'linked_elsewhere' }]);
    assert.deepEqual(await links(b), []);
    // Ann does not notice any of it.
    assert.equal((await a.get('users', a.id)).status, 200);
    assert.ok(await passwordWorks(a));
  });
  it('can be undone, by nobody else', async () => {
    const [a, b] = [await server.user(), await server.user()];
    await signIn(a);
    const [link] = await links(a);
    assert.deepEqual(await links(b), []);
    assert.equal((await b.remove('_externalAuths', link.id)).status, 404);
    assert.equal((await a.remove('_externalAuths', link.id)).status, 204);
    assert.deepEqual(await links(a), []);
    assert.notEqual((await signIn()).body.record.id, a.id);
  });
  it('gives a stranger no way into the account of whoever owns the address', async () => {
    const stranger = await server.user('Stranger');
    const theirs = provider.person;
    await signIn(stranger);
    provider.person = { ...PERSON, sub: 'the-owner', email: stranger.email };
    const { body } = await signIn();
    assert.equal(body.record.id, stranger.id);
    provider.person = theirs;
    assert.notEqual((await signIn()).body.record.id, stranger.id);
    assert.ok(!await passwordWorks(stranger));
    assert.equal((await stranger.get('users', stranger.id)).status, 401);
  });
});

describe('what the app is told', () => {
  it('lists the providers that are switched on, and never the secret', async () => {
    const res = await server.anonymous.send('GET', '/api/collections/users/auth-methods');
    assert.deepEqual(res.body.oauth2.providers.map((p) => [p.name, p.displayName]),
      [['oidc', 'Test']]);
    assert.ok(!JSON.stringify(res.body).includes('only-for-tests'));
  });
});
