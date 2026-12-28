/// <reference path="../pb_data/types.d.ts" />

// A picture for the user's own account, and whether they have a password.

const untouched = (...fields) =>
  fields.map((f) => `@request.body.${f}:isset = false`).join(" && ");

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  // The apps send a small square. Protected: only who may read the account gets
  // to see it, which is nobody but the user.
  users.fields.add(new FileField({
    name: "picture",
    maxSelect: 1,
    maxSize: 2 * 1024 * 1024,
    mimeTypes: ["image/jpeg", "image/png"],
    protected: true,
  }));
  // Who came through Google has a random password that nobody knows, so there is
  // none to change. Kept up to date in pb_hooks.
  users.fields.add(new BoolField({ name: "hasPassword" }));
  users.createRule = untouched("wg", "hasPassword");
  users.updateRule = `id = @request.auth.id && ${untouched("wg", "hasPassword")}`;
  app.save(users);

  app.db().newQuery(`UPDATE users SET hasPassword = TRUE WHERE id NOT IN
    (SELECT recordRef FROM _externalAuths)`).execute();
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.removeByName("picture");
  users.fields.removeByName("hasPassword");
  users.createRule = untouched("wg");
  users.updateRule = `id = @request.auth.id && ${untouched("wg")}`;
  app.save(users);
});
