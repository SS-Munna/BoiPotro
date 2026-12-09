const { readFile } = require('node:fs/promises');
const { resolve } = require('node:path');
const { hash, normalized, categoryId, utf8Book } = require('../src/domain');

const projectId = 'demo-boipotro';
const storageBucket = `${projectId}.appspot.com`;
const brief = resolve(__dirname, '../../boipotro-brief');
const emulatorHosts = {
  FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9099',
  FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080',
  FIREBASE_STORAGE_EMULATOR_HOST: '127.0.0.1:9199',
};
const authors = {
  'Boi Potro': { alias: 'বইপত্র', bio: 'Original fiction prepared for the Boi Potro demonstration.' },
  'Rabindranath Tagore': { alias: 'রবীন্দ্রনাথ ঠাকুর', bio: 'Bengali poet, songwriter and author who received the 1913 Nobel Prize in Literature.' },
  'Rokeya Sakhawat Hossain': { alias: 'রোকেয়া সাখাওয়াত হোসেন', bio: 'Bengali writer and educator who advocated for girls’ education and women’s rights.' },
  'Bibhutibhushan Bandyopadhyay': { alias: 'বিভূতিভূষণ বন্দ্যোপাধ্যায়', bio: 'Bengali novelist and short-story writer whose work includes Pather Panchali and Aparajito.' },
};

function configureEmulators(env) {
  for (const name of ['GCLOUD_PROJECT', 'GOOGLE_CLOUD_PROJECT', 'FIREBASE_PROJECT']) {
    if (env[name] && env[name] !== projectId) throw new Error(`Refusing to bootstrap a different Firebase project (${name}).`);
  }
  if (env.FIREBASE_CONFIG) {
    const config = JSON.parse(env.FIREBASE_CONFIG);
    if (config.projectId !== projectId || (config.storageBucket && config.storageBucket !== storageBucket)) {
      throw new Error('Refusing to honour FIREBASE_CONFIG for a different Firebase project.');
    }
  }
  for (const [name, host] of Object.entries(emulatorHosts)) {
    if (env[name] && env[name].replace('localhost:', '127.0.0.1:') !== host) {
      throw new Error(`Refusing to use a non-demo emulator destination (${name}).`);
    }
    env[name] = host;
  }
  if (env.STORAGE_EMULATOR_HOST && !['http://127.0.0.1:9199', 'http://localhost:9199'].includes(env.STORAGE_EMULATOR_HOST)) {
    throw new Error('Refusing the configured storage service endpoint.');
  }
  env.STORAGE_EMULATOR_HOST = 'http://127.0.0.1:9199';
}

async function passwordPrompt() {
  const { stdin, stdout } = process;
  if (!stdin.isTTY || !stdout.isTTY) throw new Error('Run the administrator initializer in an interactive terminal.');
  stdout.write('Choose the temporary demo administrator password (at least 12 characters): ');
  return new Promise((accept, reject) => {
    let password = '';
    function finish(error) {
      stdin.off('data', collect);
      stdin.setRawMode(false);
      stdin.pause();
      stdout.write('\n');
      if (error) reject(error);
      else accept(password);
    }
    function collect(chunk) {
      for (const code of chunk) {
        if (code === '\u0003') return finish(new Error('Administrator setup cancelled.'));
        if (code === '\r' || code === '\n') return finish();
        if (code === '\u007f' || code === '\b') password = [...password].slice(0, -1).join('');
        else if (code >= ' ') password += code;
      }
    }
    stdin.setRawMode(true);
    stdin.setEncoding('utf8');
    stdin.on('data', collect);
    stdin.resume();
  });
}

