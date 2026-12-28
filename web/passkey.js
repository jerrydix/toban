// Has the browser create a passkey or sign with one. The website uses this
// directly (lib/data/browser_web.dart), the phone apps through passkey.html.
// What is asked, and what is done with the answer, is in
// pocketbase/pb_hooks/passkeys.js.

// What goes in and out is the usual JSON form of both, which the newest browsers
// would translate by themselves.

const read = (text) => Uint8Array.from(
  atob(text.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
const write = (buffer) => btoa(String.fromCharCode(...new Uint8Array(buffer)))
  .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

const answer = ({ rawId, response }, parts) => ({
  id: write(rawId),
  rawId: write(rawId),
  type: 'public-key',
  response: Object.fromEntries(parts.map((part) => [part, write(response[part])])),
});

async function create(options) {
  const passkey = await navigator.credentials.create({
    publicKey: {
      ...options,
      challenge: read(options.challenge),
      user: { ...options.user, id: read(options.user.id) },
      excludeCredentials: (options.excludeCredentials ?? [])
        .map(({ type, id }) => ({ type, id: read(id) })),
    },
  });
  return answer(passkey, ['clientDataJSON', 'attestationObject']);
}

async function use(options) {
  const passkey = await navigator.credentials.get({
    publicKey: { ...options, challenge: read(options.challenge) },
  });
  return answer(passkey, ['clientDataJSON', 'authenticatorData', 'signature', 'userHandle']);
}

/**
 * [question] is { create: options } or { use: options }, as JSON like the answer.
 * That is { error } if there is none: "cancelled", "exists" when this device has
 * a passkey for the account already, "unsupported", or what the browser calls it.
 */
export async function askForPasskey(question) {
  const ask = JSON.parse(question);
  let result;
  try {
    if (!window.PublicKeyCredential) throw { name: 'NotSupportedError' };
    result = ask.create ? await create(ask.create) : await use(ask.use);
  } catch (error) {
    console.warn(error);
    const known = {
      // Also when time is up, or the browser wants a button to be pressed first.
      NotAllowedError: 'cancelled',
      AbortError: 'cancelled',
      InvalidStateError: 'exists',
      NotSupportedError: 'unsupported',
    };
    result = { error: known[error.name] ?? error.name ?? 'unknown' };
  }
  return JSON.stringify(result);
}
