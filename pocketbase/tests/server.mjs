// Starts a fresh PocketBase with this project's collections and functions, for
// one test file. Needs nothing installed: run pocketbase/build.sh once.
import { execFile, spawn } from 'node:child_process';
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const root = fileURLToPath(new URL('..', import.meta.url));
const binary = join(root, 'bin/pocketbase');
const PASSWORD = 'only-for-tests';
const ADMIN = 'admin@example.com';

const freePort = () => new Promise((resolve) => {
  const probe = createServer().listen(0, '127.0.0.1', () => {
    const { port } = probe.address();
    probe.close(() => resolve(port));
  });
});

const optionsFor = (dir) => [
  `--dir=${dir}`,
  `--hooksDir=${join(root, 'pb_hooks')}`,
  `--migrationsDir=${join(root, 'pb_migrations')}`,
];

/** Runs `import-firebase` on the database in [dir]. Never throws. */
export async function importFile(dir, file, ...flags) {
  const args = ['import-firebase', file, ...flags, ...optionsFor(dir)];
  const { code = 0, stdout, stderr } = await promisify(execFile)(binary, args).catch((e) => e);
  // Without the time PocketBase puts before every message.
  const output = `${stdout}${stderr}`.replace(/^\d{4}\/\S+ \S+ /gm, '').trim();
  return { status: code, output };
}

/** Runs PocketBase on a free port. Returns once it is up. */
async function serve(args, options) {
  for (let ports = 1; ; ports++) {
    const port = await freePort();
    const url = `http://127.0.0.1:${port}`;
    const child = spawn(binary,
      ['serve', `--http=127.0.0.1:${port}`, '--automigrate=false', '--hooksWatch=false', ...args],
      options);
    let output = '';
    let ended = false;
    child.stdout.on('data', (d) => { output += d; });
    child.stderr.on('data', (d) => { output += d; });
    // Unlike "exit", this comes after everything it had to say.
    child.once('close', () => { ended = true; });

    for (let tries = 0; tries <= 100 && !ended; tries++) {
      // Asking the port is not enough: another test's server would answer too.
      if (output.includes(`Server started at ${url}`)) return { url, child };
      await new Promise((r) => setTimeout(r, 50));
    }
    child.kill();
    // Somebody else can get the port before PocketBase does.
    if (ports === 5 || !output.includes('address already in use')) {
      throw new Error(`PocketBase did not start:\n${output}`);
    }
  }
}

/**
 * [env] is what compose.yaml would set. [dir] opens existing data, which is
 * left in place afterwards.
 */
export async function startServer({ env = {}, dir: existing } = {}) {
  if (!existsSync(binary)) throw new Error('Run pocketbase/build.sh first');
  const dir = existing ?? mkdtempSync(join(tmpdir(), 'chores-pb-'));
  const options = { env: { ...process.env, ...env } };
  const args = optionsFor(dir);
  await promisify(execFile)(binary, ['superuser', 'upsert', ADMIN, PASSWORD, ...args], options);

  const { url, child } = await serve(args, options);

  const client = (token) => ({
    token,
    /** Returns { status, body }. Never throws on an error status. */
    async send(method, path, body) {
      const res = await fetch(url + path, {
        method,
        headers: {
          ...(token && { Authorization: token }),
          ...(body !== undefined && { 'Content-Type': 'application/json' }),
        },
        body: body === undefined ? undefined : JSON.stringify(body),
      });
      const text = await res.text();
      return { status: res.status, body: text ? JSON.parse(text) : null };
    },
    records: (collection) => `/api/collections/${collection}/records`,
    list(collection) { return this.send('GET', this.records(collection)); },
    get(collection, id) { return this.send('GET', `${this.records(collection)}/${id}`); },
    add(collection, body) { return this.send('POST', this.records(collection), body); },
    edit(collection, id, body) {
      return this.send('PATCH', `${this.records(collection)}/${id}`, body);
    },
    remove(collection, id) { return this.send('DELETE', `${this.records(collection)}/${id}`); },
    call(path, body = {}) { return this.send('POST', `/api/toban/${path}`, body); },
  });

  const signIn = async (collection, identity) => {
    const { status, body } = await client().send('POST',
      `/api/collections/${collection}/auth-with-password`, { identity, password: PASSWORD });
    if (status !== 200) throw new Error(`Sign-in failed: ${JSON.stringify(body)}`);
    return body.token;
  };

  const admin = client(await signIn('_superusers', ADMIN));
  let counter = 0;

  return {
    url,
    admin,
    anonymous: client(),
    /** Whoever was given this token. */
    holder: client,
    ADMIN,
    PASSWORD,
    /** A new account, signed in. */
    async user(name = 'Someone') {
      const email = `user${counter++}@example.com`;
      const { status, body } = await client().add('users',
        { email, name, password: PASSWORD, passwordConfirm: PASSWORD });
      if (status !== 200) throw new Error(`Sign-up failed: ${JSON.stringify(body)}`);
      return Object.assign(client(await signIn('users', email)), { id: body.id, email, name });
    },
    async plan(wg) {
      const { body } = await admin.send('GET',
        `/api/collections/wg_plans/records?filter=${encodeURIComponent(`wg="${wg}"`)}`);
      return body.items[0];
    },
    async members(wg) {
      const { body } = await admin.send('GET',
        `/api/collections/members/records?sort=slot&filter=${encodeURIComponent(`wg="${wg}"`)}`);
      return body.items;
    },
    async stop() {
      const gone = new Promise((resolve) => child.once('exit', resolve));
      child.kill();
      await gone;
      if (!existing) rmSync(dir, { recursive: true, force: true });
    },
  };
}

