// How the server behaves with what compose.yaml sets: behind a proxy, sending
// mail, making backups and serving the web app.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { request } from 'node:http';
import { createServer as createTcp } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, it } from 'node:test';
import { gunzipSync } from 'node:zlib';
import { household, startServer, until } from './server.mjs';

const HOME = '203.0.113.7';
const APP_URL = 'https://chores.example.com';

let server, dir, mails, mailServer;

/** Takes every mail and keeps it. */
function startMailServer() {
  mails = [];
  mailServer = createTcp((socket) => {
    let text = '';
    let inMail = false;
    const say = (line) => socket.write(`${line}\r\n`);
    say('220 test');
    socket.on('error', () => {});
    socket.on('data', (data) => {
      text += data;
      let end;
      while ((end = text.indexOf(inMail ? '\r\n.\r\n' : '\r\n')) >= 0) {
        const part = text.slice(0, end);
        text = text.slice(end + (inMail ? 5 : 2));
        if (inMail) {
          mails.push(part);
          inMail = false;
          say('250 ok');
        } else if (/^DATA/i.test(part)) {
          inMail = true;
          say('354 go on');
        } else if (/^QUIT/i.test(part)) {
          say('221 bye');
          socket.end();
        } else say('250 ok');
      }
    });
  });
  return new Promise((resolve) => {
    mailServer.listen(0, '127.0.0.1', () => resolve(mailServer.address().port));
  });
}

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'chores-live-'));
  mkdirSync(join(dir, 'web'));
  writeFileSync(join(dir, 'web/index.html'), '<title>toban</title>');
  copyFileSync(new URL('../../web/reset.html', import.meta.url), join(dir, 'web/reset.html'));
  writeFileSync(join(dir, 'web/main.dart.wasm'), Buffer.alloc(100_000, 'chores'));
  server = await startServer({
    env: {
      APP_URL,
      WEB_DIR: join(dir, 'web'),
      ADMIN_IPS: ` 127.0.0.1, ${HOME}`,
      SMTP_HOST: '127.0.0.1',
      SMTP_PORT: `${await startMailServer()}`,
    },
  });
});
after(async () => {
  await server?.stop();
  mailServer?.close();
  rmSync(dir, { recursive: true, force: true });
});

/** A request the way the proxy passes it on for a visitor at [ip]. */
const from = async (ip, method, path, body, token) => {
  const res = await fetch(server.url + path, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(ip && { 'X-Forwarded-For': ip }),
      ...(token && { Authorization: token }),
    },
    body: body && JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
};
const LOGIN = '/api/collections/users/auth-with-password';

describe('behind a proxy', () => {
  it('slows down whoever tries passwords, and nobody else', async () => {
    const guess = (ip) => from(ip, 'POST', LOGIN, { identity: 'a@example.com', password: 'guess' });
    const statuses = [];
    for (let i = 0; i < 5; i++) statuses.push((await guess('198.51.100.1')).status);
    assert.deepEqual(statuses, [400, 400, 429, 429, 429]);
    assert.equal((await guess('198.51.100.2')).status, 400);
    // Visitors can send the header as well. The proxy adds the real address at
    // the end, so that is the one that counts.
    assert.equal((await guess('198.51.100.3, 198.51.100.1')).status, 429);
  });
  it('does not mind a whole flat opening the app at once', async () => {
    const me = await server.user();
    const renew = () => from('198.51.100.30', 'POST',
      '/api/collections/users/auth-refresh', {}, me.token);
    const all = await Promise.all(Array.from({ length: 8 }, renew));
    assert.deepEqual(new Set(all.map((r) => r.status)), new Set([200]));
  });
  it('lets the administrator in from home only', async () => {
    const settings = (ip) => from(ip, 'GET', '/api/settings', undefined, server.admin.token);
    assert.equal((await settings(HOME)).status, 200);
    assert.notEqual((await settings('198.51.100.9')).status, 200);
    assert.notEqual((await settings(`${HOME}, 198.51.100.9`)).status, 200);
  });
});

describe('the pages of the web app', () => {
  const open = async (path) => {
    const res = await fetch(server.url + path);
    return [res.status, (await res.text()).includes('<title>toban</title>')];
  };
  it('can be opened by their address', async () => {
    for (const path of ['/', '/overview', '/settings/profile', '/settings/', '/flatmates/abc?x=1']) {
      assert.deepEqual(await open(path), [200, true], path);
    }
  });
  it('are not what comes for a file or an address that does not exist', async () => {
    for (const path of ['/fonts/none.woff2', '/none.js', '/api/none', '/api/toban/none']) {
      assert.deepEqual(await open(path), [404, false], path);
    }
    assert.equal((await fetch(`${server.url}/main.dart.wasm`)).status, 200);
    assert.deepEqual(await open('/_/'), [200, false]);
  });
});

