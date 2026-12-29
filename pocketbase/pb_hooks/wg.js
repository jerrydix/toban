/// <reference path="../pb_data/types.d.ts" />

// Everything that changes a WG. Each function gets the transaction, the user
// who is asking and the request body, and returns [status, answer].
//
// PocketBase runs one writing transaction at a time. What a function reads can
// therefore not change until it is done, which is what makes "take the lowest
// free slot" or "change only these ticks" safe when two people do it at once.
//
// Check first, write after: an answer other than 200 does not undo writes.

const DEFAULT_MAX_MEMBERS = 4;

// Without vowels, so that no code is a word, and without what looks alike. There
// are 28^8 codes: far too many to find one by trying.
const CODE_ALPHABET = "23456789BCDFGHJKMNPQRSTVWXYZ";
const CODE_LENGTH = 8;
const INVITE_DAYS = 7;

function reply(e, action) {
  let answer;
  e.app.runInTransaction((tx) => {
    // Loaded again in here: e.auth is from before the transaction.
    const user = tx.findRecordById("users", e.auth.id);
    answer = action(tx, user, e.requestInfo().body);
  });
  return e.json(answer[0], answer[1]);
}

const find = (tx, collection, where) =>
  tx.findAllRecords(collection, $dbx.hashExp(where));

const json = (record, field) => JSON.parse(record.getString(field) || "null");

const isObject = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

const has = (object, key) => Object.prototype.hasOwnProperty.call(object, key);

/** The plan of the user's WG, or null when they are in none. */
function planOf(tx, user) {
  const wg = user.getString("wg");
  return wg ? find(tx, "wg_plans", { wg })[0] || null : null;
}

const NO_WG = [409, { result: "no_wg" }];

/**
 * Splits what the role editor sends into the roles to store and their ticks.
 *
 * `was` is the name a role or chore had when it was last saved. Its tick is
 * found under that name, so renaming something does not untick it.
 */
function readRoles(input, ticks) {
  const named = (entry) =>
    isObject(entry) && typeof entry.name === "string" && entry.name !== "";
  if (!Array.isArray(input) || !input.every((role) => named(role)
      && Array.isArray(role.tasks) && role.tasks.every(named))) {
    throw new BadRequestError("Roles and chores need a name.");
  }

  const before = (entry) => (typeof entry.was === "string" ? entry.was : entry.name);
  const newTicks = {};
  const roles = input.map((role) => {
    const old = ticks[before(role)];
    newTicks[role.name] = {};
    return {
      name: role.name,
      iconCodePoint: role.iconCodePoint ?? null,
      iconFontFamily: role.iconFontFamily ?? null,
      tasks: role.tasks.map((task) => {
        newTicks[role.name][task.name] =
          isObject(old) && old[before(task)] === true;
        return {
          name: task.name,
          codePoint: task.codePoint ?? null,
          fontFamily: task.fontFamily ?? null,
        };
      }),
    };
  });
  return { roles, ticks: newTicks };
}

function addMember(tx, user, wgId, slot) {
  const member = new Record(tx.findCollectionByNameOrId("members"));
  member.load({
    wg: wgId,
    user: user.id,
    slot,
    name: user.getString("name"),
    active: true,
  });
  tx.save(member);
  user.set("wg", wgId);
  tx.save(user);
}

/** POST /api/toban/wgs { name, week, roles } */
function create(tx, user, body) {
  if (find(tx, "members", { user: user.id }).length) {
    return [409, { result: "already_in_wg" }];
  }
  const name = String(body.name ?? "").trim();
  const { roles, ticks } = readRoles(body.roles ?? [], {});
  const wg = new Record(tx.findCollectionByNameOrId("wgs"));
  wg.load({ name, count: 1, maxMembers: DEFAULT_MAX_MEMBERS });
  tx.save(wg);

  const plan = new Record(tx.findCollectionByNameOrId("wg_plans"));
  plan.load({
    wg: wg.id,
    week: body.week,
    ticks,
    roles,
    algorithm: "rotating",
    noRepeatWindow: 1,
  });
  tx.save(plan);

  addMember(tx, user, wg.id, 0);
  return [200, { result: "created", id: wg.id }];
}

const isFull = (wg) => wg.getInt("count") >= wg.getInt("maxMembers");

/**
 * POST /api/toban/invite { renew }
 *
 * The code that lets others move in with the user. It stays the same and is
 * valid for another week each time somebody asks, until it runs out or `renew`
 * replaces it.
 */
function invite(tx, user, body) {
  const wgId = user.getString("wg");
  if (!wgId) return NO_WG;
  if (isFull(tx.findRecordById("wgs", wgId))) return [409, { result: "full" }];

  let [current] = find(tx, "invites", { wg: wgId });
  if (!current) {
    current = new Record(tx.findCollectionByNameOrId("invites"));
    current.set("wg", wgId);
  }
  if (!isValid(current) || body.renew === true) {
    current.set("code", $security.randomStringWithAlphabet(CODE_LENGTH, CODE_ALPHABET));
  }
  current.set("expires", new Date(Date.now() + INVITE_DAYS * 864e5).toISOString());
  tx.save(current);
  return [200, {
    code: current.getString("code"),
    expires: current.getString("expires"),
  }];
}

const isValid = (invite) =>
  invite.getDateTime("expires").unix() * 1000 > Date.now();

