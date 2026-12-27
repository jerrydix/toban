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
  returnTo = `${server.url}/api/chores/signed-in`;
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

const handIn = (code, verifier, extra = {}) => server.anonymous.send('POST',
  '/api/collections/users/auth-with-oauth2',
  { provider: 'oidc', code, codeVerifier: verifier, redirectURL: returnTo, ...extra });

async function signIn() {
  const { back, verifier } = await visit();
  return handIn(new URL(back).searchParams.get('code'), verifier);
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

describe('what the app is told', () => {
  it('lists the providers that are switched on, and never the secret', async () => {
    const res = await server.anonymous.send('GET', '/api/collections/users/auth-methods');
    assert.deepEqual(res.body.oauth2.providers.map((p) => [p.name, p.displayName]),
      [['oidc', 'Test']]);
    assert.ok(!JSON.stringify(res.body).includes('only-for-tests'));
  });
});
