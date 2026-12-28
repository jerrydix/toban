// A sign-in provider like Google, small enough to run inside a test. It also
// checks what a real one checks, so a sign-in that works here is put together
// correctly.
//
// To click through a sign-in by hand: node pocketbase/tests/provider.mjs
import { createHash, randomBytes } from 'node:crypto';
import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';

export const CLIENT = { id: 'chores-client', secret: 'only-for-tests' };

/**
 * [person] is who signs in next: { sub, email, email_verified, name, picture }.
 * Null stands for somebody who presses "cancel". [pictures] are the files behind
 * the addresses in `picture`: { '/me.png': <Buffer> }.
 */
export async function startProvider({ port = 0, person = null, returnTo } = {}) {
  const codes = new Map();
  const tokens = new Map();
  const provider = { person, lastRequest: null, pictures: {} };

  const server = createServer(async (req, res) => {
    const url = new URL(req.url, provider.url);
    const json = (status, body) => {
      res.writeHead(status, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(body));
    };

    if (url.pathname === '/authorize') {
      const ask = Object.fromEntries(url.searchParams);
      provider.lastRequest = ask;
      const wrong = ask.client_id !== CLIENT.id ? 'client_id'
        : ask.response_type !== 'code' ? 'response_type'
          // Real providers compare this with the one address entered there.
          : ask.redirect_uri !== (returnTo ?? provider.returnTo) ? 'redirect_uri'
            : ask.code_challenge_method !== 'S256' ? 'code_challenge_method' : null;
      if (wrong) return json(400, { wrong, value: ask[wrong] });

      const back = new URL(ask.redirect_uri);
      back.searchParams.set('state', ask.state);
      if (provider.person) {
        const code = `${randomBytes(12).toString('base64')}+/=`;
        codes.set(code, { person: provider.person, ask });
        back.searchParams.set('code', code);
      } else {
        back.searchParams.set('error', 'access_denied');
      }
      res.writeHead(302, { Location: back.href });
      return res.end();
    }

    if (url.pathname === '/token') {
      let text = '';
      for await (const chunk of req) text += chunk;
      const form = new URLSearchParams(text);
      const basic = Buffer.from((req.headers.authorization ?? '').replace('Basic ', ''), 'base64')
        .toString().split(':');
      const secret = form.get('client_secret') ?? decodeURIComponent(basic[1] ?? '');
      const issued = codes.get(form.get('code'));
      codes.delete(form.get('code'));
      const challenge = createHash('sha256').update(form.get('code_verifier') ?? '')
        .digest('base64url');
      if (!issued || secret !== CLIENT.secret || challenge !== issued.ask.code_challenge
          || form.get('redirect_uri') !== issued.ask.redirect_uri) {
        return json(400, { error: 'invalid_grant' });
      }
      const token = randomBytes(12).toString('hex');
      tokens.set(token, issued.person);
      return json(200, { access_token: token, token_type: 'Bearer', expires_in: 60 });
    }

    if (url.pathname.startsWith('/userinfo')) {
      const found = tokens.get((req.headers.authorization ?? '').replace('Bearer ', ''));
      if (!found) return json(401, {});
      // GitHub lists the addresses separately when the profile hides them.
      return json(200, url.pathname === '/userinfo/emails' ? found.emails : found);
    }
    const picture = provider.pictures[url.pathname];
    if (picture) return res.end(picture);
    return json(404, {});
  });
  await new Promise((resolve) => server.listen(port, '127.0.0.1', resolve));
  provider.url = `http://127.0.0.1:${server.address().port}`;

  /** Switches this provider on, as is done in the dashboard for a real one. */
  provider.connect = async (admin, serverUrl, { name = 'oidc', displayName = 'Test' } = {}) => {
    provider.returnTo = `${serverUrl}/api/toban/signed-in`;
    const { status, body } = await admin.send('PATCH', '/api/collections/users', {
      oauth2: {
        enabled: true,
        providers: [{
          name,
          displayName,
          clientId: CLIENT.id,
          clientSecret: CLIENT.secret,
          authURL: `${provider.url}/authorize`,
          tokenURL: `${provider.url}/token`,
          userInfoURL: `${provider.url}/userinfo`,
          pkce: true,
        }],
      },
    });
    if (status !== 200) throw new Error(`Not connected: ${JSON.stringify(body)}`);
  };
  provider.stop = () => new Promise((resolve) => {
    server.close(resolve);
    server.closeAllConnections();
  });
  return provider;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const provider = await startProvider({
    port: 8091,
    returnTo: 'http://127.0.0.1:8090/api/toban/signed-in',
    person: { sub: 'test-1', email: 'test@example.com', email_verified: true, name: 'Test Person' },
  });
  console.log(`Signs everybody in as test@example.com at ${provider.url}`);
}
