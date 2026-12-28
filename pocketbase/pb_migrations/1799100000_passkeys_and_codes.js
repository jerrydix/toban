/// <reference path="../pb_data/types.d.ts" />

// Passkeys, and codes from an authenticator app as a second step. How they are
// checked is in pb_hooks/passkeys.js and pb_hooks/codes.js.

const untouched = (...fields) =>
  fields.map((f) => `@request.body.${f}:isset = false`).join(" && ");

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  const user = {
    name: "user", type: "relation", required: true,
    collectionId: users.id, maxSelect: 1, cascadeDelete: true,
  };

  // The app lists and removes them. Only the server functions add any.
  app.save(new Collection({
    type: "base",
    name: "passkeys",
    listRule: "user = @request.auth.id",
    viewRule: "user = @request.auth.id",
    createRule: null,
    updateRule: null,
    deleteRule: "user = @request.auth.id",
    fields: [
      user,
      // Where it is kept, like "iCloud Keychain". Empty if that is unknown.
      { name: "name", type: "text", max: 100 },
      { name: "credential", type: "text", required: true, max: 1400, hidden: true },
      // The public key, and what else server/signin.go wants to know next time.
      // Nobody could sign in with what is stored here.
      { name: "data", type: "json", required: true, maxSize: 10000, hidden: true },
      { name: "lastUsed", type: "date" },
      { name: "created", type: "autodate", onCreate: true },
    ],
    indexes: [
      "CREATE UNIQUE INDEX idx_passkeys_credential ON passkeys (credential)",
      "CREATE INDEX idx_passkeys_user ON passkeys (user)",
    ],
  }));

  // Without rules nobody but the server gets to see any of this.
  app.save(new Collection({
    type: "base",
    name: "codes",
    fields: [
      user,
      // What the authenticator app has as well. Counts once `hasCodes` is set.
      { name: "secret", type: "text", required: true },
      // The time of the last code, which cannot be used again.
      { name: "step", type: "number", onlyInt: true, min: 0 },
      // Hashes of the codes for when the authenticator app is gone.
      { name: "recovery", type: "json" },
      { name: "failures", type: "number", onlyInt: true, min: 0 },
      { name: "blockedUntil", type: "date" },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_codes_user ON codes (user)"],
  }));

  users.fields.add(new BoolField({ name: "hasCodes" }));
  const kept = untouched("wg", "hasPassword", "hasCodes");
  users.createRule = kept;
  users.updateRule = `id = @request.auth.id && ${kept}`;
  // PocketBase answers the first step with an id instead of a session, and
  // /api/toban/codes/sign-in takes that together with the code. A passkey is two
  // steps in one already. Linking a provider is no sign-in, but only for the
  // account that is signed in: anybody can send along a session of their own.
  //
  // It only allows this with a second way to sign in. The providers are one, even
  // while there are none.
  users.oauth2.enabled = true;
  users.mfa.enabled = true;
  users.mfa.duration = 10 * 60;
  users.mfa.rule =
    'hasCodes = true && @request.context != "passkey" && @request.auth.id != id';
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.mfa.enabled = false;
  users.mfa.rule = "";
  users.fields.removeByName("hasCodes");
  users.createRule = untouched("wg", "hasPassword");
  users.updateRule = `id = @request.auth.id && ${untouched("wg", "hasPassword")}`;
  app.save(users);
  app.delete(app.findCollectionByNameOrId("codes"));
  app.delete(app.findCollectionByNameOrId("passkeys"));
});
