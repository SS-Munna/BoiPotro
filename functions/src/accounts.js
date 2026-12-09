const { AggregateField, FieldValue } = require('firebase-admin/firestore');
const { db, auth, bucket, stamp, callable, HttpsError, text, id, oneOf, bool, requireRole, audit, requireRecent } = require('./common');
const { staffTransitions } = require('./domain');

const applyStaff = callable(async (data, actor) => {
  const motivation = text(data.motivation, 'Application details', 2000);
  const ref = db.doc(`staffApplications/${actor.uid}`);
  return db.runTransaction(async (tx) => {
    const role = await requireRole(actor, tx);
    if (role !== 'customer') throw new HttpsError('permission-denied', 'This account already has a store role.');
    const [application, profile] = await tx.getAll(ref, db.doc(`users/${actor.uid}`));
    const previous = application.get('status');
    if (previous === 'pending') return { status: 'pending' };
    if (previous && !['rejected', 'withdrawn'].includes(previous)) {
      throw new HttpsError('failed-precondition', 'This staff application cannot be reopened.');
    }
    tx.set(ref, {
      uid: actor.uid, displayName: profile.get('displayName') ?? actor.token.name ?? '', email: actor.token.email ?? '',
      motivation, status: 'pending', submittedAt: stamp(), updatedAt: stamp(),
    });
    audit(tx, actor, 'staff-apply', actor.uid, { status: 'pending' });
    return { status: 'pending' };
  });
});

const withdrawStaff = callable(async (_data, actor) => {
  const ref = db.doc(`staffApplications/${actor.uid}`);
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx);
    const application = await tx.get(ref);
    if (application.get('status') === 'withdrawn') return { status: 'withdrawn' };
    if (application.get('status') !== 'pending') throw new HttpsError('failed-precondition', 'Only a pending application can be withdrawn.');
    tx.update(ref, { status: 'withdrawn', updatedAt: stamp() });
    audit(tx, actor, 'staff-withdraw', actor.uid, { status: 'withdrawn' });
    return { status: 'withdrawn' };
  });
});

const setStaffStatus = callable(async (data, actor) => {
  const uid = id(data.uid, 'applicant ID');
  const status = oneOf(data.status, 'application status', ['approved', 'rejected', 'suspended', 'revoked']);
  if (uid === actor.uid) throw new HttpsError('permission-denied', 'The main administrator cannot change their own role.');
  const ref = db.doc(`staffApplications/${uid}`);
  const acl = db.doc(`access/${uid}`);
  const result = await db.runTransaction(async (tx) => {
    await requireRole(actor, tx, 'admin');
    const [application, access, deleting] = await tx.getAll(ref, acl, db.doc(`deletionJobs/${uid}`));
    const previous = application.get('status');
    if (!previous || deleting.exists) throw new HttpsError('not-found', 'Application was not found.');
    if (access.get('role') === 'admin') throw new HttpsError('permission-denied', 'The main administrator role is protected.');
    if (previous === status) return { uid, status };
    if (!staffTransitions[previous]?.includes(status)) throw new HttpsError('failed-precondition', 'That application status change is unavailable.');
    if (status === 'approved' && previous === 'pending' && access.get('suspended') === true) {
      throw new HttpsError('failed-precondition', 'Restore this customer account before approving it.');
    }
    tx.update(ref, { status, updatedAt: stamp(), reviewedBy: actor.uid });
    if (status !== 'rejected') tx.set(acl, { role: ['approved', 'suspended'].includes(status) ? 'staff' : 'customer', suspended: status === 'suspended', updatedAt: stamp() });
    audit(tx, actor, 'staff-status', uid, { from: previous, status });
    return { uid, status };
  });
  if (status === 'approved') {
    const user = await auth.getUser(uid);
    // The claim stays issued on suspension and revocation. The live access document can withdraw it immediately.
    if (user.customClaims?.storeRole !== 'staff') await auth.setCustomUserClaims(uid, { ...user.customClaims, storeRole: 'staff' });
  }
  return result;
});

const setCustomerSuspended = callable(async (data, actor) => {
  const uid = id(data.uid, 'customer ID');
  const suspended = bool(data.suspended, 'Suspended');
  await requireRole(actor, null, 'admin');
  try {
    await auth.getUser(uid);
  } catch (error) {
    if (error.code === 'auth/user-not-found') throw new HttpsError('not-found', 'Customer was not found.');
    throw error;
  }
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx, 'admin');
    const ref = db.doc(`access/${uid}`);
    const [access, deleting] = await tx.getAll(ref, db.doc(`deletionJobs/${uid}`));
    if (deleting.exists) throw new HttpsError('not-found', 'Customer was not found.');
    if (['admin', 'staff'].includes(access.get('role'))) throw new HttpsError('failed-precondition', 'Use staff management for this account.');
    tx.set(ref, { role: 'customer', suspended, updatedAt: stamp() });
    audit(tx, actor, 'customer-status', uid, { suspended });
    return { uid, suspended };
  });
});

