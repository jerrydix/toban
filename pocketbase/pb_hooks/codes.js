/// <reference path="../pb_data/types.d.ts" />

// Codes from an authenticator app, asked for as a second step when signing in.
// Each function gets the app and the user, and returns [status, answer].

const RECOVERY_CODES = 8;
const WRONG = [400, { result: "wrong_code" }];
const WAIT = [429, { result: "too_many_codes" }];

const find = (app, user) =>
  app.findAllRecords("codes", $dbx.hashExp({ user: user.id }))[0] || null;

/**
 * Uses up a code from the app, or one of the recovery codes. Null if it is
 * right. Has to run in a transaction: otherwise somebody could try many codes
 * at once, or one code twice.
 */
function use(tx, user, given) {
  const codes = find(tx, user);
  if (!codes) return WRONG;
  if (codes.getDateTime("blockedUntil").unix() * 1000 > Date.now()) return WAIT;

  const code = `${given ?? ""}`.toLowerCase().replace(/[^a-z0-9]/g, "");
  let isRight = false;
  if (/^\d{6}$/.test(code)) {
    const secret = codes.getString("secret");
    const now = Math.floor(Date.now() / 30000);
    // Clocks differ, and typing takes a moment.
    const step = [now, now - 1, now + 1].find((step) =>
      step > codes.getInt("step") && $signIn.isCode(code, secret, step)); // server/signin.go
    if (step) codes.set("step", step);
    isRight = Boolean(step);
  } else {
    const left = JSON.parse(codes.getString("recovery") || "null") || [];
    const rest = left.filter((hash) => hash !== $security.sha256(code));
    isRight = rest.length < left.length;
    if (isRight) codes.set("recovery", rest);
  }

  // There are only a million codes. After some wrong ones in a row each next one
  // takes longer, up to an hour.
  const failures = isRight ? 0 : codes.getInt("failures") + 1;
  codes.set("failures", failures);
  const minutes = failures < 5 ? 0 : Math.min(2 ** (failures - 5), 60);
  codes.set("blockedUntil", minutes ? new Date(Date.now() + minutes * 60000).toISOString() : "");
  tx.save(codes);
  return isRight ? null : WRONG;
}

/** A new secret for the authenticator app. Nothing is asked for yet. */
function start(tx, user) {
  if (user.getBool("hasCodes")) return [409, { result: "has_codes" }];
  const old = find(tx, user);
  if (old) tx.delete(old);
  const secret = $security.randomStringWithAlphabet(32, "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567");
  const codes = new Record(tx.findCollectionByNameOrId("codes"));
  codes.load({ user: user.id, secret });
  tx.save(codes);
  const label = encodeURIComponent(user.email());
  return [200, { secret, uri: `otpauth://totp/toban:${label}?secret=${secret}&issuer=toban` }];
}

/** Switches the codes on, as `code` shows that the authenticator app has them. */
function confirm(tx, user, { code }) {
  if (user.getBool("hasCodes")) return [409, { result: "has_codes" }];
  const problem = use(tx, user, code);
  if (problem) return problem;
  // Without letters and digits that look alike.
  const recovery = Array.from({ length: RECOVERY_CODES }, () =>
    $security.randomStringWithAlphabet(10, "abcdefghjkmnpqrstuvwxyz"));
  const codes = find(tx, user);
  codes.set("recovery", recovery.map((code) => $security.sha256(code)));
  tx.save(codes);
  user.set("hasCodes", true);
  tx.save(user);
  // Only the hashes are kept, so this is the one time they can be shown.
  return [200, { recovery: recovery.map((code) => `${code.slice(0, 5)}-${code.slice(5)}`) }];
}

/** Takes a code as well: whoever finds an open phone must not switch them off. */
function stop(tx, user, { code }) {
  if (!user.getBool("hasCodes")) return [200, {}];
  const problem = use(tx, user, code);
  if (problem) return problem;
  tx.delete(find(tx, user)); // the rest follows in signin.pb.js
  return [200, {}];
}

module.exports = { use, start, confirm, stop };
