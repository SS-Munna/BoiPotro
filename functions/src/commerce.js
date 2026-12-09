const { randomBytes } = require('node:crypto');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { db, bucket, config, demo, stamp, callable, HttpsError, text, id, integer, object, oneOf, requireRole, audit } = require('./common');
const { hash, orderTransitions, utf8Book } = require('./domain');

function checkoutKey(actor, kind, requestId) {
  return db.doc(`checkoutKeys/${hash(`${actor.uid}/${kind}/${requestId}`)}`);
}

function replayKey(snapshot, fingerprint) {
  if (!snapshot.exists) return null;
  if (snapshot.get('fingerprint') !== fingerprint) {
    throw new HttpsError('already-exists', 'This checkout reference belongs to an earlier request.');
  }
  return { orderId: snapshot.get('orderId') };
}

function checkoutItems(value) {
  if (!Array.isArray(value) || value.length < 1 || value.length > 20) {
    throw new HttpsError('invalid-argument', 'Add between 1 and 20 different books to the cart.');
  }
  const items = value.map((line) => {
    const item = object(line);
    return { bookId: id(item.bookId, 'book ID'), quantity: integer(item.quantity, 'Quantity', 1, 20) };
  }).sort((a, b) => a.bookId.localeCompare(b.bookId));
  if (new Set(items.map((item) => item.bookId)).size !== items.length) throw new HttpsError('invalid-argument', 'Combine duplicate cart lines.');
  return items;
}


// bKash and SSLCommerz are simulated in this university demo. They are accepted
// only in the demo emulator project while the owner keeps allowDemoPurchases on.
const paymentMethods = ['cash-on-delivery', 'bkash', 'sslcommerz'];
const onlineMethods = ['bkash', 'sslcommerz'];
const maxOpenOrders = 3;
const pendingOrderLifetimeMs = 48 * 60 * 60 * 1000;

function paymentMethod(value, allowed = paymentMethods) {
  return oneOf(value ?? allowed[0], 'payment method', allowed);
}

function requireDemoPayments(store) {
  if (!demo || store.get('allowDemoPurchases') !== true) {
    throw new HttpsError('failed-precondition', 'Online payment is not available. Choose cash on delivery.');
  }
}

function demoPaymentRef() {
  return `DEMO-${randomBytes(6).toString('hex').toUpperCase()}`;
}

function paymentAfter(order, status) {
  const current = order.get('paymentStatus') ?? null;
  if (status === 'cancelled' && current === 'paid') return 'refunded';
  if (status === 'delivered' && order.get('payment') === 'cash-on-delivery' && current === 'due') return 'paid';
  return current;
}