const adminCustomers = callable(async (data, actor) => {
  await requireRole(actor, null, 'admin');
  const pageToken = text(data.pageToken, 'Page reference', 4096, { optional: true });
  const result = await auth.listUsers(50, pageToken || undefined);
  if (!result.users.length) return { customers: [] };
  const refs = result.users.flatMap(({ uid }) => [db.doc(`users/${uid}`), db.doc(`access/${uid}`)]);
  const docs = await db.getAll(...refs);
  return {
    customers: result.users.map((user, index) => ({
      uid: user.uid, email: user.email ?? '', displayName: docs[index * 2].get('displayName') ?? user.displayName ?? '',
      role: docs[index * 2 + 1].get('role') ?? 'customer', suspended: docs[index * 2 + 1].get('suspended') === true,
    })),
    ...(result.pageToken ? { nextPageToken: result.pageToken } : {}),
  };
});

const adminSummary = callable(async (_data, actor) => {
  await requireRole(actor, null, 'admin');
  const count = (query) => query.count().get().then((snapshot) => snapshot.data().count);
  const [books, profiles, privileged, orders, pendingApplications, inventory, delivered] = await Promise.all([
    count(db.collection('books')),
    count(db.collection('users')),
    db.collection('access').where('role', 'in', ['admin', 'staff']).get(),
    count(db.collection('orders')),
    count(db.collection('staffApplications').where('status', '==', 'pending')),
    db.collection('inventory').aggregate({ stock: AggregateField.sum('stock') }).get(),
    db.collection('orders').where('status', '==', 'delivered').aggregate({ sales: AggregateField.sum('subtotal') }).get(),
  ]);
  const snapshots = privileged.empty ? [] : await db.getAll(...privileged.docs.map((doc) => db.doc(`users/${doc.id}`)));
  return {
    books, customers: profiles - snapshots.filter((doc) => doc.exists).length, orders, pendingApplications,
    physicalStock: inventory.data().stock ?? 0, sales: delivered.data().sales ?? 0,
  };
});

const submitReport = callable(async (data, actor) => {
  const reason = text(data.reason, 'Report reason', 500);
  const reportText = text(data.text, 'Report context', 1500, { optional: true });
  const bookId = data.bookId ? id(data.bookId, 'book ID') : null;
  const report = db.collection('reports').doc();
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx);
    // One report per second per account, without retaining old prompts in a throttle record.
    const throttle = db.doc(`reportThrottle/${actor.uid}`);
    const old = await tx.get(throttle);
    if (old.exists && Date.now() - old.get('updatedAt').toMillis() < 1000) throw new HttpsError('resource-exhausted', 'Wait a moment before sending another report.');
    tx.set(throttle, { updatedAt: stamp() });
    tx.create(report, { uid: actor.uid, reason, text: reportText, bookId, status: 'open', createdAt: stamp() });
    return { reportId: report.id };
  });
});

const resolveReport = callable(async (data, actor) => {
  const reportId = id(data.reportId, 'report ID');
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx, 'admin');
    const ref = db.doc(`reports/${reportId}`);
    const report = await tx.get(ref);
    if (!report.exists) throw new HttpsError('not-found', 'Report was not found.');
    if (report.get('status') !== 'resolved') {
      tx.update(ref, { status: 'resolved', resolvedAt: stamp() });
      audit(tx, actor, 'report-resolve', reportId, { status: 'resolved' });
    }
    return { reportId, status: 'resolved' };
  });
});

async function deleteQuery(query, patch) {
  for (;;) {
    const result = await query.limit(300).get();
    if (result.empty) return;
    const batch = db.batch();
    for (const doc of result.docs) {
      if (patch) batch.update(doc.ref, patch);
      else batch.delete(doc.ref);
    }
    await batch.commit();
  }
}

const deleteAccount = callable(async (_data, actor) => {
  requireRecent(actor);
  const { uid } = actor;
  const job = db.doc(`deletionJobs/${uid}`);
  await db.runTransaction(async (tx) => {
    const [store, existing] = await tx.getAll(db.doc('config/store'), job);
    if (store.get('adminUid') === uid) throw new HttpsError('failed-precondition', 'Transfer ownership before deleting the administrator account.');
    if (!existing.exists) tx.create(job, { requestedAt: stamp() });
  });
  await deleteQuery(db.collection('orders').where('uid', '==', uid), { uid: FieldValue.delete(), deliveryAddress: FieldValue.delete(), anonymizedAt: stamp() });
  await Promise.all([
    db.recursiveDelete(db.doc(`users/${uid}`)),
    db.doc(`access/${uid}`).delete(),
    db.doc(`staffApplications/${uid}`).delete(),
    db.doc(`reportThrottle/${uid}`).delete(),
    deleteQuery(db.collection('reports').where('uid', '==', uid)),
    deleteQuery(db.collection('checkoutKeys').where('uid', '==', uid)),
    bucket().deleteFiles({ prefix: `staging/${uid}/` }),
  ]);
  await job.set({ finishedAt: stamp() }, { merge: true });
  try {
    await auth.revokeRefreshTokens(uid);
    await auth.deleteUser(uid);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }
  return { deleted: true };
}, { timeoutSeconds: 120 });

module.exports = { applyStaff, withdrawStaff, setStaffStatus, setCustomerSuspended, adminCustomers, adminSummary, submitReport, resolveReport, deleteAccount };
