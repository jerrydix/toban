/// <reference path="../pb_data/types.d.ts" />

// The addresses the app calls. PocketBase runs every handler on its own, cut
// off from the rest of this file, so each one loads wg.js for itself.

routerAdd("POST", "/api/toban/wgs", (e) => {
  const { reply, create } = require(`${__hooks}/wg.js`);
  return reply(e, create);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/invite", (e) => {
  const { reply, invite } = require(`${__hooks}/wg.js`);
  return reply(e, invite);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/invited", (e) => {
  const { reply, lookUp } = require(`${__hooks}/wg.js`);
  return reply(e, lookUp);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/join", (e) => {
  const { reply, join } = require(`${__hooks}/wg.js`);
  return reply(e, join);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/leave", (e) => {
  const { reply, leave } = require(`${__hooks}/wg.js`);
  return reply(e, leave);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/ticks", (e) => {
  const { reply, saveTicks } = require(`${__hooks}/wg.js`);
  return reply(e, saveTicks);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/roles", (e) => {
  const { reply, saveRoles } = require(`${__hooks}/wg.js`);
  return reply(e, saveRoles);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/toban/week", (e) => {
  const { reply, startWeek } = require(`${__hooks}/wg.js`);
  return reply(e, startWeek);
}, $apis.requireAuth("users"));

// Where Google and the others send people back to. The only return address that
// has to be entered there, for the web app and the phones alike: it passes the
// answer on to whichever of them asked, which the app notes in `state`.
//
// Only ever leads to these two places, so it cannot be used to send somebody's
// answer elsewhere. The app checks that it asked for the answer it gets.
routerAdd("GET", "/api/toban/signed-in", (e) => {
  const sent = e.request.url.query();
  const answer = ["code", "state", "error"]
    .filter((key) => sent.get(key))
    .map((key) => `${key}=${encodeURIComponent(sent.get(key))}`)
    .join("&");
  const app = sent.get("state").startsWith("app-")
    ? "com.jeremydix.chores://signed-in"
    : "/";
  e.response.header().set("Cache-Control", "no-store");
  return e.redirect(302, `${app}?${answer}`);
});

// Sign-in providers, GitHub above all, do not always send a name.
onRecordCreate((e) => {
  const name = e.record.getString("name").trim();
  e.record.set("name", name || e.record.email().split("@")[0] || "User");
  if (e.record.get("picture")) e.record.set("hadPicture", true);
  e.next();
}, "users");

// Housemates cannot read the account, so they see a copy of the name. Both
// change, or neither.
onRecordUpdate((e) => {
  e.record.set("name", e.record.getString("name").trim());
  if (e.record.get("picture")) e.record.set("hadPicture", true);
  const app = e.app;
  app.runInTransaction((tx) => {
    e.app = tx;
    e.next();
    const [member] = tx.findAllRecords("members", $dbx.hashExp({ user: e.record.id }));
    const name = e.record.getString("name");
    if (member && member.getString("name") !== name) {
      member.set("name", name);
      tx.save(member);
    }
  });
  e.app = app;
}, "users");

// `hasPassword` says whether there is a password that somebody knows. These are
// all the ways to get one, or to lose it.
onRecordCreateRequest((e) => {
  e.record.set("hasPassword", e.requestInfo().context !== "oauth2");
  e.next();
}, "users");

onRecordUpdateRequest((e) => {
  if (e.requestInfo().body.password) e.record.set("hasPassword", true);
  e.next();
}, "users");

onRecordConfirmPasswordResetRequest((e) => {
  e.record.set("hasPassword", true);
  if (!e.record.verified()) {
    const { lockOutStrangers } = require(`${__hooks}/accounts.js`);
    e.app.runInTransaction((tx) => lockOutStrangers(tx, e.record));
  }
  e.next();
}, "users");

// Signing in with Google or the like. Somebody who is signed in already links it
// to their account, and can use either from then on.
onRecordAuthWithOAuth2Request((e) => {
  const { record } = e;
  if (record && e.auth) {
    // PocketBase would sign them in to the account that has it.
    if (record.id !== e.auth.id) return e.json(409, { result: "linked_elsewhere" });
    return e.next();
  }
  if (!record || record.verified()) return e.next();

  // Nobody has confirmed the address of this account. PocketBase then replaces
  // the password and signs out all devices: they may be a stranger's, who signed
  // up with that address before its owner came along.
  const isLinked = e.app.countRecords("_externalAuths", $dbx.hashExp({
    recordRef: record.id, provider: e.providerName, providerId: e.oAuth2User.id,
  })) > 0;
  if (!isLinked || record.email() === e.oAuth2User.email) {
    const { lockOutStrangers } = require(`${__hooks}/accounts.js`);
    e.app.runInTransaction((tx) => lockOutStrangers(tx, record));
    record.set("hasPassword", false);
    return e.next();
  }
  // Not here, though: only the user can have linked it. It looks confirmed for
  // as long as this takes, which is not saved.
  record.setVerified(true);
  try {
    return e.next();
  } finally {
    record.setVerified(false);
  }
}, "users");

// The picture somebody has at the provider, from the first one that has any. Once
// there has been a picture, only the user changes it, and may do without one.
onRecordAuthRequest((e) => {
  const url = e.authMethod === "oauth2" && e.meta?.avatarURL;
  if (url && !e.record.getBool("hadPicture")) {
    try {
      // Not with e.record: it may only look confirmed at the moment, see above.
      const user = e.app.findRecordById("users", e.record.id);
      // Google's address asks for a tiny one.
      user.set("picture", $filesystem.fileFromURL(url.replace(/=s96-c$/, "=s512-c"), 5));
      e.app.save(user);
      e.record.set("picture", user.getString("picture"));
    } catch (error) {
      // Signing in matters more. There is another chance the next time.
      e.app.logger().warn("No picture from the provider", "error", `${error}`);
    }
  }
  e.next();
}, "users");

// Deleting an account, say from the dashboard, frees its slot and takes an
// empty WG with it, exactly as leaving does.
onRecordDelete((e) => {
  const { removeMember } = require(`${__hooks}/wg.js`);
  e.app.runInTransaction((tx) => removeMember(tx, e.record.id));
  e.next();
}, "users");
