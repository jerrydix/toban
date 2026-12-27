/// <reference path="../pb_data/types.d.ts" />

// Turns what was stored in Firebase into this database's records.
//
// Where the old data contradicts itself, housemates keep seeing what they see
// in the old app, above all the same rota, and a note says what was done.

const PROVIDERS = { "google.com": "google", "github.com": "github" };

/** The same every time, so a second import gives everybody the same id again. */
const newId = (id) => id.toLowerCase().replace(/[^a-z0-9]/g, "").slice(0, 15);

const isObject = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

const text = (value) => (typeof value === "string" ? value.trim() : "");

/** `wg` was -1 for people without one, and "-1" in older versions. */
const pointer = (user) => {
  const wg = isObject(user) ? user.wg : null;
  return typeof wg === "string" && wg !== "-1" ? wg : "";
};

/** Who is in each WG, in the order of the rota. */
function readMembers(old, accounts, notes) {
  const wgName = (id) => `"${old.wgs[id].name}"`;
  const who = (uid) => `${accounts[uid].name} (${accounts[uid].email || "no address"})`;
  const members = {};
  const homes = {}; // uid -> the WGs that list them

  for (const wg of Object.keys(old.members)) {
    if (!old.wgs[wg]) continue; // left over from a deleted WG
    members[wg] = [];
    // The old app asked for them by slot, equal ones by id. It never got those
    // without a slot, so they had no part in the rota.
    const all = Object.entries(old.members[wg]).map(([id, m]) => ({
      uid: m.uid || id,
      slot: typeof m.memberID === "number" ? m.memberID : null,
      name: text(m.username),
      active: m.active === true,
      id,
    })).sort((a, b) => (a.slot ?? Infinity) - (b.slot ?? Infinity) || (a.id < b.id ? -1 : 1));

    for (const member of all) {
      if (!accounts[member.uid]) {
        notes.push(`${wgName(wg)}: ${member.name || member.uid} has no account and is left out.`
          + (member.active ? " The rota changes, as they had a place in it." : ""));
      } else if (members[wg].some((m) => m.uid === member.uid)) {
        notes.push(`${wgName(wg)}: ${who(member.uid)} was in there twice and keeps the first place.`
          + (member.active ? " The rota changes." : ""));
      } else {
        if (member.slot === null) {
          member.active = false;
          notes.push(`${wgName(wg)}: ${who(member.uid)} had no place in the rota. They are in the WG`
            + " but marked as away, and can change that in the settings.");
        }
        members[wg].push(member);
        (homes[member.uid] ??= []).push(wg);
      }
    }
  }

  // One WG per person: the one their account points at.
  for (const uid of Object.keys(accounts)) {
    const listed = homes[uid] ?? [];
    const wanted = pointer(old.users[uid]);
    let home = listed.includes(wanted) ? wanted : "";
    if (!home && listed.length === 1) {
      home = listed[0];
      notes.push(`${wgName(home)}: ${who(uid)} is listed as a member, but their account does not say so.`
        + " They stay in, as housemates see them there.");
    } else if (!home && (listed.length || wanted)) {
      notes.push(`${who(uid)} is in no WG now. Their account points at `
        + (old.wgs[wanted] ? `${wgName(wanted)}, which does not list them.`
          : wanted ? "a WG that no longer exists." : "none, but several list them."));
    }
    for (const wg of listed) {
      if (wg === home) continue;
      const [gone] = members[wg].splice(members[wg].findIndex((m) => m.uid === uid), 1);
      notes.push(`${wgName(wg)}: ${who(uid)} was still listed and is left out.`
        + (gone.active ? " The rota changes, as they had a place in it." : ""));
    }
    accounts[uid].wg = home;
  }

  for (const [wg, list] of Object.entries(members)) {
    // Only the order matters, so slots with gaps stay as they are.
    const slots = list.map((m) => m.slot);
    if (new Set(slots).size < slots.length || slots.some((s) => !Number.isInteger(s) || s < 0)) {
      list.forEach((m, i) => { m.slot = i; });
    }
  }
  return members;
}

/** Ticks by role and chore, for exactly the chores there are. */
function readTicks(wg, roles, keep) {
  const stored = isObject(wg.tasks) ? wg.tasks : {};
  const ticks = {};
  const add = (role, chores) => {
    ticks[role] = {};
    for (const chore of chores) {
      ticks[role][chore] = keep && isObject(stored[role]) && stored[role][chore] === true;
    }
  };
  if (roles.length) {
    for (const role of roles) add(role.name, role.tasks.map((task) => task.name));
  } else {
    // Without roles the app shows what is ticked, by name.
    for (const role of Object.keys(stored)) {
      if (isObject(stored[role])) add(role, Object.keys(stored[role]));
    }
  }
  return ticks;
}

function readRoles(wg) {
  const named = (list) => (Array.isArray(list) ? list : [])
    .filter((entry) => isObject(entry) && typeof entry.name === "string");
  return named(wg.rolesConfig).map((role) => ({
    name: role.name,
    iconCodePoint: role.iconCodePoint ?? null,
    iconFontFamily: role.iconFontFamily ?? null,
    tasks: named(role.tasks).map((task) => ({
      name: task.name,
      codePoint: task.codePoint ?? null,
      fontFamily: task.fontFamily ?? null,
    })),
  }));
}

