// Reads all accounts and WGs from Firebase into data/firebase.json. Only reads,
// and leaves the stored passwords out: PocketBase could not check them anyway.
//
//   node pocketbase/import/export.mjs KEY_FILE
//
// README.md in this folder says where the key file comes from.
import { createSign } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const FILE = join(dirname(fileURLToPath(import.meta.url)), 'data', 'firebase.json');

const SCOPES = [
  'https://www.googleapis.com/auth/firebase', // the accounts
  'https://www.googleapis.com/auth/datastore', // Firestore
];
const ACCOUNT_FIELDS = 'localId,email,emailVerified,displayName,disabled,'
  + 'providerUserInfo(providerId,rawId)';

async function ask(what, url, options) {
  const res = await fetch(url, options);
  const text = await res.text();
  if (!res.ok) throw new Error(`${what}: Google answered ${res.status}\n${text}`);
  return JSON.parse(text);
}

/** Trades the key for access that lasts an hour. */
export async function signIn(key) {
  const part = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const claim = `${part({ alg: 'RS256', typ: 'JWT' })}.${part({
    iss: key.client_email, scope: SCOPES.join(' '), aud: key.token_uri, iat: now, exp: now + 3600,
  })}`;
  const signature = createSign('RSA-SHA256').update(claim).sign(key.private_key, 'base64url');
  const { access_token: token } = await ask('Signing in', key.token_uri, {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${claim}.${signature}`,
    }),
  });
  return token;
}

/** Firestore wraps every value in its type: { integerValue: "3" } is 3. */
export function plain(value) {
  const [[type, content]] = Object.entries(value);
  switch (type) {
    case 'nullValue': return null;
    case 'integerValue': return Number(content);
    case 'mapValue': return fields(content);
    case 'arrayValue': return (content.values ?? []).map(plain);
    case 'booleanValue': case 'doubleValue': case 'stringValue': return content;
    default: throw new Error(`Chores never stored a ${type}`);
  }
}
const fields = (holder) => Object.fromEntries(
  Object.entries(holder.fields ?? {}).map(([name, value]) => [name, plain(value)]));

/** [accountsAt] and [firestoreAt] are only changed to test this. */
export async function readFirebase({
  project,
  token,
  accountsAt = 'https://identitytoolkit.googleapis.com',
  firestoreAt = 'https://firestore.googleapis.com',
}) {
  const headers = { Authorization: `Bearer ${token}` };
  const documents = `${firestoreAt}/v1/projects/${project}/databases/(default)/documents`;

  const accounts = [];
  for (let page = ''; page !== undefined;) {
    const query = new URLSearchParams({
      maxResults: 1000,
      fields: `nextPageToken,users(${ACCOUNT_FIELDS})`,
      ...(page && { nextPageToken: page }),
    });
    const answer = await ask('Accounts',
      `${accountsAt}/v1/projects/${project}/accounts:batchGet?${query}`, { headers });
    // Picked again here, in case Google sends more than it was asked for.
    for (const user of answer.users ?? []) {
      accounts.push({
        localId: user.localId,
        email: user.email,
        emailVerified: user.emailVerified,
        displayName: user.displayName,
        disabled: user.disabled,
        providerUserInfo: user.providerUserInfo
          ?.map(({ providerId, rawId }) => ({ providerId, rawId })),
      });
    }
    page = answer.nextPageToken || undefined;
  }

  const collection = async (name) => {
    const found = {};
    for (let page = ''; page !== undefined;) {
      const query = new URLSearchParams({ pageSize: 300, ...(page && { pageToken: page }) });
      const answer = await ask(name, `${documents}/${name}?${query}`, { headers });
      for (const doc of answer.documents ?? []) found[doc.name.split('/').at(-1)] = fields(doc);
      page = answer.nextPageToken || undefined;
    }
    return found;
  };

  // All members at once. Going through the WGs would miss those of deleted ones.
  const members = {};
  const answers = await ask('members', `${documents}:runQuery`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      structuredQuery: { from: [{ collectionId: 'members', allDescendants: true }] },
    }),
  });
  for (const { document } of answers) {
    if (!document) continue; // says when it was read, nothing else
    const [wg, , id] = document.name.split('/').slice(-3);
    (members[wg] ??= {})[id] = fields(document);
  }

  return {
    project,
    exported: new Date().toISOString(),
    accounts,
    users: await collection('users'),
    wgs: await collection('wgs'),
    members,
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    if (!process.argv[2]) throw new Error('Which key file? See README.md in this folder.');
    const key = JSON.parse(readFileSync(process.argv[2], 'utf8'));
    if (!key.private_key) throw new Error('That is not a service account key.');
    const data = await readFirebase({ project: key.project_id, token: await signIn(key) });
    mkdirSync(dirname(FILE), { recursive: true });
    // Everybody's addresses are in there, so nobody else on this computer.
    writeFileSync(FILE, JSON.stringify(data, null, 1), { mode: 0o600 });
    console.log(`${data.accounts.length} accounts and ${Object.keys(data.wgs).length} WGs`
      + ` from ${data.project} are now in ${FILE}`);
  } catch (e) {
    console.error(e.message);
    process.exitCode = 1;
  }
}
