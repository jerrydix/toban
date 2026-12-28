// A device that keeps passkeys and an authenticator app, and what the browser and
// web/passkey.js do with them. Everything can be changed on the way, for trying
// to cheat.
import { createHash, createHmac, createSign, generateKeyPairSync, randomBytes } from 'node:crypto';

const sha256 = (data) => createHash('sha256').update(data).digest();

const PRESENT = 1, UNLOCKED = 4, HAS_KEY = 64;

/** Numbers, texts, bytes and maps in CBOR (RFC 8949), as devices write them. */
function cbor(value) {
  const head = (type, n) => (n < 24 ? Buffer.of(type << 5 | n)
    : n < 256 ? Buffer.of(type << 5 | 24, n) : Buffer.of(type << 5 | 25, n >> 8, n & 255));
  if (typeof value === 'number') return value < 0 ? head(1, -1 - value) : head(0, value);
  if (typeof value === 'string') return Buffer.concat([head(3, value.length), Buffer.from(value)]);
  if (Buffer.isBuffer(value)) return Buffer.concat([head(2, value.length), value]);
  return Buffer.concat([head(5, value.size), ...[...value].flat().map(cbor)]);
}

/** A public key the way passkeys have it (COSE, RFC 9052). */
function cose(publicKey) {
  const { kty, x, y, n, e } = publicKey.export({ format: 'jwk' });
  const bytes = (text) => Buffer.from(text, 'base64url');
  return cbor(new Map(kty === 'EC'
    ? [[1, 2], [3, -7], [-1, 1], [-2, bytes(x)], [-3, bytes(y)]]
    : [[1, 3], [3, -257], [-1, bytes(n)], [-2, bytes(e)]]));
}

export function newDevice({ origin, kind = 'ec', keeper = Buffer.alloc(16), counts = false } = {}) {
  const passkeys = [];

  const clientData = (type, options, changes) => Buffer.from(JSON.stringify({
    type, challenge: options.challenge, origin, crossOrigin: false, ...changes,
  }));
  const device = (host, flags, counter) => {
    const count = Buffer.alloc(4);
    count.writeUInt32BE(counter);
    return Buffer.concat([sha256(host), Buffer.of(flags), count]);
  };
  const answer = (id, response) => ({
    id: id.toString('base64url'), rawId: id.toString('base64url'), type: 'public-key',
    response: Object.fromEntries(Object.entries(response).map(([name, data]) =>
      [name, data.toString('base64url')])),
  });

  return {
    passkeys,
    /** navigator.credentials.create() */
    create(options, {
      client = {}, flags = PRESENT | UNLOCKED | HAS_KEY, host = options.rp.id, id = randomBytes(20),
    } = {}) {
      const { publicKey, privateKey } = kind === 'ec'
        ? generateKeyPairSync('ec', { namedCurve: 'P-256' })
        : generateKeyPairSync('rsa', { modulusLength: 2048 });
      passkeys.push({ id, privateKey, user: Buffer.from(options.user.id, 'base64url'), counter: 0 });
      return answer(id, {
        clientDataJSON: clientData('webauthn.create', options, client),
        attestationObject: cbor(new Map([['fmt', 'none'], ['attStmt', new Map()], ['authData', Buffer.concat(
          [device(host, flags, 0), keeper, Buffer.of(0, id.length), id, cose(publicKey)])]])),
      });
    },
    /** navigator.credentials.get() */
    use(options, {
      client = {}, flags = PRESENT | UNLOCKED, host = options.rpId, passkey = passkeys.at(-1),
      privateKey = passkey.privateKey, user = passkey.user,
    } = {}) {
      if (counts) passkey.counter++;
      const [data, authenticator] =
        [clientData('webauthn.get', options, client), device(host, flags, passkey.counter)];
      return answer(passkey.id, {
        clientDataJSON: data, authenticatorData: authenticator, userHandle: user,
        signature: createSign('sha256').update(Buffer.concat([authenticator, sha256(data)])).sign(privateKey),
      });
    },
  };
}

export const now = () => Math.floor(Date.now() / 30000);

/** What an authenticator app with [secret] shows at that time (RFC 6238). */
export function code(secret, step = now()) {
  const bits = [...secret].map((letter) =>
    'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(letter).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from(bits.match(/.{8}/g).map((byte) => parseInt(byte, 2)));
  const time = Buffer.alloc(8);
  time.writeBigUInt64BE(BigInt(step));
  const hash = createHmac('sha1', key).update(time).digest();
  const number = hash.readUInt32BE(hash.at(-1) & 15) & 0x7fffffff;
  return `${number % 1e6}`.padStart(6, '0');
}
