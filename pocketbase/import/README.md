# Moving over from Firebase

Needed once, and deleted afterwards together with `pb_hooks/firebase.pb.js`,
`pb_hooks/firebase.js`, `tests/import.test.mjs` and
`test/backend/import_test.dart`. Run everything from the top folder of this repo.

## Try it

Nothing is changed by this, neither in Firebase nor on the server.

1. **Get a key.** Open the
   [service accounts](https://console.firebase.google.com/project/chores-4725c/settings/serviceaccounts/adminsdk)
   of the Firebase project and choose "Generate new private key". The file opens
   the whole project to anybody who has it, so keep it out of this repo.
2. **Read everything from Firebase** into `pocketbase/import/data/firebase.json`,
   which git ignores. Passwords are not read.

   ```bash
   node pocketbase/import/export.mjs ~/Downloads/chores-4725c-firebase-adminsdk-XXXX.json
   ```

3. **Import it on this computer**, into a database that is deleted again:

   ```bash
   node pocketbase/import/trial.mjs
   ```

It lists what does not add up in the old data and what it did about that, for
example somebody who left a WG but is still listed there. Then it compares old
and new: accounts, members, roles, ticks and the rota for the next 10 weeks.
Everything reported as different should be explained by that list. To have it
another way, change it in the old app or in the Firebase console, and repeat
steps 2 and 3.

## For real

When depends on the plan: [docs/pocketbase-migration.md](../../docs/pocketbase-migration.md#6-switch).
From then on, what people do in the old app no longer arrives here.

1. Repeat steps 2 and 3 above, so that it is today's data.
2. Import it on the server. The file goes straight into the container and is not
   stored there:

   ```bash
   ssh SERVER 'cd /opt/chores && docker compose exec -T chores pocketbase import-firebase /dev/stdin --dir=/data --hooksDir=/app/pb_hooks --migrationsDir=/app/pb_migrations' < pocketbase/import/data/firebase.json
   ```

   It refuses if there are accounts or WGs on the server already, for example
   from trying things out. With `--replace` after `/dev/stdin` it makes a backup,
   deletes them and then imports. The administrator and the settings stay. Either
   everything is imported or nothing.
3. Compare. This asks for the administrator's address and password:

   ```bash
   dart run pocketbase/import/compare.dart https://chores.jeremydix.com
   ```

4. Delete the key file and `pocketbase/import/data`. Delete the key itself too,
   in the [Google Cloud console](https://console.cloud.google.com/iam-admin/serviceaccounts?project=chores-4725c):
   open the `firebase-adminsdk` account, then "Keys".

## What people notice

- Google and GitHub: nothing, they sign in as before. They are recognised by
  their id there, so a new or hidden address does not matter.
- Email: they choose "Forgot password?" once. That needs a mail server, see
  `SMTP_HOST` in [.env.example](../.env.example).