const checkoutPrint = callable(async (data, actor) => {
  const requestId = id(data.requestId, 'checkout reference');
  const items = checkoutItems(data.items);
  const payment = paymentMethod(data.paymentMethod);
  const deliveryAddress = {
    name: text(data.name, 'Recipient name', 100),
    phone: text(data.phone, 'Phone number', 40, { min: 6 }).replace(/[০-৯]/gu, (digit) => String(digit.codePointAt(0) - 0x09e6)),
    address: text(data.address, 'Delivery address', 500, { min: 6 }),
  };
  if (!/^[+\d\s().-]+$/u.test(deliveryAddress.phone) || deliveryAddress.phone.replace(/\D/gu, '').length < 6) {
    throw new HttpsError('invalid-argument', 'Enter a valid phone number.');
  }
  const fingerprint = hash(JSON.stringify({ deliveryAddress, items, payment }));
  const keyRef = checkoutKey(actor, 'print', requestId);
  const orderRef = db.collection('orders').doc();
  const bookRefs = items.map(({ bookId }) => db.doc(`books/${bookId}`));
  const inventoryRefs = items.map(({ bookId }) => db.doc(`inventory/${bookId}`));
  const cartRefs = items.map(({ bookId }) => db.doc(`users/${actor.uid}/cart/${bookId}`));
  const openOrders = db.collection('orders').where('uid', '==', actor.uid).where('status', '==', 'pending').limit(maxOpenOrders);

  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx);
    const replay = replayKey(await tx.get(keyRef), fingerprint);
    if (replay) return replay;
    if ((await tx.get(openOrders)).size >= maxOpenOrders) {
      throw new HttpsError('resource-exhausted', `You have ${maxOpenOrders} orders waiting. Cancel one or wait for delivery before ordering again.`);
    }
    const [store, ...snapshots] = await tx.getAll(config, ...bookRefs, ...inventoryRefs, ...cartRefs);
    if (onlineMethods.includes(payment)) requireDemoPayments(store);
    const delivery = store.get('deliveryPoisha');
    if (!Number.isSafeInteger(delivery) || delivery < 0 || delivery > 10000000) {
      throw new HttpsError('failed-precondition', 'Print delivery is unavailable.');
    }
    const lines = items.map(({ bookId, quantity }, index) => {
      const book = snapshots[index];
      const inventory = snapshots[index + items.length];
      const cart = snapshots[index + items.length * 2];
      const unitPrice = book.get('printPrice');
      const stock = inventory.get('stock');
      if (book.get('status') !== 'published' || !Number.isSafeInteger(unitPrice) || unitPrice < 1) {
        throw new HttpsError('failed-precondition', 'A print edition in your cart is unavailable.');
      }
      if (!Number.isSafeInteger(stock) || stock < quantity) throw new HttpsError('failed-precondition', `${book.get('title')} has insufficient stock.`);
      tx.update(inventory.ref, { stock: stock - quantity, revision: (inventory.get('revision') ?? 0) + 1, updatedAt: stamp() });
      tx.update(book.ref, { printStock: stock - quantity });
      if (cart.get('quantity') === quantity) tx.delete(cart.ref);
      return { bookId, title: book.get('title'), quantity, unitPrice };
    });
    const subtotal = lines.reduce((total, line) => total + line.quantity * line.unitPrice, 0);
    const online = onlineMethods.includes(payment);
    tx.create(orderRef, {
      uid: actor.uid, kind: 'print', payment, paymentStatus: online ? 'paid' : 'due', ...(online ? { paymentRef: demoPaymentRef() } : {}),
      items: lines, subtotal, delivery, total: subtotal + delivery, deliveryAddress, status: 'pending', createdAt: stamp(), updatedAt: stamp(),
    });
    tx.create(keyRef, { uid: actor.uid, fingerprint, orderId: orderRef.id, createdAt: stamp() });
    audit(tx, actor, 'order-create', orderRef.id, { status: 'pending', payment });
    return { orderId: orderRef.id };
  });
});

const purchaseDemoEbook = callable(async (data, actor) => {
  if (!demo) throw new HttpsError('failed-precondition', 'Digital payment processing has not been configured.');
  const bookId = id(data.bookId, 'book ID');
  const payment = paymentMethod(data.paymentMethod, onlineMethods);
  const keyRef = checkoutKey(actor, 'ebook', id(data.requestId, 'checkout reference'));
  const bookRef = db.doc(`books/${bookId}`);
  const editionRef = db.doc(`editions/${bookId}`);
  const libraryRef = db.doc(`users/${actor.uid}/library/${bookId}`);
  const orderRef = db.collection('orders').doc();
  const fingerprint = hash(bookId);
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx);
    const [store, key, book, edition, library] = await tx.getAll(config, keyRef, bookRef, editionRef, libraryRef);
    requireDemoPayments(store);
    const replay = replayKey(key, fingerprint);
    if (replay) return replay;
    if (library.exists) {
      const orderId = library.get('orderId');
      tx.create(keyRef, { uid: actor.uid, fingerprint, orderId, createdAt: stamp() });
      return { orderId };
    }
    const unitPrice = book.get('ebookPrice');
    if (book.get('status') !== 'published' || !Number.isSafeInteger(unitPrice) || unitPrice < 1 || !edition.get('path')) {
      throw new HttpsError('failed-precondition', 'This digital edition is unavailable.');
    }
    const title = book.get('title');
    const version = edition.get('version');
    tx.create(orderRef, {
      uid: actor.uid, kind: 'ebook', payment, paymentStatus: 'paid', paymentRef: demoPaymentRef(),
      items: [{ bookId, title, quantity: 1, unitPrice, version }],
      subtotal: unitPrice, delivery: 0, total: unitPrice, status: 'delivered', createdAt: stamp(), updatedAt: stamp(),
    });
    tx.create(libraryRef, {
      bookId, title, author: book.get('author'), coverPath: book.get('coverPath') ?? null, orderId: orderRef.id,
      language: book.get('language'), genres: book.get('genres'), description: book.get('description'),
      version, assistantAllowed: edition.get('assistantAllowed') === true, purchasedAt: stamp(),
    });
    tx.create(keyRef, { uid: actor.uid, fingerprint, orderId: orderRef.id, createdAt: stamp() });
    audit(tx, actor, 'ebook-demo-purchase', orderRef.id, { bookId, version, payment });
    return { orderId: orderRef.id };
  });
});

