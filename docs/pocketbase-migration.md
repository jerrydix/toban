# Moving toban from Firebase to PocketBase

The app was called Chores until 28 December 2026.

Written 27 December 2026. **Status: phases 1 to 5 are done**, on the
branch `pocketbase`. The server runs at `toban.jeremydix.com`, without the real
data so far. The live app still runs on Firebase. Next is phase 6, the switch.

## Goal

The app, the web version, sign-in and all data run on our own server. Everyone
keeps their account, their WG, their slot in the rota and this week's ticks.
Afterwards nothing in the app or the pipeline uses Firebase.

## What will be different

- **Everyone signs in again once.** Firebase sessions cannot be carried over.
- **Email users set a new password.** Firebase stores passwords in a format
  PocketBase cannot check. Google and GitHub users are not affected.
- **Everyone installs a new version once.** The new sign-in needs native code,
  which a Shorebird patch cannot deliver. Patches work as usual after that.
- **No ticking without internet.** Firestore saves ticks made offline and sends
  them later; PocketBase does not. The app will show the last loaded chores
  offline, and a tick that cannot be saved is undone with a message.
- **The app is only up when the server is.** Updates and backups become our job.

## Decisions

| Question | Answer |
|---|---|
| Address | `https://toban.eu` (at first `chores.jeremydix.com`, then `toban.jeremydix.com`), for both the web app and the backend. Goes to the new server right away: nobody uses the web app at the moment, and the old one stays at `chores-4725c.web.app` |
| Existing accounts and WGs | All move over |
| Sign-in | Email, Google, GitHub and OIDC. Apple stays off: it needs the paid developer membership |
| Mail | Password resets come from `chores@jeremydix.com` |
| Updates | GitHub builds one Docker image with backend and web app, the server pulls it. GitHub then needs no access to the server |

## Data

| Firestore | PocketBase | Change |
|---|---|---|
| Firebase Auth + `users/{uid}` | `users` | One record instead of two. `wg` is empty instead of `-1` when there is no WG |
| `wgs/{id}`: name, count, maxMembers | `wgs` | Only what somebody with an invite code gets to see. No limit on the number of people |
| `wgs/{id}`: week, tasks, roles, algorithm | `wg_plans`, one per WG | New: split off, so outsiders can no longer read a WG's chores |
| – | `invites`, at most one per WG | New: `code` lets others move in until `expires`. Only the server reads it |
| `wgs/{id}/members/{uid}` | `members` | `user` is unique, and so is `wg` + `slot`. Replaces the `memberIDs` list |

Records get new ids, because PocketBase does not accept Firebase's format. The
rota does not change: it goes by slot order and role order, not by id.

### Who may do what

| Collection | Read | Write from the app |
|---|---|---|
| `users` | yourself: `id = @request.auth.id` | yourself, but never `wg`: `... && @request.body.wg:isset = false` |
| `wgs` | `@request.auth.wg != "" && id = @request.auth.wg` | nobody, only through the server functions below |
| `wg_plans` | `@request.auth.wg != "" && wg = @request.auth.wg` | same, and only algorithm and repeat window |
| `members` | `@request.auth.wg != "" && wg = @request.auth.wg` | your own record, and only `active` |

This closes two gaps in today's rules: a member can remove a housemate, and a
user can add themselves to a WG without taking a slot.

### Server functions

These replace the five Firestore transactions. Each runs in one database
transaction on the server.

| Call | Does |
|---|---|
| `POST /api/toban/wgs` | Creates a WG |
| `POST /api/toban/invite` | Gives the WG's invite code, valid for a week; `renew` replaces it |
| `POST /api/toban/invited` | Says the name of the WG that a code is for; or missing |
| `POST /api/toban/join` | Takes the lowest free slot in the WG of a code; says joined or missing |
| `POST /api/toban/leave` | Leaves, and deletes the WG when it is empty |
| `POST /api/toban/ticks` | Changes only the ticks sent, so housemates don't overwrite each other |
| `POST /api/toban/roles` | Saves roles. The app sends the old name of anything renamed, so its tick is kept |
| `POST /api/toban/week` | Clears the ticks once when a new week starts. Refuses a week that has not begun anywhere yet, and never goes back |

## Phases

Everything up to phase 5 happens on a branch called `pocketbase`. The live app
is not touched.

### 1. Backend (done)

- `pocketbase/` in this repo: collections as migrations and the six functions as
  hooks. How to run it: [pocketbase/README.md](../pocketbase/README.md).
- Version pinned to 0.43.3. PocketBase is not at 1.0, so upgrades can break
  things and are done on purpose, after reading the changelog.
- Tests against a real local PocketBase, replacing the 40 rules tests and the
  repository part of the 16 emulator tests. Includes two people joining at once,
  two people ticking at once, and every "outsider tries to…" case.

**Done when** all those tests pass.

### 2. App data (done)

- Everything that talks to the server is in `lib/data/`: `backend.dart` (the
  connection), `session.dart` (who is signed in, and where they live) and
  `wg_repository.dart` (WGs). The pages and `MemberManager` only use those.
- The live streams (own user, WG list) load once, follow changes, and **load
  again after every reconnect**. Firestore did that by itself.
- The last loaded WG is kept on the device for a fast start and offline reading.
- Failed ticks are undone and reported. Today the error is only logged. The same
  goes for roles and settings that cannot be saved.
- The Firebase and Google packages are already gone from `pubspec.yaml`, and the
  preloads from `web/index.html`.
- Tests in `test/backend/` run the app against a real local PocketBase. They
  replace the emulator tests.

**Done when** the app flow tests pass with email sign-in.

### 3. Sign-in (done)