describe('a forgotten password', () => {
  it('is reset with the link in the mail, from anywhere', async () => {
    const me = await server.user('Me');
    await server.admin.edit('users', me.id, { hasPassword: false });
    const visitor = '198.51.100.20';
    assert.equal((await from(visitor, 'POST', '/api/collections/users/request-password-reset',
      { email: me.email })).status, 204);
    const mail = await until(() => mails.find((m) => m.includes(me.email)), 'the mail');
    const text = mail.replace(/=\r?\n/g, '').replace(/=3D/g, '=');
    assert.match(text, /^From: .*toban.*<chores@jeremydix\.com>/m);
    const link = text.match(/https:\/\/[^"\s]*#([\w.-]+)/);
    assert.ok(link?.[0].startsWith(`${APP_URL}/reset.html#`), link?.[0] ?? text);

    // Served from the web app, see web/reset.html.
    const page = await fetch(`${server.url}/reset.html`, { headers: { 'X-Forwarded-For': visitor } });
    assert.match(await page.text(), /confirm-password-reset/);
    const password = 'a-new-password';
    assert.equal((await from(visitor, 'POST', '/api/collections/users/confirm-password-reset',
      { token: link[1], password, passwordConfirm: password })).status, 204);
    const { status, body } = await from(visitor, 'POST', LOGIN, { identity: me.email, password });
    // From now on there is one that can be changed in the app.
    assert.deepEqual([status, body.record.hasPassword], [200, true]);
  });
});

describe('the web app', () => {
  const load = (path, headers = {}) => new Promise((resolve, reject) => {
    request(server.url + path, { headers }, (res) => {
      const parts = [];
      res.on('data', (d) => parts.push(d));
      res.on('end', () => resolve({ ...res, status: res.statusCode, headers: res.headers, body: Buffer.concat(parts) }));
    }).on('error', reject).end();
  });

  it('is sent compressed, and only when it has changed', async () => {
    const first = await load('/main.dart.wasm', { 'Accept-Encoding': 'gzip' });
    assert.equal(first.status, 200);
    assert.equal(first.headers['content-type'], 'application/wasm');
    assert.equal(first.headers['content-encoding'], 'gzip');
    assert.ok(first.body.length < 5000, `${first.body.length} bytes`);
    assert.equal(gunzipSync(first.body).length, 100_000);
    assert.equal(first.headers['cache-control'], 'no-cache');
    const again = await load('/main.dart.wasm', {
      'Accept-Encoding': 'gzip', 'If-Modified-Since': first.headers['last-modified'],
    });
    assert.equal(again.status, 304);
    assert.equal(again.body.length, 0);
  });
  it('does not get in the way of the rest', async () => {
    assert.match((await load('/?code=1&state=web-1')).body.toString(), /toban/);
    assert.equal((await load('/api/health')).status, 200);
    assert.equal((await load('/api/nothing')).status, 404);
    assert.equal((await load('/api/toban/signed-in?state=web-1&code=2')).headers.location,
      '/?code=2&state=web-1');
    assert.match((await load('/_/')).body.toString(), /PocketBase/);
  });
});

describe('backups', () => {
  it('are made every night and kept for two weeks', async () => {
    const { backups } = (await server.admin.send('GET', '/api/settings')).body;
    assert.deepEqual([backups.cron, backups.cronMaxKeep], ['0 2 * * *', 14]);
  });
  it('bring everything back on an empty server', async () => {
    // Everybody in here comes from the same address.
    await server.admin.send('PATCH', '/api/settings', { rateLimits: { enabled: false } });
    const [a, b] = [await server.user('Ann'), await server.user('Bob')];
    const wg = await household(a, b);
    await a.call('ticks', { ticks: { Kitchen: { Dishes: true } } });
    assert.equal((await server.admin.send('POST', '/api/backups', { name: 'test.zip' })).status, 204);
    // Not part of the backup any more.
    await a.call('ticks', { ticks: { Kitchen: { Stove: true } } });

    const { token } = (await server.admin.send('POST', '/api/files/token')).body;
    const zip = await fetch(`${server.url}/api/backups/test.zip?token=${token}`);
    assert.equal(zip.status, 200);
    writeFileSync(join(dir, 'test.zip'), Buffer.from(await zip.arrayBuffer()));
    mkdirSync(join(dir, 'restored'));
    execFileSync('unzip', ['-q', join(dir, 'test.zip'), '-d', join(dir, 'restored')]);

    const restored = await startServer({ dir: join(dir, 'restored') });
    try {
      const plan = await restored.plan(wg);
      assert.deepEqual(plan.ticks, { Kitchen: { Dishes: true, Stove: false }, Bathroom: { Sink: false } });
      assert.deepEqual((await restored.members(wg)).map((m) => [m.user, m.name, m.slot]),
        [[a.id, 'Ann', 0], [b.id, 'Bob', 1]]);
      // Phones stay signed in.
      const { status } = await fetch(
        `${restored.url}/api/collections/users/records/${a.id}`,
        { headers: { Authorization: a.token } });
      assert.equal(status, 200);
    } finally {
      await restored.stop();
    }
  });
});
