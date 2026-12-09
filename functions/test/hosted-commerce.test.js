const test = require('node:test');
const { api, projectPath, key, put, get, commit, expectHttp, signup } = require('./hosted-fixtures');

test('hosted print checkout, stock reservation, privacy and cancellation', async () => {
  const [buyer, other] = await Promise.all([signup(), signup()]);
  const ids = [key(), key(), key()];
  const items = ids.map(bookId => ({ bookId, title: 'Rain', unitPrice: 20000, quantity: 2 }));
  const cart = id => `users/${buyer.localId}/cart/${id}`;
  await expectHttp(commit('owner', ids.map(id =>
    put(`books/${id}`, { title: 'Rain', status: 'published', printPrice: 20000, printStock: 5 }))), 200);
  await expectHttp(commit(buyer.idToken, ids.map(id => put(cart(id), { quantity: 2 }))), 200);

  const id = key(), order = `orders/${id}`;
  const receipt = {
    uid: buyer.localId, kind: 'print', payment: 'cash-on-delivery',
    items, deliveryAddress: { name: 'QA', phone: '01712345678', address: 'University test road' },
    subtotal: 120000, delivery: 6000, total: 126000, status: 'pending',
  };
  const createReceipt = (changes = {}) => put(order, { ...receipt, ...changes },
    { timestamps: ['createdAt', 'updatedAt'] });
  const stocks = (count, orderId = id) => ids.map((bookId, stockIndex) =>
    put(`books/${bookId}`, { printStock: count, stockIndex, stockOrder: orderId }, { merge: true }));
  const removeCart = ids.map(bookId => ({ delete: `${projectPath}/${cart(bookId)}` }));
  const throttle = (user, orderId) => put(`orderThrottle/${user.localId}`, { orderId }, { timestamps: ['updatedAt'] });

  await expectHttp(get(buyer.idToken, order), 404);
  await expectHttp(commit(buyer.idToken, [createReceipt()]), 403);
  await expectHttp(commit(buyer.idToken, [createReceipt({ total: 1 }), ...stocks(3)]), 403);
  await expectHttp(commit(buyer.idToken, [createReceipt(), ...stocks(4)]), 403);
  // Every order must claim the one-per-minute order slot in the same commit.
  await expectHttp(commit(buyer.idToken, [createReceipt(), ...stocks(3), ...removeCart]), 403);
  await expectHttp(commit(buyer.idToken, [createReceipt({ paymentStatus: 'paid' }), ...stocks(3), ...removeCart, throttle(buyer, id)]), 403);
  await expectHttp(commit(buyer.idToken, [createReceipt(), ...stocks(3), ...removeCart, throttle(buyer, id)]), 200);
  await expectHttp(get(buyer.idToken, order), 200);
  await expectHttp(get(buyer.idToken, cart(ids[0])), 404);
  await expectHttp(get(other.idToken, order), 403);
  await expectHttp(commit(buyer.idToken, stocks(1)), 403);
  const secondOrder = key();
  await expectHttp(commit(other.idToken, [
    put(`orders/${secondOrder}`, { ...receipt, uid: other.localId }, { timestamps: ['createdAt', 'updatedAt'] }),
    ...stocks(3, secondOrder),
  ]), 403); // A stale checkout cannot reserve the same copies.
  const cancel = put(order, { status: 'cancelled' }, { merge: true, timestamps: ['updatedAt'] });
  await expectHttp(commit(other.idToken, [cancel, ...stocks(5)]), 403);
  await expectHttp(commit(buyer.idToken, [cancel]), 403);
  await expectHttp(commit(buyer.idToken, [cancel, ...stocks(5)]), 200);
  await expectHttp(commit(buyer.idToken, stocks(7)), 403);

  // A second order inside the cooldown is refused even with stock available.
  const again = key();
  await expectHttp(commit(buyer.idToken, [
    put(`orders/${again}`, receipt, { timestamps: ['createdAt', 'updatedAt'] }),
    ...stocks(3, again), throttle(buyer, again),
  ]), 403);
});