const readEbook = callable(async (data, actor) => {
  const bookId = id(data.bookId, 'book ID');
  await requireRole(actor);
  const [library, edition] = await db.getAll(db.doc(`users/${actor.uid}/library/${bookId}`), db.doc(`editions/${bookId}`));
  if (!library.exists) throw new HttpsError('permission-denied', 'Purchase this e-book to read it.');
  const version = id(library.get('version'), 'content version');
  // Staff can change the excerpt permission after purchase. The current edition's
  // setting applies to readers of that version; older versions keep the purchase-time value.
  const assistantAllowed = edition.get('version') === version
    ? edition.get('assistantAllowed') === true
    : library.get('assistantAllowed') === true;
  const file = bucket().file(`protectedBooks/${bookId}/${version}.txt`);
  try {
    const [bytes] = await file.download();
    return { text: utf8Book(bytes), version, assistantAllowed };
  } catch (error) {
    if (error.code === 404) throw new HttpsError('not-found', 'This edition is temporarily unavailable.');
    throw error;
  }
});

// Applies a status change inside a transaction. Cancellation returns stock once.
async function applyOrderStatus(tx, actor, orderRef, order, status) {
  const previous = order.get('status');
  if (status === 'cancelled') {
    const lines = order.get('items');
    const refs = lines.flatMap(({ bookId }) => [db.doc(`books/${bookId}`), db.doc(`inventory/${bookId}`)]);
    const snapshots = await tx.getAll(...refs);
    for (const [index, line] of lines.entries()) {
      const book = snapshots[index * 2];
      const inventory = snapshots[index * 2 + 1];
      if (!book.exists) continue;
      const stock = (inventory.get('stock') ?? book.get('printStock') ?? 0) + line.quantity;
      tx.set(inventory.ref, { stock, revision: (inventory.get('revision') ?? 0) + 1, updatedAt: stamp() }, { merge: true });
      tx.update(book.ref, { printStock: stock });
    }
  }
  const paymentStatus = paymentAfter(order, status);
  tx.update(orderRef, {
    status, updatedAt: stamp(),
    ...(paymentStatus !== (order.get('paymentStatus') ?? null) ? { paymentStatus } : {}),
  });
  audit(tx, actor, 'order-status', orderRef.id, { from: previous, status, ...(paymentStatus ? { paymentStatus } : {}) });
}

async function changeOrderStatus(data, actor, byCustomer) {
  const orderId = id(data.orderId, 'order ID');
  const status = byCustomer ? 'cancelled' : oneOf(data.status, 'order status', Object.keys(orderTransitions));
  const orderRef = db.doc(`orders/${orderId}`);
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx, byCustomer ? 'customer' : 'staff');
    const order = await tx.get(orderRef);
    if (!order.exists || (byCustomer && order.get('uid') !== actor.uid)) throw new HttpsError('not-found', 'Order was not found.');
    if (order.get('kind') !== 'print') throw new HttpsError('failed-precondition', 'Only print orders can be updated here.');
    const previous = order.get('status');
    if (previous === status) return { orderId, status };
    if (!orderTransitions[previous]?.includes(status) || (byCustomer && previous !== 'pending')) {
      throw new HttpsError('failed-precondition', 'That order status change is no longer available.');
    }
    await applyOrderStatus(tx, actor, orderRef, order, status);
    return { orderId, status };
  });
}

const setOrderStatus = callable((data, actor) => changeOrderStatus(data, actor, false));
const cancelPrintOrder = callable((data, actor) => changeOrderStatus(data, actor, true));

// Unconfirmed orders older than 48 hours release their stock automatically.
async function expireStaleOrders(now = Date.now()) {
  const cutoff = new Date(now - pendingOrderLifetimeMs);
  const stale = await db.collection('orders').where('status', '==', 'pending').where('createdAt', '<', cutoff).limit(200).get();
  const system = { uid: 'system:order-expiry' };
  let expired = 0;
  for (const doc of stale.docs) {
    await db.runTransaction(async (tx) => {
      const order = await tx.get(doc.ref);
      if (order.get('status') !== 'pending' || order.get('kind') !== 'print') return;
      await applyOrderStatus(tx, system, doc.ref, order, 'cancelled');
      expired += 1;
    });
  }
  return expired;
}

const expirePendingOrders = onSchedule({ schedule: 'every 60 minutes', region: 'us-central1', maxInstances: 1 }, () => expireStaleOrders());

module.exports = { checkoutPrint, purchaseDemoEbook, readEbook, setOrderStatus, cancelPrintOrder, expirePendingOrders, expireStaleOrders };