async function seed(db, bucket, stamp) {
  const catalogue = [
    ...JSON.parse(await readFile(resolve(brief, 'catalogue/catalogue.json'), 'utf8')),
    // Real titles with original blurbs and demo prices; the app draws their covers.
    ...JSON.parse(await readFile(resolve(brief, '..', 'assets', 'sample-catalogue.json'), 'utf8'))
      .map((entry) => ({ ...entry, status: 'published' })),
    // Public-domain e-books from Wikisource, kept unpublished until staff publish them.
    ...JSON.parse(await readFile(resolve(brief, '..', 'assets', 'ebooks', 'drafts.json'), 'utf8'))
      .map((entry) => ({
        ...entry, status: 'draft', printPriceTaka: null, printStock: 0,
        originalReadingFile: `../../assets/ebooks/${entry.file}`,
      })),
  ];
  const coverPath = 'covers/monsoon/seed.png';
  const config = db.doc('config/store');
  await db.runTransaction(async (tx) => {
    const store = await tx.get(config);
    if (!store.exists) tx.create(config, { deliveryPoisha: 6000, allowDemoPurchases: true, updatedAt: stamp() });
  });
  for (const [index, entry] of catalogue.entries()) {
    const bookRef = db.doc(`books/${entry.id}`);
    if ((await bookRef.get()).exists) continue;
    let edition;
    if (entry.originalReadingFile) {
      const bytes = await readFile(resolve(brief, 'catalogue', entry.originalReadingFile));
      utf8Book(bytes);
      const version = hash(bytes);
      const path = `protectedBooks/${entry.id}/${version}.txt`;
      await bucket.file(path).save(bytes, { resumable: false, metadata: { contentType: 'text/plain', cacheControl: 'private, no-store' } });
      edition = { version, path, assistantAllowed: true, updatedAt: stamp() };
    }
    if (entry.id === 'monsoon') {
      const bytes = await readFile(resolve(brief, 'assets/monsoon-cover-art.png'));
      await bucket.file(coverPath).save(bytes, { resumable: false, metadata: { contentType: 'image/png', cacheControl: 'private, max-age=300' } });
    }
    const categoryIds = entry.genres.map(categoryId);
    const categoryRefs = categoryIds.map((key) => db.doc(`categories/${key}`));
    await db.runTransaction(async (tx) => {
      const [existing, ...categories] = await tx.getAll(bookRef, ...categoryRefs);
      if (existing.exists) return;
      tx.create(bookRef, {
        title: entry.title, alias: entry.alias ?? '', author: entry.author,
        authorBio: authors[entry.author]?.bio ?? '', authorAlias: authors[entry.author]?.alias ?? '',
        normalizedTitle: normalized(entry.title), normalizedAuthor: normalized(entry.author), normalizedAlias: normalized(entry.alias ?? ''),
        language: entry.language, genres: entry.genres, categoryIds, description: entry.description,
        rights: edition ? 'Original Boi Potro demonstration story.' : 'Print catalogue listing only.',
        printPrice: entry.printPriceTaka == null ? null : entry.printPriceTaka * 100,
        ebookPrice: entry.ebookPriceTaka == null ? null : entry.ebookPriceTaka * 100,
        printStock: entry.printStock, status: entry.status, hasEbook: Boolean(edition), assistantAllowed: Boolean(edition),
        featured: entry.id === 'sultana', popular: ['gitanjali', 'pather', 'sultana'].includes(entry.id),
        coverPath: entry.id === 'monsoon' ? coverPath : null,
        publishedAt: entry.status === 'published' ? new Date(Date.UTC(2026, 0, 1, 0, -index)) : null,
        createdAt: stamp(), updatedAt: stamp(),
      });
      tx.create(db.doc(`inventory/${entry.id}`), { stock: entry.printStock, revision: 1, updatedAt: stamp() });
      if (edition) tx.create(db.doc(`editions/${entry.id}`), edition);
      for (const [genreIndex, category] of categories.entries()) {
        if (!category.exists) tx.create(categoryRefs[genreIndex], { name: entry.genres[genreIndex], active: true, createdAt: stamp(), updatedAt: stamp() });
      }
    });
  }
}

async function main() {
  if (process.argv.length > 3 || (process.argv[2] && process.argv[2] !== '--seed-only')) throw new Error('Usage: node scripts/bootstrap.js [--seed-only]');
  configureEmulators(process.env);
  const { initializeApp, deleteApp } = require('firebase-admin/app');
  const { getAuth } = require('firebase-admin/auth');
  const { getFirestore, FieldValue } = require('firebase-admin/firestore');
  const { getStorage } = require('firebase-admin/storage');
  const app = initializeApp({ projectId, storageBucket });
  const db = getFirestore(app);
  const auth = getAuth(app);
  const stamp = () => FieldValue.serverTimestamp();
  try {
    await seed(db, getStorage(app).bucket(), stamp);
    console.log('Demo catalogue and settings are ready.');
    if (process.argv[2] === '--seed-only') return;
    const config = db.doc('config/store');
    const existingUid = (await config.get()).get('adminUid');
    if (existingUid) {
      const user = await auth.getUser(existingUid);
      if (user.email !== 'admin@gmail.com') throw new Error('A different administrator is already configured.');
      if (user.customClaims?.storeRole !== 'admin') await auth.setCustomUserClaims(existingUid, { ...user.customClaims, storeRole: 'admin' });
      console.log('The existing demo administrator is ready.');
      return;
    }
    const password = await passwordPrompt();
    if (password.length < 12 || password.length > 128) throw new Error('Choose a password from 12 to 128 characters.');
    let user;
    try {
      user = await auth.createUser({ email: 'admin@gmail.com', password, displayName: 'Store administrator' });
    } catch (error) {
      if (error.code === 'auth/email-already-exists') throw new Error('This email already exists without a trusted administrator binding. Resolve it in the Auth emulator before bootstrapping.');
      throw error;
    }
    await db.runTransaction(async (tx) => {
      if ((await tx.get(config)).get('adminUid')) throw new Error('An administrator was provisioned concurrently.');
      tx.update(config, { adminUid: user.uid, updatedAt: stamp() });
      tx.create(db.doc(`access/${user.uid}`), { role: 'admin', suspended: false, updatedAt: stamp() });
      tx.create(db.doc(`users/${user.uid}`), { displayName: 'Store administrator', locale: 'English', updatedAt: stamp() });
    });
    await auth.setCustomUserClaims(user.uid, { storeRole: 'admin' });
    console.log('Demo administrator provisioned. Sign in as admin or admin@gmail.com.');
  } finally {
    await deleteApp(app);
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