test('hosted bKash and SSLCommerz orders are simulated, recorded as paid and refunded on cancel', async () => {
  const [payer, other] = await Promise.all([signup(), signup()]);
  const bookId = key(), id = key(), order = `orders/${id}`;
  await expectHttp(commit('owner', [
    put('config/store', { allowDemoPurchases: true }, { merge: true }),
    put(`books/${bookId}`, { title: 'Rain', status: 'published', printPrice: 20000, printStock: 2 }),
  ]), 200);
  const receipt = {
    uid: payer.localId, kind: 'print', payment: 'bkash', paymentStatus: 'paid', paymentRef: 'DEMO-0A1B2C3D4E5F',
    items: [{ bookId, title: 'Rain', unitPrice: 20000, quantity: 1 }],
    deliveryAddress: { name: 'QA', phone: '01712345678', address: 'University test road' },
    subtotal: 20000, delivery: 6000, total: 26000, status: 'pending',
  };
  const place = (changes) => [
    put(order, { ...receipt, ...changes }, { timestamps: ['createdAt', 'updatedAt'] }),
    put(`books/${bookId}`, { printStock: 1, stockIndex: 0, stockOrder: id }, { merge: true }),
    put(`orderThrottle/${payer.localId}`, { orderId: id }, { timestamps: ['updatedAt'] }),
  ];
  await expectHttp(commit(payer.idToken, place({ paymentRef: 'real-gateway-id' })), 403);
  await expectHttp(commit(payer.idToken, place({ paymentStatus: 'due' })), 403);
  await expectHttp(commit(payer.idToken, place({ payment: 'card' })), 403);
  await expectHttp(commit(payer.idToken, place({ payment: 'sslcommerz' })), 200);
  await expectHttp(commit(other.idToken, [put(order, { status: 'cancelled', paymentStatus: 'refunded' }, { merge: true, timestamps: ['updatedAt'] })]), 403);
  const restock = put(`books/${bookId}`, { printStock: 2, stockIndex: 0, stockOrder: id }, { merge: true });
  await expectHttp(commit(payer.idToken, [put(order, { status: 'cancelled' }, { merge: true, timestamps: ['updatedAt'] }), restock]), 403);
  await expectHttp(commit(payer.idToken, [put(order, { status: 'cancelled', paymentStatus: 'refunded' }, { merge: true, timestamps: ['updatedAt'] }), restock]), 200);
});

test('a simulated digital receipt unlocks only its purchased version', async () => {
  const [buyer, other] = await Promise.all([signup(), signup()]);
  const bookId = key(), version = 'first', orderId = key();
  const file = `bookFiles/${bookId}/versions/${version}`;
  const entry = `users/${buyer.localId}/library/${bookId}`;
  const book = { title: 'Rain', author: 'Store', status: 'published', ebookPrice: 8000, digitalVersion: version };
  await expectHttp(commit('owner', [
    put('config/store', { allowDemoPurchases: true }, { merge: true }),
    put(`books/${bookId}`, book),
    put(file, { text: 'Original demonstration story.', assistantAllowed: false }),
  ]), 200);
  await expectHttp(get(buyer.idToken, file), 403);
  const line = { title: 'Rain', quantity: 1, bookId, unitPrice: 8000, version };
  const receipt = { uid: buyer.localId, kind: 'ebook', payment: 'bkash', paymentStatus: 'paid',
    paymentRef: 'DEMO-ABCDEF012345', items: [line], subtotal: 8000, delivery: 0, total: 8000, status: 'delivered' };
  const order = put(`orders/${orderId}`, receipt, { timestamps: ['createdAt', 'updatedAt'] });
  const grant = put(entry, { orderId, bookId, version, title: 'Rain', author: 'Store',
    language: 'English', description: '', genres: [], coverPath: '' }, { timestamps: ['purchasedAt'] });
  await expectHttp(commit(buyer.idToken, [grant]), 403);
  await expectHttp(commit(buyer.idToken, [order]), 403);
  const unpaid = { ...receipt };
  delete unpaid.paymentRef;
  await expectHttp(commit(buyer.idToken, [put(`orders/${orderId}`, unpaid, { timestamps: ['createdAt', 'updatedAt'] }), grant]), 403);
  await expectHttp(commit(buyer.idToken, [order, grant]), 200);
  await expectHttp(get(buyer.idToken, file), 200);
  await expectHttp(get(other.idToken, file), 403);
  await expectHttp(get(buyer.idToken, `bookFiles/${bookId}/versions/later`), 403);
  await expectHttp(commit('owner', [put(`books/${bookId}`, { status: 'archived' }, { merge: true })]), 200);
  await expectHttp(get(buyer.idToken, file), 200);
});
