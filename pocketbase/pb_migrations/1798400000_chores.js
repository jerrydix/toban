/// <reference path="../pb_data/types.d.ts" />

// The whole database: users, wgs, wg_plans and members.
//
// The rules below only allow what the app may do directly. Everything that
// touches more than one record, or could overwrite a housemate's change, goes
// through the server functions in pb_hooks, which are not bound by the rules.
//
// Rules lean on `users.wg`. That is safe because nobody can write it: the rule
// on `users` refuses it, and only the server functions set it.

const MY_WG = '@request.auth.wg != "" && wg = @request.auth.wg';
const untouched = (...fields) =>
  fields.map((f) => `@request.body.${f}:isset = false`).join(" && ");

migrate((app) => {
  // What the WG picker shows. Every signed-in user can read it, so nothing
  // about the people or their chores belongs in here.
  const wgs = new Collection({
    type: "base",
    name: "wgs",
    listRule: '@request.auth.id != ""',
    viewRule: '@request.auth.id != ""',
    createRule: null,
    updateRule: null,
    deleteRule: null,
    fields: [
      { name: "name", type: "text", required: true, max: 100 },
      { name: "count", type: "number", required: true, onlyInt: true, min: 1 },
      { name: "maxMembers", type: "number", required: true, onlyInt: true, min: 1 },
      { name: "created", type: "autodate", onCreate: true },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_wgs_name ON wgs (name)"],
  });
  app.save(wgs);

  const users = app.findCollectionByNameOrId("users");
  users.fields.add(new RelationField({
    name: "wg",
    collectionId: wgs.id,
    maxSelect: 1,
    cascadeDelete: false,
  }));
  // Filled in by a hook when a sign-up comes without one.
  users.fields.getByName("name").required = true;
  // Google and GitHub offer a profile picture. It is not taken over: whoever
  // wants one in the app chooses it there.
  users.fields.removeByName("avatar");
  users.oauth2.mappedFields.avatarURL = "";
  users.listRule = "id = @request.auth.id";
  users.viewRule = "id = @request.auth.id";
  users.createRule = untouched("wg");
  users.updateRule = `id = @request.auth.id && ${untouched("wg")}`;
  users.deleteRule = null;
  // A year. The default of five days would sign out everybody who opens the
  // app once a week. The app renews this each time it starts.
  users.authToken.duration = 365 * 24 * 60 * 60;
  app.save(users);

  // A WG's chores. Only its members can see them.
  app.save(new Collection({
    type: "base",
    name: "wg_plans",
    listRule: MY_WG,
    viewRule: MY_WG,
    createRule: null,
    // Leaves the algorithm and the repeat window. Ticks and roles are saved by
    // server functions: written from here, one phone's copy would replace what
    // the others ticked in the meantime.
    updateRule: `${MY_WG} && ${untouched("wg", "week", "ticks", "roles")}`,
    deleteRule: null,
    fields: [
      {
        name: "wg", type: "relation", required: true,
        collectionId: wgs.id, maxSelect: 1, cascadeDelete: true,
      },
      { name: "week", type: "number", required: true, onlyInt: true, min: 1, max: 53 },
      // role -> chore -> done
      { name: "ticks", type: "json", maxSize: 200000 },
      // [{ name, iconCodePoint, iconFontFamily,
      //    tasks: [{ name, codePoint, fontFamily }] }]
      // The order matters: the rota goes by it.
      { name: "roles", type: "json", maxSize: 200000 },
      {
        name: "algorithm", type: "select", required: true, maxSelect: 1,
        values: ["rotating", "fixed", "random"],
      },
      { name: "noRepeatWindow", type: "number", onlyInt: true, min: 0 },
      { name: "created", type: "autodate", onCreate: true },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_wg_plans_wg ON wg_plans (wg)"],
  }));

  // Who lives where. One WG per person, one person per slot.
  app.save(new Collection({
    type: "base",
    name: "members",
    listRule: MY_WG,
    viewRule: MY_WG,
    createRule: null,
    // Leaves `active`, and only on your own record.
    updateRule: `user = @request.auth.id && ${untouched("wg", "user", "slot", "name")}`,
    deleteRule: null,
    fields: [
      {
        name: "wg", type: "relation", required: true,
        collectionId: wgs.id, maxSelect: 1, cascadeDelete: true,
      },
      {
        name: "user", type: "relation", required: true,
        collectionId: users.id, maxSelect: 1, cascadeDelete: true,
      },
      // Position in the rota, from 0.
      { name: "slot", type: "number", onlyInt: true, min: 0 },
      // Copied from the user, whose own record housemates cannot read.
      { name: "name", type: "text", required: true, max: 255 },
      { name: "active", type: "bool" },
      { name: "created", type: "autodate", onCreate: true },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
    indexes: [
      "CREATE UNIQUE INDEX idx_members_user ON members (user)",
      "CREATE UNIQUE INDEX idx_members_slot ON members (wg, slot)",
    ],
  }));

  const settings = app.settings();
  settings.meta.appName = "Chores";
  // Runs after server.pb.js has set the address of a real server.
  settings.meta.appURL = $os.getenv("APP_URL") || "https://chores.jeremydix.com";
  settings.meta.senderName = "Chores";
  settings.meta.senderAddress = "chores@jeremydix.com";
  app.save(settings);
}, (app) => {
  app.delete(app.findCollectionByNameOrId("members"));
  app.delete(app.findCollectionByNameOrId("wg_plans"));
  const users = app.findCollectionByNameOrId("users");
  users.createRule = "";
  users.updateRule = "id = @request.auth.id";
  users.deleteRule = "id = @request.auth.id";
  users.fields.removeByName("wg");
  users.fields.getByName("name").required = false;
  users.authToken.duration = 432000;
  app.save(users);
  app.delete(app.findCollectionByNameOrId("wgs"));
});
