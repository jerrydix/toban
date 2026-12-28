/// <reference path="../pb_data/types.d.ts" />

// Whether the account has ever had a picture. The first one can come from the
// sign-in provider, but never again after that. Kept up to date in pb_hooks.

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  // Hidden: nobody but the server reads or writes it.
  users.fields.add(new BoolField({ name: "hadPicture", hidden: true }));
  app.save(users);
  app.db().newQuery("UPDATE users SET hadPicture = TRUE WHERE picture != ''").execute();
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.removeByName("hadPicture");
  app.save(users);
});
