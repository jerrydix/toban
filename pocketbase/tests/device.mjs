// The device of authenticator.mjs for test/backend/device.dart. Each line in is
// a question, and gets a line back:
//   { visit: address of web/passkey.html }  the address the page leads to
//   { secret: from "codes/start", ahead }   what an authenticator app shows
import { createInterface } from 'node:readline';
import { code, newDevice, now } from './authenticator.mjs';

const devices = new Map();

function visit(address) {
  const { origin, pathname, hash } = new URL(address.replace('127.0.0.1', 'localhost'));
  if (pathname !== '/passkey.html') throw new Error(`Not the page for passkeys: ${address}`);
  if (!devices.has(origin)) devices.set(origin, newDevice({ origin }));
  const device = devices.get(origin);
  const { state, create, use } = JSON.parse(Buffer.from(hash.slice(1), 'base64url'));
  const known = create?.excludeCredentials?.some(({ id }) =>
    device.passkeys.some((passkey) => passkey.id.toString('base64url') === id));
  const answer = known ? { error: 'exists' }
    : { answer: JSON.stringify(create ? device.create(create) : device.use(use)) };
  return `com.jeremydix.chores://signed-in?${new URLSearchParams({ state, ...answer })}`;
}

for await (const line of createInterface({ input: process.stdin })) {
  const question = JSON.parse(line);
  console.log(question.visit
    ? visit(question.visit)
    : code(question.secret, now() + (question.ahead ?? 0)));
}
