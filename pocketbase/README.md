# Backend

PocketBase with the collections, access rules and server functions of toban.
Why and how we get there: [docs/pocketbase-migration.md](../docs/pocketbase-migration.md).

| | |
|---|---|
| `pb_migrations/` | The database and who may read and write what |
| `pb_hooks/chores.pb.js` | The addresses the app calls |
| `pb_hooks/wg.js` | What they do: create, invite, join, leave, tick, save roles, new week |
| `pb_hooks/signin.pb.js` | Passkeys, codes from an authenticator app, new passwords |
| `server/` | The program itself, in Go: PocketBase, and the libraries that check passkeys ([go-webauthn](https://github.com/go-webauthn/webauthn)) and codes ([otp](https://github.com/pquerna/otp)) |
| `pb_hooks/server.pb.js` | What only matters on a real server: limits, mail, backups, the web app's files |
| `import/`, `pb_hooks/firebase*` | Moving over from Firebase, once: [import/README.md](import/README.md) |
| `Dockerfile`, `compose.yaml` | Backend and web app in one image, and how to run it |
| `tests/` | Run against a real PocketBase, with a fresh database per file. `provider.mjs` is a small stand-in for Google |

Needs Node 22 or newer and Go (`brew install go`).

```bash
pocketbase/build.sh                        # once, and after changes in server/
node --test pocketbase/tests/*.test.mjs    # about 5 seconds
pocketbase/bin/pocketbase serve            # http://127.0.0.1:8090, dashboard at /_/
```

To use the app with it, or to test the app against it (the tests start their own
server):

```bash
flutter run -d chrome --dart-define=BACKEND_URL=http://127.0.0.1:8090
flutter test
```

Once a migration has run on the server, don't edit it. Add a new file instead.

## On a server

Needs Docker, a reverse proxy with HTTPS and a DNS entry for the address.
GitHub builds the image after every push, if all tests pass: `next` from the
branch `pocketbase`, `latest` from `main`.

**Set up**

1. Copy `compose.yaml` and `.env.example` into a folder on the server, rename
   the second one to `.env` and fill it in.
2. Start it, then create the administrator. The password is asked for, so it
   does not end up in the shell's history:

   ```bash
   docker compose up -d --wait
   ```

   ```bash
   docker compose exec chores sh -c 'read -rsp "Password: " p && pocketbase superuser upsert YOUR_EMAIL "$p" --dir=/data'
   ```

3. Send the address to `127.0.0.1:8090` in the reverse proxy. It has to
   - put the visitor's address at the end of `X-Forwarded-For`. Most do this by
     themselves. With a second proxy in front, like a CDN, it has to be told to
     trust that one, or the login limit counts all visitors as one,
   - leave connections open that are quiet for up to 6 minutes. Live updates
     need them. Shorter works as well, but the app then reconnects all the time.
4. Open `/_/` and switch on the [sign-in providers](#sign-in-providers).

**Update**

```bash
docker compose pull && docker compose up -d --wait
```

To go back to an older version, set `TAG` in `.env` to the commit it was built
from. Not across a new file in `pb_migrations/`: restore a backup for that.

**Move to another address.** The phone apps have the address built in, and
keep the old one until they are updated. So both have to work for a while:

1. Point the new address at the server in DNS, and add it to the reverse proxy
   next to the old one.
2. Add the new return address at every [sign-in provider](#sign-in-providers),
   and keep the old one. Let the mail provider send for the new domain, then
   change the sender in the dashboard under Settings → Mail settings.
3. Set `APP_URL` in `.env` and start again. From now on all
   [passkeys](#passkeys-and-codes) have to be set up again.
4. Change the address in `lib/data/backend.dart` and `iphone/toban/TobanApp.swift`
   and release the apps. Not before the new address answers.
5. Let the old address lead to the new one, all but `/api/`, which the apps that
   are not updated yet still use. With Caddy:

   ```
   old.example.com {
       handle /api/* {
           reverse_proxy 127.0.0.1:8090
       }
       handle {
           redir https://new.example.com{uri} permanent
       }
   }
   ```

**Mail** only goes to people who forgot their password, or sign in from somewhere
new. Without `SMTP_HOST` everything else works. The mail provider has to be
allowed to send for the address in DNS (SPF and DKIM), or mails end up as spam.

**Backups** are made every night at 2:00 UTC and kept for two weeks, on the same
disk. That does not help when the server is gone, so store them elsewhere too:

- either in the dashboard under Settings → Backups, with any storage that speaks
  S3. They then go there *instead*,
- or with whatever already backs up the server:
  `docker compose cp chores:/data/backups .` copies them out of the volume.

A backup contains everybody's addresses and the keys of all sessions. Keep it as
safe as the server.

**Restore:** Settings → Backups in the dashboard, upload the file if it is not in
the list, then restore. Works on a new, empty server too: do steps 1 and 2 first.
The administrator is the one from the backup afterwards.

**Try the phone app** before it is released. On Android the test version is an
app of its own, "toban test":

```bash
flutter build apk --profile --target-platform android-arm64
```

On an iPhone it replaces the one that is installed, see
[iphone/README.md](../iphone/README.md).

## Passkeys and codes

Both are set up by the users themselves, on the profile page.

**Passkeys** belong to the host in the application URL (`APP_URL`). When that
changes, nobody can use theirs any more, and whoever has nothing else is locked
out. Forgetting a password helps them: the link in the mail sets a new one.

The phone apps use passkeys on a page of the website, `web/passkey.html`. Apple
only lets apps from its paid program use them directly.

**Codes** are asked for after a password and after a provider, but not after a
passkey, which is two steps in one already. Whoever has lost the authenticator app
and the recovery codes needs you: make sure that it is really them, then delete
their record in the collection `codes` in the dashboard.

PocketBase only allows a second step with a second way to sign in. Leave OAuth2
switched on for `users`, even without any providers.

## Sign-in providers

The app shows a button for every provider that is switched on in the dashboard:
Collections → `users` → settings (cogwheel) → Options → OAuth2. Whoever is signed
in can also link them to their account, on the profile page. Whoever has never had
a picture gets the one from the first provider that has any. Each needs a client ID
and a secret, which you get by registering the app with the provider.
The secrets stay in the database; never put them in this repo.

They all ask for a return address (also called callback or redirect). It is
always the same, and **not** the one PocketBase's own guide mentions:

```
https://toban.eu/api/toban/signed-in
```

| | Where to register | Good to know |
|---|---|---|
| Google | [console.cloud.google.com](https://console.cloud.google.com/auth/clients) → OAuth client → Web application | Use a new project: the Firebase one gets deleted. Set the audience to External and publish the app |
| GitHub | [github.com/settings/developers](https://github.com/settings/developers) → OAuth Apps | Leave wildcard matching off |
| OIDC | At your own provider: a confidential client with the scopes `openid email profile` | Switch PKCE on. The display name in the dashboard is the button's tooltip |

The provider has to say that the email address is confirmed, or nobody can sign
in with it. Google and GitHub do. An OIDC server has to send the claim
`email_verified: true`, which some only do once told to.

Apple does not work yet: it sends its answer as a form, which
`/api/toban/signed-in` does not accept.

To try a sign-in without any of them, start `node pocketbase/tests/provider.mjs`
and switch on OIDC in your local dashboard, with PKCE, the client from the top of
that file and `http://127.0.0.1:8091` plus `/authorize`, `/token` and
`/userinfo`. On the web, open the app through PocketBase
(`pocketbase serve --publicDir=build/web`), because that is where the answer is
sent.
