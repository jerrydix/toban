// Tries the import on this computer: imports data/firebase.json into an empty
// database, compares the two and deletes the database again.
//
//   node pocketbase/import/trial.mjs
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { importFile, startServer } from '../tests/server.mjs';
import { FILE } from './export.mjs';

const file = process.argv[2] ?? FILE;
const dir = mkdtempSync(join(tmpdir(), 'chores-trial-'));
let server;
try {
  const { status, output } = await importFile(dir, file);
  console.log(output);
  if (status !== 0) throw new Error('The import did not work.');

  server = await startServer({ dir });
  const { status: same, error } = spawnSync('dart',
    ['run', fileURLToPath(new URL('compare.dart', import.meta.url)), server.url, file], {
      cwd: fileURLToPath(new URL('../..', import.meta.url)),
      env: { ...process.env, ADMIN_EMAIL: server.ADMIN, ADMIN_PASSWORD: server.PASSWORD },
      stdio: 'inherit',
    });
  if (error) throw new Error(`Comparing needs dart, which comes with Flutter: ${error.message}`);
  process.exitCode = same ?? 1;
} catch (e) {
  console.error(e.message);
  process.exitCode = 1;
} finally {
  await server?.stop();
  rmSync(dir, { recursive: true, force: true });
}
