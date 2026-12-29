/// <reference path="../pb_data/types.d.ts" />

// A WG has room for everybody with an invite code. There used to be a limit of
// four people.

migrate((app) => {
  const wgs = app.findCollectionByNameOrId("wgs");
  wgs.fields.removeByName("maxMembers");
  app.save(wgs);
}, (app) => {
  const wgs = app.findCollectionByNameOrId("wgs");
  wgs.fields.add(new NumberField({
    name: "maxMembers", required: true, onlyInt: true, min: 1,
  }));
  app.save(wgs);
  app.db().newQuery("UPDATE wgs SET maxMembers = MAX(count, 4)").execute();
});
