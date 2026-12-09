const assert = require('node:assert/strict');
const test = require('node:test');
const { randomUUID } = require('node:crypto');

const projectId = 'demo-boipotro';
const storageBucket = `${projectId}.appspot.com`;
process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
process.env.FIREBASE_STORAGE_EMULATOR_HOST = '127.0.0.1:9199';
process.env.STORAGE_EMULATOR_HOST = 'http://127.0.0.1:9199';

const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');

const app = initializeApp({ projectId, storageBucket });
const db = getFirestore(app);
const auth = getAuth(app);
const bucket = getStorage(app).bucket();
const config = db.doc('config/store');
const identityBase = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const firestoreBase = `http://127.0.0.1:8080/v1/projects/${projectId}/databases/(default)/documents`;
const functionsBase = `http://127.0.0.1:5001/${projectId}/us-central1`;
const storageBase = `http://127.0.0.1:9199/v0/b/${storageBucket}/o`;

function jsonPost(url, data, token) {
  return fetch(url, {
    method: 'POST', headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify(data),
  });
}

async function identity(operation, data) {
  const response = await jsonPost(`${identityBase}/accounts:${operation}?key=demo-key`, { ...data, returnSecureToken: true });
  const payload = await response.json();
  assert.ok(response.ok, JSON.stringify(payload));
  return payload;
}

async function call(name, data, token, expected = 'OK') {
  const response = await jsonPost(`${functionsBase}/${name}`, { data }, token);
  const body = await response.json();
  const status = body.error?.status ?? 'OK';
  if (Array.isArray(expected)) {
    assert.ok(expected.includes(status), `${name}: ${JSON.stringify(body)}`);
    return { status, result: body.result };
  }
  assert.equal(status, expected, `${name}: ${JSON.stringify(body)}`);
  return body.result;
}

async function rest(path, token, method = 'GET', fields, status = 200) {
  const response = await fetch(`${firestoreBase}/${path}`, {
    method, headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    ...(fields ? { body: JSON.stringify({ fields }) } : {}),
  });
  const payload = await response.json();
  assert.equal(response.status, status, `${method} ${path}: ${JSON.stringify(payload)}`);
  return payload;
}

async function storageRead(path, token, status = 200) {
  const response = await fetch(`${storageBase}/${encodeURIComponent(path)}?alt=media`, {
    headers: token ? { authorization: `Firebase ${token}` } : {},
  });
  assert.equal(response.status, status, `Storage ${path}: ${await response.text()}`);
}

async function publishedBooks() {
  const response = await jsonPost(`${firestoreBase}:runQuery`, {
    structuredQuery: { from: [{ collectionId: 'books' }], where: { fieldFilter: {
      field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'published' },
    } } },
  });
  assert.equal(response.status, 200);
  return (await response.json()).filter((entry) => entry.document).map((entry) => entry.document);
}

