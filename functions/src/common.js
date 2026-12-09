const { initializeApp, getApps } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { isDemoEnvironment } = require('./domain');

const demo = isDemoEnvironment();
const app = getApps()[0] ?? initializeApp(demo ? { projectId: 'demo-boipotro', storageBucket: 'demo-boipotro.appspot.com' } : undefined);
const db = getFirestore(app);
const auth = getAuth(app);
const bucket = () => getStorage(app).bucket();
const config = db.doc('config/store');
const stamp = () => FieldValue.serverTimestamp();

function callable(handler, options = {}) {
  return onCall({ region: 'us-central1', enforceAppCheck: !demo, maxInstances: 12, ...options }, async (request) => {
    if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to continue.');
    return handler(object(request.data), request.auth);
  });
}

function object(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new HttpsError('invalid-argument', 'Expected an object.');
  }
  return value;
}

function text(value, name, max, { optional = false, min = 1 } = {}) {
  if (optional && (value === undefined || value === null || value === '')) return '';
  if (typeof value !== 'string' || value.trim().length < min || value.trim().length > max || value.includes('\0')) {
    throw new HttpsError('invalid-argument', `${name} must have ${min}–${max} characters.`);
  }
  return value.trim();
}

function id(value, name = 'ID') {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/u.test(value)) {
    throw new HttpsError('invalid-argument', `Invalid ${name}.`);
  }
  return value;
}

function integer(value, name, low, high) {
  if (!Number.isSafeInteger(value) || value < low || value > high) {
    throw new HttpsError('invalid-argument', `${name} must be an integer from ${low} to ${high}.`);
  }
  return value;
}

function oneOf(value, name, allowed) {
  if (!allowed.includes(value)) throw new HttpsError('invalid-argument', `Invalid ${name}.`);
  return value;
}

function bool(value, name, fallback) {
  if (value === undefined && fallback !== undefined) return fallback;
  if (typeof value !== 'boolean') throw new HttpsError('invalid-argument', `${name} must be true or false.`);
  return value;
}

async function requireRole(actor, tx, required = 'customer') {
  const get = (ref) => tx ? tx.get(ref) : ref.get();
  const [access, deleting] = await Promise.all([
    get(db.doc(`access/${actor.uid}`)),
    get(db.doc(`deletionJobs/${actor.uid}`)),
  ]);
  if (deleting.exists || access.get('suspended') === true) {
    throw new HttpsError('permission-denied', 'This account is unavailable.');
  }
  let role = 'customer';
  if (access.get('role') === 'staff' && actor.token.storeRole === 'staff') role = 'staff';
  if (access.get('role') === 'admin' && actor.token.storeRole === 'admin' && (await get(config)).get('adminUid') === actor.uid) role = 'admin';
  if ((required === 'admin' && role !== 'admin') || (required === 'staff' && role === 'customer')) {
    throw new HttpsError('permission-denied', 'This action requires an authorised account.');
  }
  return role;
}

function audit(tx, actor, action, target, details = {}) {
  tx.create(db.collection('audit').doc(), { actorUid: actor.uid, action, target, ...details, createdAt: stamp() });
}

function requireRecent(actor) {
  const signedInAt = actor.token.auth_time;
  if (!Number.isInteger(signedInAt) || Math.abs(Date.now() / 1000 - signedInAt) > 300) {
    throw new HttpsError('failed-precondition', 'Re-enter your password to confirm this action.');
  }
}

module.exports = { db, auth, bucket, config, stamp, demo, callable, HttpsError, object, text, id, integer, oneOf, bool, requireRole, audit, requireRecent };