/** The ISO week in `days`, where on earth a new one begins first. */
export function weekIn(days) {
  // Counted from a Monday that began a week 1.
  let weeks = Math.floor((Date.now() + 14 * 3600e3 - Date.UTC(2024, 11, 30)) / 864e5 / 7 + days / 7);
  for (const inYear of [52, 53, 52, 52, 52, 52]) {
    if (weeks < inYear) return weeks + 1;
    weeks -= inYear;
  }
  throw new Error('Add the years after 2030');
}

/** Never the current one, so that a new week can begin. */
export const WEEK = (weekIn(0) + 25) % 52 + 1;
export const ROLES = [
  { name: 'Kitchen', tasks: [{ name: 'Dishes' }, { name: 'Stove' }] },
  { name: 'Bathroom', tasks: [{ name: 'Sink' }] },
];

/** The code that lets others move in with [user]. */
export async function inviteOf(user) {
  const { status, body } = await user.call('invite');
  if (status !== 200) throw new Error(`No code: ${JSON.stringify(body)}`);
  return body.code;
}

let wgCounter = 0;
/** A WG with the given users in it, the first one having created it. */
export async function household(...users) {
  const { status, body } = await users[0].call('wgs',
    { name: `Flat ${wgCounter++}`, week: WEEK, roles: ROLES });
  if (status !== 200) throw new Error(`No WG: ${JSON.stringify(body)}`);
  const code = users.length > 1 && await inviteOf(users[0]);
  for (const user of users.slice(1)) {
    const joined = await user.call('join', { code });
    if (joined.status !== 200) throw new Error(`Not joined: ${JSON.stringify(joined)}`);
  }
  return body.id;
}

/** Follows live changes the way the app does. */
export async function listen(url, user, topics) {
  const stop = new AbortController();
  const res = await fetch(`${url}/api/realtime`, { signal: stop.signal });
  const events = [];
  let connected;
  const ready = new Promise((resolve) => { connected = resolve; });
  (async () => {
    let text = '';
    const decoder = new TextDecoder();
    for await (const chunk of res.body) {
      text += decoder.decode(chunk, { stream: true });
      let end;
      while ((end = text.indexOf('\n\n')) >= 0) {
        const fields = Object.fromEntries(text.slice(0, end).split('\n')
          .map((line) => [line.slice(0, line.indexOf(':')), line.slice(line.indexOf(':') + 1).trim()]));
        text = text.slice(end + 2);
        if (fields.event === 'PB_CONNECT') connected(JSON.parse(fields.data).clientId);
        else events.push({ topic: fields.event, ...JSON.parse(fields.data) });
      }
    }
  })().catch(() => { /* closed */ });
  const { status, body } = await user.send('POST', '/api/realtime',
    { clientId: await ready, subscriptions: topics });
  if (status !== 204) throw new Error(`Not subscribed: ${JSON.stringify(body)}`);
  return { events, close: () => stop.abort() };
}

export async function until(check, what) {
  for (let i = 0; i < 100; i++) {
    const found = await check();
    if (found) return found;
    await new Promise((r) => setTimeout(r, 20));
  }
  throw new Error(`Still waiting for: ${what}`);
}
