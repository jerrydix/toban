/// <reference path="../pb_data/types.d.ts" />

// Moves everybody over from Firebase, once. See pocketbase/import/README.md.
//
//   pocketbase import-firebase FILE [--replace]

const command = new Command({
  use: "import-firebase FILE",
  short: "Imports accounts and WGs that pocketbase/import/export.mjs has read from Firebase",
  run: (cmd, args) => {
    const { importFile } = require(`${__hooks}/firebase.js`);
    try {
      importFile($app, args[0], cmd.flags().getBool("replace"));
    } catch (e) {
      console.log(`Nothing was imported. ${e.message ?? e}`);
      $os.exit(1);
    }
  },
});
command.flags().bool("replace", false,
  "first delete all accounts and WGs on this server, after making a backup");
$app.rootCmd.addCommand(command);
