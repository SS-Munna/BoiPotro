const assert = require('node:assert/strict');
const test = require('node:test');
const { api, authApi, projectPath, key, put, get, commit, expectHttp, signup } =
  require('./hosted-fixtures');

async function ownerLogin(t) {
  const current = await get('owner', 'config/store');
  const config = current.ok ? (await current.json()).fields : {};
  if (config?.adminUid) {
    assert.ok(process.env.QA_ADMIN_EMAIL && process.env.QA_ADMIN_PASSWORD,
      'This emulator has an owner. Set its QA_ADMIN_EMAIL and QA_ADMIN_PASSWORD.');
    const response = await fetch(authApi + '/accounts:signInWithPassword?key=demo', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email: process.env.QA_ADMIN_EMAIL,
        password: process.env.QA_ADMIN_PASSWORD, returnSecureToken: true }),
    });
    assert.equal(response.status, 200);
    const user = await response.json();
    assert.equal(user.localId, config.adminUid.stringValue);
    return user;
  }
  const user = await signup();
  await expectHttp(commit('owner', [
    put('config/store', { adminUid: user.localId }, { merge: true }),
    put('access/' + user.localId, { role: 'admin', suspended: false }),
  ]), 200);
  t.after(async () => {
    await expectHttp(commit('owner', [
      { update: { name: projectPath + '/config/store', fields: {} }, updateMask: { fieldPaths: ['adminUid'] } },
      { delete: projectPath + '/access/' + user.localId },
    ]), 200);
  });
  return user;
}