- The server decides which buttons appear, so a provider can be switched on
  without an app update. How: [pocketbase/README.md](../pocketbase/README.md).
- Every provider sends people back to one address, `/api/toban/signed-in` on
  our server, which passes them on to the web app or into the phone app.
- Web: the page itself goes to the provider and comes back. Not PocketBase's
  popup, which Safari blocks.
- Phones: system browser, then back into the app. PocketBase's simpler flow is
  unreliable from Android 15 on, because the app must stay connected in the
  background.
- Uses `flutter_web_auth_2` 5.1.0; version 6 needs a newer Flutter than 3.41.9.
- The leftovers of Firebase in the native projects are gone: the Gradle plugin,
  the config files and Google's URL scheme.
- Signing in with a provider leads to the existing account if the provider has
  confirmed the same email address. If that account's address was never confirmed
  with us, its password stops working: anybody could have signed up with it.
- **Stay signed in for a year.** The default is 5 days, which would sign out
  anyone who opens the app once a week.
- New passwords need 8 characters.

**Done when** each provider works on web (including Safari), Android 15 or
newer, and iPhone. That needs the clients from Google, GitHub and the OIDC
provider, and an https address, so it is tried on the server from phase 5, which
is why that one comes before phase 4.

### 4. Import (done, the real one follows in phase 6)

How to: [pocketbase/import/README.md](../pocketbase/import/README.md).

- An export script reads accounts and Firestore into a git-ignored folder. It
  only reads.
- An import command on the server creates users, WGs, plans and members. Google and GitHub
  accounts are linked by their provider's account id, so a changed or hidden
  email address does not matter.
- Whether an address was confirmed is taken over too, see phase 3.
- It prints what does not add up, and what it did: members without an account,
  people still listed in a WG they left, duplicate slots or WG names. Where there
  is a choice, housemates keep seeing what they see today. Anything can be put
  right in the old app before the real import.
- A separate comparison checks the result with the old app's own logic.
- Tried with what the last Firebase version of the app stored in Google's local
  emulators: 33 accounts and 13 WGs arrived the same, including the rota.

**Done when** a trial run with real data gives the same members, slots, roles and
ticks for every WG, and the same rota for the next 10 weeks.

Tried on 27 and 28 December 2026. The WGs in use arrived the same, including the
rota. What differed were leftovers: members whose account no longer exists, or
who had left, and WGs nobody lives in any more.

### 5. Server (done)

How to set it up, update it and restore a backup:
[pocketbase/README.md](../pocketbase/README.md#on-a-server).

- One Docker image: PocketBase, `pb_migrations`, `pb_hooks` and the web app.
  GitHub tests and builds it after every push to `pocketbase` or `main`.
- Runs under its final address from the start. The installed phone apps do
  not notice: they talk to Firebase directly.
- PocketBase behind the reverse proxy with HTTPS. It trusts the visitor's address
  the proxy passes on. Otherwise its rate limit treats everybody as one user.
- Password reset links open a page under `/_/`, the same path as the admin
  dashboard. The dashboard is protected with PocketBase's list of allowed admin
  addresses (`ADMIN_IPS`), not by blocking that path.
- Rate limit on, backup every night. Restoring one was tried, on an empty server
  and inside the container.
- Resend sends the mail.
- Still open: where the second copy of the backups goes.

**Done when** a test build runs for a few days against the server with a test WG.

### 6. Switch

Kept short, because hardly anybody uses the app at the moment: Firestore stays
writable, and the old app gets no notice. What people still do in it after the
import does not arrive on the new server.

1. Import the data on the server and compare, see
   [pocketbase/import/README.md](../pocketbase/import/README.md#for-real).
   `--replace` empties the server of what was tried on it.
2. Release 3.0.1 with Shorebird. Since 3.0.1 the app has an ID of its own,
   `com.jeremydix.toban`, so it is installed next to the old one, which can be
   deleted. 3.0.0 still had the old ID.
3. Merge into `main`. From then on every push to `main` patches 3.0.1, no longer
   2.3.0, which could not run the new code. The web app is no longer sent to
   Firebase Hosting, where it would look for its server in the wrong place.
4. On the server, change `TAG` to `latest` and update.

**Way back:** the old app and the old website keep working on Firebase until
phase 7.

### 7. Clean up, once the new app has proved itself

- Remove `firebase.json`, `firestore.rules` and `firestore-tests/`. The live app
  still needs them until then.
- Remove the import: what that is stands at the top of its README.
- Remove `.env.template`, and from GitHub the secrets for Firebase.
- Delete the Firebase project last. That also deletes its Google sign-in client,
  so the new server must use a Google client from a **separate** project.

## Who does what

**You:** the decisions above, the DNS entry and server login, the Google, GitHub
and OIDC clients and their secrets, the Firebase login for export and read-only
mode, the Shorebird login, and sending out the new version.

**Claude:** the code, tests, scripts and pipeline, and the exact steps for each
item in your list.

## Not part of this

Push notifications, and moving the week change to the server's clock. Both get
easier afterwards.

Live updates of housemates' ticks were on this list too. They came right after
the switch: the apps follow `wg_plans/*` and `members/*`, where the server only
reports the user's own WG.

## Checked and unchecked

Checked in PocketBase's documentation or source: password format, sign-in length,
account linking, id format, minimum password length, reset links and realtime
behaviour. The source on GitHub stops at 0.40.6. Id format, password length,
sign-in length, realtime, reset links and linking by email address were checked
again on the real 0.43.3, and so was linking by account id, with stand-ins for
Google and GitHub.

GitHub's changelog of August 2026: one client can have up to 10 return addresses.

Not checked yet: how many accounts use email sign-in. The trial import says so.
