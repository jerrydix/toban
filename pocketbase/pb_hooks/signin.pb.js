/// <reference path="../pb_data/types.d.ts" />

// Signing in with passkeys and with codes from an authenticator app. Passwords
// and providers are PocketBase's own business, see chores.pb.js for what is
// added to them.

// ---- Codes

routerAdd("POST", "/api/toban/codes/{action}", (e) => {
  const codes = require(`${__hooks}/codes.js`);
  const action = { start: codes.start, confirm: codes.confirm, stop: codes.stop }[
    e.request.pathValue("action")];
  if (!action) throw new NotFoundError();
  const { reply } = require(`${__hooks}/wg.js`);
  return reply(e, action);
}, $apis.requireAuth("users"));

// The second step: PocketBase has seen the password, or a provider has vouched
// for the user, and it gave out `mfaId` for that.
routerAdd("POST", "/api/toban/codes/sign-in", (e) => {
  const { use } = require(`${__hooks}/codes.js`);
  const { mfaId, code } = e.requestInfo().body;
  const users = e.app.findCollectionByNameOrId("users");
  let first = null;
  try {
    first = e.app.findMFAById(`${mfaId}`);
  } catch { /* gone */ }
  if (!first || first.collectionRef() !== users.id || first.hasExpired(users.mfa.durationTime())) {
    return e.json(400, { result: "sign_in_again" });
  }
  const user = e.app.findRecordById("users", first.recordRef());
  let problem;
  e.app.runInTransaction((tx) => { problem = use(tx, user, code); });
  if (problem) return e.json(problem[0], problem[1]);
  // Looks at `mfaId` again, and uses it up.
  return $apis.recordAuthResponse(e, user, "codes");
});

// Also the way to help somebody who has lost the app and the recovery codes:
// delete their record in the dashboard.
onRecordDelete((e) => {
  e.next();
  let user;
  try {
    user = e.app.findRecordById("users", e.record.getString("user"));
  } catch {
    return; // deleted as well, which is why this is
  }
  if (!user.getBool("hasCodes")) return;
  user.set("hasCodes", false);
  e.app.save(user);
}, "codes");

// ---- Passkeys

routerAdd("POST", "/api/toban/passkeys/ask-to-sign-in", (e) => {
  const { askToSignIn } = require(`${__hooks}/passkeys.js`);
  return e.json(200, askToSignIn(e.app));
});

routerAdd("POST", "/api/toban/passkeys/sign-in", (e) => {
  const { use } = require(`${__hooks}/passkeys.js`);
  let user;
  e.app.runInTransaction((tx) => { user = use(tx, e.requestInfo().body); });
  if (!user) return e.json(400, { result: "unknown_passkey" });
  // For the rule in the migration that says who has to enter a code as well.
  e.set("infoContext", "passkey");
  return $apis.recordAuthResponse(e, user, "passkey");
});

routerAdd("POST", "/api/toban/passkeys/ask-to-add", (e) => {
  const { askToCreate } = require(`${__hooks}/passkeys.js`);
  return e.json(200, askToCreate(e.app, e.auth, { goal: "add" }));
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/passkeys/add", (e) => {
  const { create } = require(`${__hooks}/passkeys.js`);
  e.app.runInTransaction((tx) => {
    create(tx, e.requestInfo().body, "add", (about) => {
      // They may have signed out and somebody else in.
      if (about.user !== e.auth.id) throw new ForbiddenError();
    });
  });
  return e.json(200, {});
}, $apis.requireAuth("users"));

// A new account without a password. The passkey comes first and needs to know the
// account, so this checks the name and the address before there is one.
routerAdd("POST", "/api/toban/passkeys/ask-to-sign-up", (e) => {
  const { askToCreate } = require(`${__hooks}/passkeys.js`);
  const { newUser } = require(`${__hooks}/accounts.js`);
  const { name, email } = e.requestInfo().body;
  const user = newUser(e.app, { name, email });
  return e.json(200, askToCreate(e.app, user,
    { goal: "sign-up", name: user.getString("name"), email: user.email() }));
});

routerAdd("POST", "/api/toban/passkeys/sign-up", (e) => {
  const { create } = require(`${__hooks}/passkeys.js`);
  const { newUser } = require(`${__hooks}/accounts.js`);
  let user;
  e.app.runInTransaction((tx) => {
    create(tx, e.requestInfo().body, "sign-up", (about) => {
      user = newUser(tx, about, about.user);
      tx.save(user);
    });
  });
  e.set("infoContext", "passkey");
  return $apis.recordAuthResponse(e, user, "passkey");
});

// ---- Passwords

// Changes the password and answers with a new session, as the old one ends with
// the old password. Signing in again would ask for a code.
routerAdd("POST", "/api/toban/password", (e) => {
  const { valid } = require(`${__hooks}/accounts.js`);
  const { oldPassword, password } = e.requestInfo().body;
  const user = e.app.findRecordById("users", e.auth.id);
  if (!user.validatePassword(`${oldPassword}`)) {
    throw new BadRequestError("Failed to update record.", {
      oldPassword: new ValidationError("validation_invalid_old_password", "Missing or invalid old password."),
    });
  }
  user.setPassword(`${password ?? ""}`);
  user.set("hasPassword", true);
  valid(e.app, user);
  e.app.save(user);
  return $apis.recordAuthResponse(e, user, "");
}, $apis.requireAuth("users"));