/** The WG that a code is for, however it was typed. Null if there is none. */
function invitedTo(tx, body) {
  const code = String(body.code ?? "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  const [invite] = find(tx, "invites", { code });
  return invite && isValid(invite)
    ? tx.findRecordById("wgs", invite.getString("wg"))
    : null;
}

/** POST /api/toban/invited { code }: where it leads, to ask before joining. */
function lookUp(tx, _user, body) {
  const wg = invitedTo(tx, body);
  if (!wg) return [404, { result: "missing" }];
  if (isFull(wg)) return [409, { result: "full" }];
  return [200, { name: wg.getString("name") }];
}

/** POST /api/toban/join { code } */
function join(tx, user, body) {
  const wg = invitedTo(tx, body);
  if (!wg) return [404, { result: "missing" }];
  const wgId = wg.id;

  const mine = find(tx, "members", { user: user.id })[0];
  if (mine) {
    return mine.getString("wg") === wgId
      ? [200, { result: "joined", id: wgId }]
      : [409, { result: "already_in_wg" }];
  }

  const slots = find(tx, "members", { wg: wgId }).map((m) => m.getInt("slot"));
  if (slots.length >= wg.getInt("maxMembers")) return [409, { result: "full" }];

  let slot = 0;
  while (slots.includes(slot)) slot++;
  addMember(tx, user, wgId, slot);
  wg.set("count", slots.length + 1);
  tx.save(wg);
  return [200, { result: "joined", id: wgId }];
}

/** Takes the user out of their WG, which goes too when nobody is left. */
function removeMember(tx, userId) {
  const member = find(tx, "members", { user: userId })[0];
  if (!member) return;
  const wg = tx.findRecordById("wgs", member.getString("wg"));
  tx.delete(member);

  const left = find(tx, "members", { wg: wg.id }).length;
  if (left === 0) {
    tx.delete(wg); // takes the plan along
  } else {
    wg.set("count", left);
    tx.save(wg);
    // They know the code, and could come back with it uninvited.
    for (const invite of find(tx, "invites", { wg: wg.id })) tx.delete(invite);
  }
}

/** POST /api/toban/leave */
function leave(tx, user) {
  removeMember(tx, user.id);
  // Loaded again: deleting the WG has already cleared the field.
  const current = tx.findRecordById("users", user.id);
  if (current.getString("wg")) {
    current.set("wg", "");
    tx.save(current);
  }
  return [200, { result: "left" }];
}

/**
 * POST /api/toban/ticks { ticks: { role: { chore: done } } }
 *
 * Changes just the ticks sent. Chores that were renamed or removed in the
 * meantime are skipped, so they do not come back to life.
 */
function saveTicks(tx, user, body) {
  if (!isObject(body.ticks) || !Object.values(body.ticks).every((chores) =>
    isObject(chores) && Object.values(chores).every((v) => typeof v === "boolean"))) {
    throw new BadRequestError("Ticks must be true or false, by role and chore.");
  }
  const plan = planOf(tx, user);
  if (!plan) return NO_WG;

  const ticks = json(plan, "ticks") || {};
  for (const [role, chores] of Object.entries(body.ticks)) {
    if (!has(ticks, role)) continue;
    for (const [chore, done] of Object.entries(chores)) {
      if (has(ticks[role], chore)) ticks[role][chore] = done;
    }
  }
  plan.set("ticks", ticks);
  tx.save(plan);
  return [200, { ticks }];
}

/** POST /api/toban/roles { roles }, see readRoles for renames. */
function saveRoles(tx, user, body) {
  const plan = planOf(tx, user);
  if (!plan) return NO_WG;

  const { roles, ticks } = readRoles(body.roles, json(plan, "ticks") || {});
  plan.set("roles", roles);
  plan.set("ticks", ticks);
  tx.save(plan);
  return [200, { ticks }];
}

/** The week it is where the clock is `hours` ahead of UTC, counted like the apps do. */
function weekAt(hours) {
  const day = new Date(Date.now() + hours * 3600e3);
  // A week belongs to the year that its Thursday is in.
  day.setUTCDate(day.getUTCDate() + 4 - (day.getUTCDay() || 7));
  const newYear = Date.UTC(day.getUTCFullYear(), 0, 1);
  return Math.floor((day.getTime() - newYear) / 864e5 / 7) + 1;
}

/**
 * POST /api/toban/week { week }
 *
 * Every phone calls this when it notices a new week. The first one clears the
 * ticks, the others get what has been ticked since.
 *
 * Phones can disagree, in different time zones or with a wrong clock. So this
 * only goes to a week that has begun somewhere on earth, and never back. If they
 * took turns, each one would clear what was ticked in between.
 */
function startWeek(tx, user, body) {
  if (!Number.isInteger(body.week) || body.week < 1 || body.week > 53) {
    throw new BadRequestError("The week must be a number from 1 to 53.");
  }
  const plan = planOf(tx, user);
  if (!plan) return NO_WG;

  const ticks = json(plan, "ticks") || {};
  const now = plan.getInt("week");
  const newest = weekAt(14);
  const isNew = body.week === newest || (body.week === weekAt(-12) && now !== newest);
  if (isNew && now !== body.week) {
    for (const role of Object.values(ticks)) {
      for (const chore of Object.keys(role)) role[chore] = false;
    }
    plan.set("week", body.week);
    plan.set("ticks", ticks);
    tx.save(plan);
  }
  return [200, { week: plan.getInt("week"), ticks }];
}

module.exports = {
  reply, create, invite, lookUp, join, leave, saveTicks, saveRoles, startWeek, removeMember,
};
