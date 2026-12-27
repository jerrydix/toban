/// <reference path="../pb_data/types.d.ts" />

// The addresses the app calls. PocketBase runs every handler on its own, cut
// off from the rest of this file, so each one loads wg.js for itself.

routerAdd("POST", "/api/chores/wgs", (e) => {
  const { reply, create } = require(`${__hooks}/wg.js`);
  return reply(e, create);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/chores/wgs/{id}/join", (e) => {
  const { reply, join } = require(`${__hooks}/wg.js`);
  return reply(e, join);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/chores/leave", (e) => {
  const { reply, leave } = require(`${__hooks}/wg.js`);
  return reply(e, leave);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/chores/ticks", (e) => {
  const { reply, saveTicks } = require(`${__hooks}/wg.js`);
  return reply(e, saveTicks);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/chores/roles", (e) => {
  const { reply, saveRoles } = require(`${__hooks}/wg.js`);
  return reply(e, saveRoles);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/chores/week", (e) => {
  const { reply, startWeek } = require(`${__hooks}/wg.js`);
  return reply(e, startWeek);
}, $apis.requireAuth("users"));

// Where Google and the others send people back to. The only return address that
// has to be entered there, for the web app and the phones alike: it passes the
// answer on to whichever of them asked, which the app notes in `state`.
//
// Only ever leads to these two places, so it cannot be used to send somebody's
// answer elsewhere. The app checks that it asked for the answer it gets.
routerAdd("GET", "/api/chores/signed-in", (e) => {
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
  e.next();
}, "users");

// Deleting an account, say from the dashboard, frees its slot and takes an
// empty WG with it, exactly as leaving does.
onRecordDelete((e) => {
  const { removeMember } = require(`${__hooks}/wg.js`);
  e.app.runInTransaction((tx) => removeMember(tx, e.record.id));
  e.next();
}, "users");
