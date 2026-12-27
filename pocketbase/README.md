# Backend

PocketBase with the collections, access rules and server functions of Chores.
Why and how we get there: [docs/pocketbase-migration.md](../docs/pocketbase-migration.md).

| | |
|---|---|
| `pb_migrations/` | The database and who may read and write what |
| `pb_hooks/chores.pb.js` | The addresses the app calls |
| `pb_hooks/wg.js` | What they do: create, join, leave, tick, save roles, new week |
| `tests/` | Run against a real PocketBase, with a fresh database per file. `provider.mjs` is a small stand-in for Google |

Needs Node 22 or newer, nothing to install.

```bash
pocketbase/fetch.sh                        # once: downloads and checks PocketBase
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

## Sign-in providers

The app shows a button for every provider that is switched on in the dashboard:
Collections → `users` → settings (cogwheel) → Options → OAuth2. Each needs a
client ID and a secret, which you get by registering the app with the provider.
The secrets stay in the database; never put them in this repo.

They all ask for a return address (also called callback or redirect). It is
always the same, and **not** the one PocketBase's own guide mentions:

```
https://chores.jeremydix.com/api/chores/signed-in
```

While the server runs under another address as well, enter both.

| | Where to register | Good to know |
|---|---|---|
| Google | [console.cloud.google.com](https://console.cloud.google.com/auth/clients) → OAuth client → Web application | Use a new project: the Firebase one gets deleted. Set the audience to External and publish the app |
| GitHub | [github.com/settings/developers](https://github.com/settings/developers) → OAuth Apps | Leave wildcard matching off |
| OIDC | At your own provider: a confidential client with the scopes `openid email profile` | Switch PKCE on. The display name in the dashboard is the button's tooltip |

The provider has to say that the email address is confirmed, or nobody can sign
in with it. Google and GitHub do. An OIDC server has to send the claim
`email_verified: true`, which some only do once told to.

Apple does not work yet: it sends its answer as a form, which
`/api/chores/signed-in` does not accept.

To try a sign-in without any of them, start `node pocketbase/tests/provider.mjs`
and switch on OIDC in your local dashboard, with PKCE, the client from the top of
that file and `http://127.0.0.1:8091` plus `/authorize`, `/token` and
`/userinfo`. On the web, open the app through PocketBase
(`pocketbase serve --publicDir=build/web`), because that is where the answer is
sent.
