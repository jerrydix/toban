/// <reference path="../pb_data/types.d.ts" />

// Passkeys (WebAuthn). The device keeps a private key for this website and signs
// with it, once the user has unlocked it. The server only knows the public half.
//
// 1. `ask...` hands out what the browser needs, with a challenge that is good once.
// 2. web/passkey.js has the browser create a passkey, or sign with one.
// 3. `create` or `use` has the answer checked, by $signIn from server/signin.go.

const MINUTES = 5; // also in server/signin.go
const MOST = 20;
const CHALLENGE = "passkey-challenge-";

// Who keeps passkeys, by the id they put into each one. Only for the list in the
// app. More are at github.com/passkeydeveloper/passkey-authenticator-aaguids.
const KEEPERS = {
  "fbfc3007154e4ecc8c0b6e020557d7bd": "Apple Passwords",
  "dd4ec289e01d41c9bb8970fa845d4bf2": "Apple Passwords",
  "ea9b8d664d011d213ce4b6b48cb575d4": "Google Password Manager",
  "adce000235bcc60a648b0b25f1f05503": "Chrome on Mac",
  "08987058cadc4b81b6e130de50dcbe96": "Windows Hello",
  "9ddd1817af5a4672a2b93e3dd95000a9": "Windows Hello",
  "6028b017b1d44c02b4b3afcdafc96bb2": "Windows Hello",
  "bada5566a7aa401fbd9645619a55120d": "1Password",
  "d548826e79b4db40a3d811116f7e8349": "Bitwarden",
  "531126d6e717415c93203d9aa6981239": "Dashlane",
  "50726f746f6e5061737350726f746f6e": "Proton Pass",
  "53414d53554e47000000000000000000": "Samsung Pass",
};

const wrong = () => new BadRequestError("This is not what was asked for.");

/** Runs one of the checks. Whatever it finds is nobody's business but ours. */
function check(work) {
  try {
    return work();
  } catch (error) {
    console.log("A passkey was refused:", error);
    throw wrong();
  }
}

/** The address of the website that passkeys belong to. */
const website = (app) => app.settings().meta.appURL;

/**
 * Notes what a question is for, and returns what goes to the browser. In memory:
 * it only has to last until the user has unlocked their device.
 */
function ask(app, question, about) {
  const now = Date.now();
  const store = app.store();
  for (const [key, noted] of Object.entries(store.getAll())) {
    if (key.startsWith(CHALLENGE) && JSON.parse(noted).until < now) store.remove(key);
  }
  store.set(CHALLENGE + question.challenge,
    JSON.stringify({ ...about, session: question.session, until: now + MINUTES * 60000 }));
  return JSON.parse(question.options);
}

/** What `ask` has noted, once: no challenge survives a failed attempt. */
function whatWasAsked(app, answer, goal) {
  const key = CHALLENGE + check(() => $signIn.challengeOf(answer));
  const noted = app.store().get(key);
  if (!noted) throw wrong();
  app.store().remove(key);
  const about = JSON.parse(noted);
  if (about.goal !== goal || about.until < Date.now()) throw wrong();
  return about;
}

/** What browsers need to sign with a passkey, whoever it belongs to. */
const askToSignIn = (app) => ask(app, $signIn.askToUse(website(app)), { goal: "sign-in" });

/**
 * What browsers need to create a passkey for `user`, who does not have to exist
 * yet. `about` comes back from `create`.
 */
function askToCreate(app, user, about) {
  const known = app.findAllRecords("passkeys", $dbx.hashExp({ user: user.id }));
  if (known.length >= MOST) throw new BadRequestError("There are too many passkeys.");
  const question = $signIn.askToCreate(website(app), user.id, user.email(), user.getString("name"),
    known.map((passkey) => passkey.getString("credential")));
  return ask(app, question, { ...about, user: user.id });
}

/** Saves the passkey in `body` for the user it was asked for. */
function create(app, body, goal, prepare) {
  const answer = JSON.stringify(body);
  const about = whatWasAsked(app, answer, goal);
  const { credential, keeper, data } =
    check(() => $signIn.create(website(app), about.session, about.user, answer));
  prepare(about);
  const passkey = new Record(app.findCollectionByNameOrId("passkeys"));
  passkey.load({ user: about.user, name: KEEPERS[keeper] || "", credential, data });
  app.save(passkey);
}

/** Finds out whose passkey has signed `body`. Null if it was removed here. */
function use(app, body) {
  const answer = JSON.stringify(body);
  const { session } = whatWasAsked(app, answer, "sign-in");
  const [passkey] = app.findAllRecords("passkeys", $dbx.hashExp({ credential: `${body.id}` }));
  if (!passkey) return null;
  const user = app.findRecordById("users", passkey.getString("user"));
  passkey.set("data", check(() =>
    $signIn.use(website(app), session, user.id, passkey.getString("data"), answer)));
  passkey.set("lastUsed", new Date().toISOString());
  app.save(passkey);
  return user;
}

module.exports = { askToSignIn, askToCreate, create, use };