test('online administrator, application review and catalogue permissions follow the Firebase UID', async t => {
  const owner = await ownerLogin(t);
  const [reader, other] = await Promise.all([signup(), signup()]);
  const role = 'access/' + reader.localId;
  const application = 'staffApplications/' + reader.localId;
  const uid = reader.localId;
  const bookId = key(), book = 'books/' + bookId;
  const version = key(), file = 'bookFiles/' + bookId + '/versions/' + version;
  const coverId = key(), cover = 'catalogueCovers/' + coverId;
  const token = reader.idToken;
  const change = (value, level, suspended) => [
    put(application, { status: value, reviewedBy: owner.localId }, { merge: true, timestamps: ['updatedAt'] }),
    put(role, { role: level, suspended }, { timestamps: ['updatedAt'] }),
  ];
  const pending = () => put(application, {
    uid, email: reader.email, displayName: 'Admin', motivation: 'Test catalogue publishing.', status: 'pending',
  }, { timestamps: ['submittedAt','updatedAt'] });
  const details = { title: 'Permissions fixture', author: 'QA', rights: 'Original',
    description: 'A catalogue test.', language: 'Bangla', genres: ['Mystery'],
    printPrice: 12000, printStock: 5, ebookPrice: 1000, digitalVersion: version, status: 'published' };
  const publish = () => put(book, details, { timestamps: ['createdAt','updatedAt','publishedAt'] });

  await expectHttp(commit(token, [put('users/' + uid, { displayName: 'Admin' })]), 200);
  await expectHttp(commit(token, [put(role, { role: 'admin', suspended: false })]), 403);
  await expectHttp(commit(token, [put('config/store', { adminUid: uid })]), 403);
  await expectHttp(commit(token, [publish()]), 403);
  await expectHttp(commit(token, [pending()]), 200);
  await expectHttp(get(other.idToken, application), 403);
  await expectHttp(get(owner.idToken, application), 200);
  await expectHttp(commit(token, change('approved', 'staff', false)), 403);
  await expectHttp(commit(owner.idToken, [change('approved','staff',false)[0]]), 403);
  await expectHttp(commit(owner.idToken, change('approved','staff',false)), 200);

  // Publication and the immutable, private digital file commit together.
  await expectHttp(commit(token, [publish()]), 403);
  await expectHttp(commit(token, [publish(), put(file, { text: 'A private edition.', assistantAllowed: false }),
    { update: { name: projectPath + '/' + cover,
      fields: { bookId: { stringValue: bookId }, bytes: { bytesValue: 'AA==' } } } }]), 200);
  assert.equal((await fetch(api + '/' + book)).status, 200);
  assert.equal((await fetch(api + '/' + cover)).status, 200);
  await expectHttp(get(other.idToken, file), 403);
  await expectHttp(commit(token, [put(file, { text: 'Replace a purchased edition', assistantAllowed: true })]), 403);
  // Staff can switch excerpt sharing without touching the edition text. Customers cannot.
  await expectHttp(commit(other.idToken, [put(file, { assistantAllowed: true }, { merge: true })]), 403);
  await expectHttp(commit(token, [put(file, { assistantAllowed: 'yes' }, { merge: true })]), 403);
  await expectHttp(commit(token, [put(file, { assistantAllowed: true }, { merge: true })]), 200);
  await expectHttp(commit(token, [put(book, { readingGuide: 'x'.repeat(801) }, { merge: true, timestamps: ['updatedAt'] })]), 403);
  await expectHttp(commit(token, [put(book, { readingGuide: 'Nila, her mother and the river.' }, { merge: true, timestamps: ['updatedAt'] })]), 200);
  await expectHttp(commit(token, [put(book, { secretField: true }, { merge: true, timestamps: ['updatedAt'] })]), 403);

  // Staff can add a print-only catalogue listing and a new category.
  const sampleId = 'sample-' + key().slice(0, 8);
  await expectHttp(commit(token, [
    put('categories/' + Buffer.from('adventure').toString('base64url'), { name: 'Adventure', active: true },
      { timestamps: ['createdAt', 'updatedAt'] }),
  ]), 200);
  await expectHttp(commit(token, [put('books/' + sampleId, {
    title: 'Chander Pahar', alias: 'চাঁদের পাহাড়', author: 'Bibhutibhushan Bandyopadhyay', authorBio: '',
    description: 'A railway clerk sets out to find a diamond mine.', language: 'Bangla',
    genres: ['Children', 'Adventure'], rights: 'Catalogue listing for the university demo.',
    printPrice: 22000, ebookPrice: null, printStock: 25, status: 'published', hasEbook: false, readingGuide: '',
  }, { timestamps: ['createdAt', 'updatedAt', 'publishedAt'] })]), 200);

  // Staff order updates must write their audit entry in the same commit; nobody may edit the audit trail.
  const orderId = key();
  await expectHttp(commit('owner', [put('orders/' + orderId, { uid: other.localId, kind: 'print', payment: 'cash-on-delivery',
    paymentStatus: 'due', status: 'pending', items: [] })]), 200);
  const confirm = put('orders/' + orderId, { status: 'confirmed' }, { merge: true, timestamps: ['updatedAt'] });
  const entry = 'audit/order-' + orderId + '-confirmed';
  const auditEntry = (actorUid) => put(entry, { actorUid, action: 'order-status', target: orderId, from: 'pending', to: 'confirmed' },
    { timestamps: ['createdAt'] });
  await expectHttp(commit(token, [confirm]), 403);
  await expectHttp(commit(token, [confirm, auditEntry(owner.localId)]), 403);
  await expectHttp(commit(token, [confirm, auditEntry(uid)]), 200);
  await expectHttp(commit(token, [put(entry, { to: 'cancelled' }, { merge: true })]), 403);
  await expectHttp(commit(token, [{ delete: projectPath + '/' + entry }]), 403);
  await expectHttp(get(owner.idToken, entry), 200);
  await expectHttp(get(token, entry), 403);

  // A reader can file a deletion request for their own account only, and it locks them out.
  await expectHttp(commit(other.idToken, [put('deletionJobs/' + uid, { email: reader.email }, { timestamps: ['requestedAt'] })]), 403);
  await expectHttp(commit(token, [put('access/' + other.localId, { role: 'staff', suspended: false })]), 403);
  await expectHttp(commit(owner.idToken, change('suspended','staff',true)), 200);
  await expectHttp(commit(token, [put(book,{status:'archived'}, {merge:true,timestamps:['updatedAt']})]), 403);
  await expectHttp(commit(owner.idToken, change('approved','staff',false)), 200);
  await expectHttp(commit(token, [put(book,{status:'archived'}, {merge:true,timestamps:['updatedAt']})]), 200);
  await expectHttp(get(other.idToken, book), 403);
  await expectHttp(get(other.idToken, cover), 403);
  await expectHttp(commit(owner.idToken, change('revoked','customer',false)), 200);
  await expectHttp(commit(token, [publish()]), 403);

  await expectHttp(commit(other.idToken, [put('users/' + other.localId, { displayName: 'Leaving' })]), 200);
  await expectHttp(commit(other.idToken, [put('deletionJobs/' + other.localId, { email: 'someone@else.test' }, { timestamps: ['requestedAt'] })]), 403);
  await expectHttp(commit(other.idToken, [put('deletionJobs/' + other.localId, { email: other.email }, { timestamps: ['requestedAt'] })]), 200);
  await expectHttp(commit(other.idToken, [put('users/' + other.localId, { displayName: 'Still here' })]), 403);
  await expectHttp(get(owner.idToken, 'deletionJobs/' + other.localId), 200);
});