test('Firebase emulators enforce role changes, publishing, checkout, entitlements and deletion', async (t) => {
  const tag = randomUUID().replaceAll('-', '');
  const bookId = `fixture-${tag}`;
  const genre = `Fixture Genre ${tag}`;
  const genreId = `fixture-genre-${tag}`;
  const renamedGenre = `Renamed Fixture ${tag}`;
  const password = `Fixture!${randomUUID()}`;
  const [applicant, buyer, other] = await Promise.all(['applicant', 'buyer', 'other'].map((role) => identity('signUp', { email: `${role}-${tag}@example.test`, password })));
  const userIds = [applicant.localId, buyer.localId, other.localId];
  const orderIds = [];
  const originalConfig = await config.get();
  assert.equal(originalConfig.get('allowDemoPurchases'), true, 'Run npm run seed before the integration test.');
  let adminUid = originalConfig.get('adminUid');
  const fixtureAdmin = !adminUid;
  if (fixtureAdmin) {
    adminUid = (await auth.createUser({ email: `admin-${tag}@example.test`, password })).uid;
    await auth.setCustomUserClaims(adminUid, { storeRole: 'admin' });
    await config.update({ adminUid });
    await db.doc(`access/${adminUid}`).set({ role: 'admin', suspended: false });
  }
  t.after(async () => {
    try {
      if (fixtureAdmin) {
        await config.update({ adminUid: FieldValue.delete() });
        await db.doc(`access/${adminUid}`).delete();
        await auth.deleteUser(adminUid);
      }
      for (const uid of userIds) {
        const deleteAuth = auth.deleteUser(uid).catch((error) => {
          if (error.code !== 'auth/user-not-found') throw error;
        });
        await Promise.all([
          db.recursiveDelete(db.doc(`users/${uid}`)), db.doc(`access/${uid}`).delete(),
          db.doc(`staffApplications/${uid}`).delete(), db.doc(`deletionJobs/${uid}`).delete(),
          deleteAuth,
        ]);
        for (const [collection, field] of [['checkoutKeys', 'uid'], ['audit', 'actorUid']]) {
          const records = await db.collection(collection).where(field, '==', uid).get();
          await Promise.all(records.docs.map((entry) => entry.ref.delete()));
        }
      }
      await Promise.all([
        ...orderIds.map((orderId) => db.doc(`orders/${orderId}`).delete()),
        db.doc(`books/${bookId}`).delete(), db.doc(`inventory/${bookId}`).delete(), db.doc(`editions/${bookId}`).delete(),
        db.doc(`categories/${genreId}`).delete(), db.doc(`categoryNames/${genreId}`).delete(),
        db.doc(`categoryNames/renamed-fixture-${tag}`).delete(),
        bucket.deleteFiles({ prefix: `protectedBooks/${bookId}/` }),
        bucket.deleteFiles({ prefix: `staging/${applicant.localId}/${bookId}/` }),
      ]);
    } finally {
      await deleteApp(app);
    }
  });

  const adminCustom = await auth.createCustomToken(adminUid);
  const admin = (await identity('signInWithCustomToken', { token: adminCustom })).idToken;
  const buyerToken = buyer.idToken;
  const otherToken = other.idToken;
  const oldStaffToken = applicant.idToken;
  const body = {
    bookId, title: `Fixture mystery ${tag}`, alias: 'পরীক্ষার গল্প', author: 'QA Author', language: 'Bangla',
    description: 'A family mystery for the acceptance test.', genres: ['Mystery', genre], rights: 'Original test text.',
    printPrice: 20000, ebookPrice: 5000, printStock: 1, publish: true,
  };

  await t.test('guest can query only published titles and read the published cover', async () => {
    assert.ok((await publishedBooks()).some((book) => book.name.endsWith('/monsoon')));
    await rest('books/platform-seven', null, 'GET', null, 403);
    await rest('books', null, 'GET', null, 403);
    await storageRead('covers/monsoon/seed.png', null);
  });

  let approvedStaff;
  await t.test('a customer cannot self-assign staff powers and approval gates catalogue publishing', async () => {
    await rest(`users/${applicant.localId}`, oldStaffToken, 'PATCH', { displayName: { stringValue: 'Fixture applicant' } });
    await rest(`users/${applicant.localId}`, buyerToken, 'GET', null, 403);
    await rest(`access/${applicant.localId}`, oldStaffToken, 'PATCH', { role: { stringValue: 'admin' } }, 403);
    await call('saveBook', body, oldStaffToken, 'PERMISSION_DENIED');
    assert.equal((await call('applyStaff', { motivation: 'Run the fixture catalogue.' }, oldStaffToken)).status, 'pending');
    await call('setStaffStatus', { uid: applicant.localId, status: 'approved' }, buyerToken, 'PERMISSION_DENIED');
    await call('setStaffStatus', { uid: applicant.localId, status: 'approved' }, admin);
    await call('saveBook', body, oldStaffToken, 'PERMISSION_DENIED');
    approvedStaff = (await identity('signInWithPassword', { email: applicant.email, password })).idToken;
    await call('adminSummary', {}, approvedStaff, 'PERMISSION_DENIED');
    assert.ok((await call('adminSummary', {}, admin)).books >= 4);
  });

  let protectedPath;
  await t.test('approved staff publishes a draft with staged bytes and public queries see it immediately', async () => {
    const staged = `staging/${applicant.localId}/${bookId}/chapter.txt`;
    await bucket.file(staged).save(Buffer.from('Opening\n\nএকটি গল্প।'), { resumable: false, metadata: { contentType: 'text/plain' } });
    await call('saveBook', { ...body, publish: false, ebookUpload: staged }, approvedStaff);
    await rest(`books/${bookId}`, null, 'GET', null, 403);
    await call('setBookStatus', { bookId, status: 'published' }, approvedStaff);
    const published = (await publishedBooks()).find((entry) => entry.name.endsWith(`/${bookId}`));
    assert.equal(published.fields.alias.stringValue, body.alias);
    assert.equal(published.fields.title.stringValue, body.title);
    assert.equal(published.fields.hasEbook.booleanValue, true);
    assert.equal(published.fields.path, undefined);
    await call('saveCategory', { id: genreId, name: renamedGenre }, approvedStaff);
    const renamed = await rest(`books/${bookId}`);
    assert.deepEqual(renamed.fields.genres.arrayValue.values.map((value) => value.stringValue), ['Mystery', renamedGenre]);
    await call('saveBook', { ...body, expectedPrintStock: 1 }, approvedStaff);
    assert.equal((await db.doc(`books/${bookId}`).get()).get('categoryIds')[1], genreId);
    // Excerpt permission starts off for a new file, follows the editor, and survives saves that omit it.
    const edition = () => db.doc(`editions/${bookId}`).get();
    assert.equal((await edition()).get('assistantAllowed'), false);
    await call('saveBook', { ...body, expectedPrintStock: 1, assistantAllowed: true, readingGuide: 'A daughter and a ferry.' }, approvedStaff);
    const guided = await db.doc(`books/${bookId}`).get();
    assert.equal(guided.get('assistantAllowed'), true);
    assert.equal(guided.get('readingGuide'), 'A daughter and a ferry.');
    await call('saveBook', { ...body, expectedPrintStock: 1 }, approvedStaff);
    assert.equal((await edition()).get('assistantAllowed'), true);
    assert.equal((await db.doc(`books/${bookId}`).get()).get('readingGuide'), 'A daughter and a ferry.');
    protectedPath = (await db.doc(`editions/${bookId}`).get()).get('path');
    await call('readEbook', { bookId }, otherToken, 'PERMISSION_DENIED');
    await storageRead(protectedPath, null, 403);
  });

  await t.test('print checkout validates server stock, charges server prices and only restores stock once', async () => {
    await rest(`users/${buyer.localId}/cart/${bookId}`, buyerToken, 'PATCH', { quantity: { integerValue: '1' } });
    const request = {
      requestId: `print-${tag}`, name: 'Fictional person', phone: '+880 123 456', address: 'A fictional street in Dhaka',
      items: [{ bookId, quantity: 1, unitPrice: 1 }],
    };
    const placed = await call('checkoutPrint', request, buyerToken);
    orderIds.push(placed.orderId);
    assert.equal((await call('checkoutPrint', request, buyerToken)).orderId, placed.orderId);
    await call('checkoutPrint', { ...request, address: 'A different fictional street' }, buyerToken, 'ALREADY_EXISTS');
    await call('checkoutPrint', request, otherToken, 'FAILED_PRECONDITION');
    const orderPath = `orders/${placed.orderId}`;
    const order = await rest(orderPath, buyerToken);
    assert.equal(order.fields.total.integerValue, '26000');
    assert.equal((await db.doc(`users/${buyer.localId}/cart/${bookId}`).get()).exists, false);
    await rest(orderPath, otherToken, 'GET', null, 403);
    await call('setOrderStatus', { orderId: placed.orderId, status: 'confirmed' }, otherToken, 'PERMISSION_DENIED');
    await call('setOrderStatus', { orderId: placed.orderId, status: 'cancelled' }, approvedStaff);
    await call('setOrderStatus', { orderId: placed.orderId, status: 'cancelled' }, approvedStaff);
    assert.equal((await db.doc(`inventory/${bookId}`).get()).get('stock'), 1);
    assert.equal((await db.doc(orderPath).get()).get('paymentStatus'), 'due');

    // bKash and SSLCommerz are simulated: paid with a demo reference, refunded on cancel.
    await call('checkoutPrint', { ...request, requestId: `card-${tag}`, paymentMethod: 'card' }, buyerToken, 'INVALID_ARGUMENT');
    const paid = await call('checkoutPrint', { ...request, requestId: `bkash-${tag}`, paymentMethod: 'bkash' }, buyerToken);
    orderIds.push(paid.orderId);
    const paidOrder = await db.doc(`orders/${paid.orderId}`).get();
    assert.equal(paidOrder.get('payment'), 'bkash');
    assert.equal(paidOrder.get('paymentStatus'), 'paid');
    assert.match(paidOrder.get('paymentRef'), /^DEMO-[A-F0-9]{12}$/u);
    await call('cancelPrintOrder', { orderId: paid.orderId }, buyerToken);
    assert.equal((await db.doc(`orders/${paid.orderId}`).get()).get('paymentStatus'), 'refunded');
    assert.equal((await db.doc(`inventory/${bookId}`).get()).get('stock'), 1);

    // A customer with three orders still waiting cannot reserve more stock.
    const waiting = [1, 2, 3].map(() => db.collection('orders').doc());
    await Promise.all(waiting.map((ref) => ref.set({ uid: buyer.localId, kind: 'print', status: 'pending', items: [], createdAt: new Date() })));
    await call('checkoutPrint', { ...request, requestId: `capped-${tag}` }, buyerToken, 'RESOURCE_EXHAUSTED');
    await Promise.all(waiting.map((ref) => ref.delete()));
  });

  await t.test('two concurrent buyers cannot both reserve the final print copy', async () => {
    const request = {
      requestId: `concurrent-${tag}`, name: 'Fixture buyer', phone: '+880 123 456', address: 'A fictional delivery address',
      items: [{ bookId, quantity: 1 }],
    };
    const results = await Promise.all([buyerToken, otherToken].map((token) => call('checkoutPrint', request, token, ['OK', 'FAILED_PRECONDITION'])));
    assert.deepEqual(results.map((result) => result.status).sort(), ['FAILED_PRECONDITION', 'OK']);
    const { orderId } = results.find((result) => result.status === 'OK').result;
    orderIds.push(orderId);
    await call('setOrderStatus', { orderId, status: 'confirmed' }, approvedStaff);
    await call('setOrderStatus', { orderId, status: 'processing' }, approvedStaff);
    const statusChanges = await Promise.all(['shipped', 'cancelled'].map((status) => call('setOrderStatus', { orderId, status }, approvedStaff, ['OK', 'FAILED_PRECONDITION'])));
    assert.deepEqual(statusChanges.map((result) => result.status).sort(), ['FAILED_PRECONDITION', 'OK']);
    const replacementStock = statusChanges[1].status === 'OK' ? 1 : 0;
    assert.equal((await db.doc(`inventory/${bookId}`).get()).get('stock'), replacementStock);
  });

  await t.test('simulated purchase creates one private receipt and archiving preserves existing reading access', async () => {
    const payment = { bookId, requestId: `ebook-${tag}` };
    const purchased = await call('purchaseDemoEbook', payment, buyerToken);
    orderIds.push(purchased.orderId);
    assert.equal((await call('purchaseDemoEbook', payment, buyerToken)).orderId, purchased.orderId);
    assert.equal((await call('purchaseDemoEbook', { ...payment, requestId: `retry-${tag}` }, buyerToken)).orderId, purchased.orderId);
    const libraryPath = `users/${buyer.localId}/library/${bookId}`;
    const library = await rest(libraryPath, buyerToken);
    assert.equal(library.fields.bookId.stringValue, bookId);
    await rest(libraryPath, otherToken, 'GET', null, 403);
    await rest(`users/${other.localId}/library/${bookId}`, otherToken, 'PATCH', { bookId: { stringValue: bookId } }, 403);
    await storageRead(protectedPath, buyerToken, 403);
    await call('setBookStatus', { bookId, status: 'archived' }, approvedStaff);
    await rest(`books/${bookId}`, null, 'GET', null, 403);
    const opened = await call('readEbook', { bookId }, buyerToken);
    assert.equal(opened.text, 'Opening\n\nএকটি গল্প।');
    assert.equal(opened.assistantAllowed, true);
    // Turning excerpts off after purchase applies to existing readers of that edition.
    await call('saveBook', { ...body, publish: false, expectedPrintStock: (await db.doc(`inventory/${bookId}`).get()).get('stock'),
      printStock: (await db.doc(`inventory/${bookId}`).get()).get('stock'), assistantAllowed: false }, approvedStaff);
    assert.equal((await call('readEbook', { bookId }, buyerToken)).assistantAllowed, false);
    await rest(`users/${buyer.localId}/progress/${bookId}`, buyerToken, 'PATCH', { anchor: { integerValue: '1' } });
    await rest(`users/${other.localId}/progress/${bookId}`, otherToken, 'PATCH', { anchor: { integerValue: '1' } }, 403);
  });

  await t.test('suspension invalidates staff actions even with a previously approved token', async () => {
    await call('setStaffStatus', { uid: applicant.localId, status: 'suspended' }, admin);
    await call('setBookStatus', { bookId, status: 'published' }, approvedStaff, 'PERMISSION_DENIED');
    await rest(`books/${bookId}`, approvedStaff, 'GET', null, 403);
    await call('setStaffStatus', { uid: applicant.localId, status: 'revoked' }, admin);
    await call('setBookStatus', { bookId, status: 'published' }, approvedStaff, 'PERMISSION_DENIED');
  });

  await t.test('account deletion removes private data and anonymizes retained receipts', async () => {
    await call('deleteAccount', {}, buyerToken);
    await assert.rejects(auth.getUser(buyer.localId), { code: 'auth/user-not-found' });
    assert.equal((await db.doc(`users/${buyer.localId}/library/${bookId}`).get()).exists, false);
    assert.equal((await db.doc(`orders/${orderIds[0]}`).get()).get('deliveryAddress'), undefined);
  });
});
