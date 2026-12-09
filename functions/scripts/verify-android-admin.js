const { randomBytes } = require('node:crypto');
const { mkdtemp, rm, rmdir, writeFile } = require('node:fs/promises');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');
const { spawn } = require('node:child_process');

const projectId = 'demo-boipotro';
const workspace = resolve(__dirname, '../..');

function runFlutter(device, definitions) {
  const args = ['test', 'integration_test/admin_flow_test.dart', '-d', device, '--flavor', 'demo', `--dart-define-from-file=${definitions}`];
  return new Promise((resolveRun, reject) => {
    const options = { cwd: workspace, stdio: 'inherit', env: { ...process.env, DEBUG: '' } };
    const command = `& flutter.bat ${args.map((arg) => `'${arg.replaceAll("'", "''")}'`).join(' ')}; exit $LASTEXITCODE`;
    const child = process.platform === 'win32'
      ? spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-EncodedCommand', Buffer.from(command, 'utf16le').toString('base64')], options)
      : spawn('flutter', args, options);
    child.once('error', reject);
    child.once('exit', (code) => resolveRun(code ?? 1));
  });
}

async function main() {
  const device = process.argv[2] ?? 'emulator-5554';
  if (!/^emulator-\d+$/.test(device)) throw new Error('Pass a local Android emulator ID.');
  process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
  process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';

  const { initializeApp, deleteApp } = require('firebase-admin/app');
  const { getAuth } = require('firebase-admin/auth');
  const { getFirestore, FieldValue } = require('firebase-admin/firestore');
  const app = initializeApp({ projectId });
  const auth = getAuth(app);
  const db = getFirestore(app);
  const config = db.doc('config/store');
  let uid;
  let temp;
  try {
    if ((await config.get()).get('adminUid')) throw new Error('Use a disposable emulator without an existing administrator.');
    const password = `Android-QA-${randomBytes(20).toString('hex')}`;
    const user = await auth.createUser({ email: 'admin@gmail.com', password, displayName: 'Temporary QA administrator' });
    uid = user.uid;
    await auth.setCustomUserClaims(uid, { storeRole: 'admin' });
    await db.runTransaction(async (tx) => {
      if ((await tx.get(config)).get('adminUid')) throw new Error('An administrator was created concurrently.');
      tx.set(config, { adminUid: uid }, { merge: true });
      tx.create(db.doc(`access/${uid}`), { role: 'admin', suspended: false });
    });
    temp = await mkdtemp(join(tmpdir(), 'boipotro-qa-'));
    const definitions = join(temp, 'defines.json');
    await writeFile(definitions, JSON.stringify({ QA_ADMIN_PASSWORD: password }), { mode: 0o600 });
    process.exitCode = await runFlutter(device, definitions);
  } finally {
    if (temp) await rm(join(temp, 'defines.json'), { force: true }).then(() => rmdir(temp));
    if (uid) {
      await db.runTransaction(async (tx) => {
        if ((await tx.get(config)).get('adminUid') === uid) {
          tx.update(config, { adminUid: FieldValue.delete() });
        }
        tx.delete(db.doc(`access/${uid}`));
        tx.delete(db.doc(`users/${uid}`));
      });
      await auth.deleteUser(uid);
    }
    await deleteApp(app);
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