/** Works out all new records without saving anything. */
function convert(old) {
  const notes = [];
  const accounts = {};
  for (const account of old.accounts) {
    const uid = account.localId;
    const email = account.email ?? "";
    const signsInWith = (account.providerUserInfo ?? []).filter((p) => p.providerId !== "password");
    const links = signsInWith.filter((p) => PROVIDERS[p.providerId] && p.rawId);
    const name = text(old.users[uid]?.username) || text(account.displayName)
      || email.split("@")[0] || "User";
    if (account.disabled) {
      notes.push(`${name} (${email || "no address"}) is blocked in Firebase and left out.`);
      continue;
    }
    if (!email && !links.length) {
      notes.push(`${name} (${uid}) has neither an address nor Google or GitHub, and is left out:`
        + " nobody could sign in to that account.");
      continue;
    }
    for (const other of signsInWith.filter((p) => !links.includes(p))) {
      notes.push(`${name} (${email || "no address"}) also signs in with ${other.providerId}.`
        + " That is not taken over.");
    }
    accounts[uid] = {
      id: newId(uid),
      name,
      email,
      verified: account.emailVerified === true,
      links: links.map((p) => ({ provider: PROVIDERS[p.providerId], providerId: p.rawId })),
    };
  }

  const members = readMembers(old, accounts, notes);
  const taken = new Set();
  const wgs = [];
  for (const [id, wg] of Object.entries(old.wgs)) {
    const list = members[id] ?? [];
    if (!list.length) {
      notes.push(`"${wg.name}" has no members and is left out.`);
      continue;
    }
    let name = wg.name;
    for (let n = 2; taken.has(name); n++) name = `${wg.name} (${n})`;
    if (name !== wg.name) notes.push(`There is more than one "${wg.name}". One is now called "${name}".`);
    taken.add(name);

    const roles = readRoles(wg);
    const week = Number.isInteger(wg.cw) && wg.cw >= 1 && wg.cw <= 53 ? wg.cw : null;
    wgs.push({
      wg: { id: newId(id), name, count: list.length, maxMembers: wg.maxMembers ?? 4 },
      plan: {
        week: week ?? 1,
        ticks: readTicks(wg, roles, week !== null),
        roles,
        algorithm: ["fixed", "random"].includes(wg.algorithmType) ? wg.algorithmType : "rotating",
        noRepeatWindow: wg.noRepeatWindow ?? 1,
      },
      members: list.map((m) => ({
        user: accounts[m.uid].id,
        slot: m.slot,
        name: m.name || accounts[m.uid].name,
        active: m.active,
      })),
    });
  }
  return { accounts: Object.values(accounts), wgs, notes };
}

function save(tx, { accounts, wgs }) {
  const add = (collection, data, what) => {
    const record = new Record(tx.findCollectionByNameOrId(collection));
    record.load(data);
    if (collection === "users") record.setRandomPassword();
    try {
      // GitHub may keep an address to itself. PocketBase fills it in when that
      // person signs in, but would not accept the account without it here.
      if (collection === "users" && !data.email) tx.saveNoValidate(record);
      else tx.save(record);
    } catch (e) {
      throw new Error(`${what} cannot be saved: ${e.message ?? e}`);
    }
    return record;
  };
  for (const { wg } of wgs) add("wgs", wg, `The WG "${wg.name}"`);
  for (const { links, wg, ...user } of accounts) {
    const what = `The account of ${user.name} (${user.email || "no address"})`;
    const { id } = add("users", { ...user, wg: wg ? newId(wg) : "" }, what);
    const collectionRef = tx.findCollectionByNameOrId("users").id;
    for (const link of links) add("_externalAuths", { ...link, collectionRef, recordRef: id }, what);
  }
  for (const { wg, plan, members } of wgs) {
    add("wg_plans", { ...plan, wg: wg.id }, `The plan of "${wg.name}"`);
    for (const m of members) add("members", { ...m, wg: wg.id }, `${m.name} in "${wg.name}"`);
  }
}

/** Reads [file] and saves all of it, or nothing if anything goes wrong. */
function importFile(app, file, replace) {
  if (!file) throw new Error("Which file? The one that pocketbase/import/export.mjs has written.");
  const old = JSON.parse(toString($os.readFile(file)));
  const result = convert(old);
  const { accounts, wgs, notes } = result;

  app.runAllMigrations(); // on a new server that has never been started
  const existing = app.countRecords("users") + app.countRecords("wgs");
  if (existing && !replace) {
    throw new Error(`There are ${app.countRecords("users")} accounts and ${app.countRecords("wgs")}`
      + " WGs on this server already. Add --replace to delete them first.");
  }
  if (existing) {
    const name = `before_import_${new DateTime().string().replace(/[^0-9]/g, "").slice(0, 14)}.zip`;
    app.createBackup(name);
    console.log(`Backup made: ${name}`);
  }
  app.runInTransaction((tx) => {
    // The WGs first: they take plans and members along.
    for (const collection of ["wgs", "users"]) {
      for (const record of tx.findAllRecords(collection)) tx.delete(record);
    }
    save(tx, result);
  });

  const byEmail = accounts.filter((a) => !a.links.length).length;
  console.log(`Imported ${accounts.length} accounts and ${wgs.length} WGs.`);
  console.log(`${byEmail} of the accounts only sign in by email and need a new password.`);
  if (notes.length) {
    console.log(`\nWorth a look (${notes.length}):\n${notes.map((note) => `- ${note}`).join("\n")}`);
  }
}

module.exports = { importFile };
