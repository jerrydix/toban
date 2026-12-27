# Backend

PocketBase with the collections, access rules and server functions of Chores.
Why and how we get there: [docs/pocketbase-migration.md](../docs/pocketbase-migration.md).

| | |
|---|---|
| `pb_migrations/` | The database and who may read and write what |
| `pb_hooks/chores.pb.js` | The addresses the app calls |
| `pb_hooks/wg.js` | What they do: create, join, leave, tick, save roles, new week |
| `tests/` | Run against a real PocketBase, with a fresh database per file |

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
