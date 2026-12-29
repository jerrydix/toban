/// <reference path="../pb_data/types.d.ts" />

// WGs are no longer listed for everybody. Whoever wants to move in needs a code
// from somebody who lives there, see `invite` in pb_hooks/wg.js.

const MY_WG = '@request.auth.wg != "" && id = @request.auth.wg';
const SIGNED_IN = '@request.auth.id != ""';

migrate((app) => {
  const wgs = app.findCollectionByNameOrId("wgs");
  wgs.listRule = MY_WG;
  wgs.viewRule = MY_WG;
  // "This name is taken" would tell strangers which WGs there are.
  wgs.removeIndex("idx_wgs_name");
  app.save(wgs);

  // Without rules nobody but the server gets to see any of this.
  app.save(new Collection({
    type: "base",
    name: "invites",
    fields: [
      {
        name: "wg", type: "relation", required: true,
        collectionId: wgs.id, maxSelect: 1, cascadeDelete: true,
      },
      { name: "code", type: "text", required: true },
      { name: "expires", type: "date", required: true },
    ],
    indexes: [
      "CREATE UNIQUE INDEX idx_invites_wg ON invites (wg)",
      "CREATE UNIQUE INDEX idx_invites_code ON invites (code)",
    ],
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("invites"));
  const wgs = app.findCollectionByNameOrId("wgs");
  wgs.listRule = SIGNED_IN;
  wgs.viewRule = SIGNED_IN;
  wgs.addIndex("idx_wgs_name", true, "name", "");
  app.save(wgs);
});
