const test = require('node:test');
const { api, projectPath, key, put, get, commit, expectHttp, signup } = require('./hosted-fixtures');

const hour = 3600 * 1000;
const past = () => new Date(Date.now() - hour);
const future = () => new Date(Date.now() + 24 * hour);
const address = { name: 'QA', phone: '01712345678', address: 'University test road' };
const stamp = (path, data, extra = {}) => put(path, data, { timestamps: ['createdAt', 'updatedAt'], ...extra });

async function staffMember() {
  const user = await signup();
  await expectHttp(commit('owner', [put(`access/${user.localId}`, { role: 'staff', suspended: false })]), 200);
  return user;
}

test('sale prices, wishlist offers and a coupon fit in one three-title checkout', async () => {
  const buyer = await signup();
  const ids = [key(), key(), key()];
  const sale = { salePrice: 16800, saleKind: 'regular', saleStarts: past(), saleEnds: future() };
  await expectHttp(commit('owner', [
    put(`books/${ids[0]}`, { title: 'Rain', status: 'published', printPrice: 20000, printStock: 5, ...sale }),
    put(`books/${ids[1]}`, { title: 'Rain', status: 'published', printPrice: 20000, printStock: 5, ...sale, saleKind: 'wishlist' }),
    put(`books/${ids[2]}`, { title: 'Rain', status: 'published', printPrice: 20000, printStock: 5 }),
    put('coupons/BIJOY71', { kind: 'amount', value: 7100, minOrder: 70000, audience: 'everyone', limit: 100, used: 0,
      active: true, startsAt: past(), endsAt: future(), note: '' }),
  ]), 200);
  const id = key();
  const items = [
    { bookId: ids[0], title: 'Rain', unitPrice: 16800, quantity: 2 },
    { bookId: ids[1], title: 'Rain', unitPrice: 16800, quantity: 2 },
    { bookId: ids[2], title: 'Rain', unitPrice: 20000, quantity: 2 },
  ];
  const subtotal = 107200;
  const writes = (changes = {}, extra = []) => [
    stamp(`orders/${id}`, { uid: buyer.localId, kind: 'print', payment: 'cash-on-delivery', items,
      deliveryAddress: address, subtotal, coupon: 'BIJOY71', discount: 7100, delivery: 6000,
      total: subtotal - 7100 + 6000, status: 'pending', ...changes }),
    ...ids.map((bookId, stockIndex) => put(`books/${bookId}`, { printStock: 3, stockIndex, stockOrder: id }, { merge: true })),
    put(`orderThrottle/${buyer.localId}`, { orderId: id }, { timestamps: ['updatedAt'] }),
    put('coupons/BIJOY71', { used: 1, lastOrder: id }, { merge: true }),
    put(`users/${buyer.localId}/coupons/BIJOY71`, { orderId: id }, { timestamps: ['usedAt'] }),
    ...extra,
  ];
  // The wishlist-only price needs the book on this reader's wishlist.
  await expectHttp(commit(buyer.idToken, writes()), 403);
  await expectHttp(commit(buyer.idToken, [put(`users/${buyer.localId}/wishlist/${ids[1]}`,
    { title: 'Rain', priceAtSave: 20000, wanted: false }, { timestamps: ['savedAt'] })]), 200);
  await expectHttp(commit(buyer.idToken, writes({ discount: 9000, total: subtotal - 9000 + 6000 })), 403);
  await expectHttp(commit(buyer.idToken, writes({ delivery: 0, total: subtotal - 7100 })), 403);
  await expectHttp(commit(buyer.idToken, writes()), 200);
  // The same reader cannot use the code again.
  const again = key();
  await expectHttp(commit(buyer.idToken, [
    put(`users/${buyer.localId}/coupons/BIJOY71`, { orderId: again }, { timestamps: ['usedAt'] }),
  ]), 403);
});

test('first-order free delivery and store credit coupons', async () => {
  const [buyer, other] = await Promise.all([signup(), signup()]);
  const bookId = key();
  await expectHttp(commit('owner', [
    put(`books/${bookId}`, { title: 'Rain', status: 'published', printPrice: 20000, printStock: 9 }),
    put('coupons/PROTHOM', { kind: 'delivery', value: 0, minOrder: 0, audience: 'first', limit: 1000, used: 0,
      active: true, startsAt: past(), endsAt: future(), note: '' }),
    put('coupons/CREDIT-ABC234', { kind: 'amount', value: 8000, minOrder: 0, audience: 'reader', uid: buyer.localId,
      limit: 1, used: 0, active: true, startsAt: past(), endsAt: future(), note: '' }),
  ]), 200);
  const place = (user, code, changes) => {
    const id = key();
    return [
      stamp(`orders/${id}`, { uid: user.localId, kind: 'print', payment: 'cash-on-delivery',
        items: [{ bookId, title: 'Rain', unitPrice: 20000, quantity: 1 }], deliveryAddress: address,
        subtotal: 20000, coupon: code, status: 'pending', ...changes }),
      put(`books/${bookId}`, { printStock: 8, stockIndex: 0, stockOrder: id }, { merge: true }),
      put(`orderThrottle/${user.localId}`, { orderId: id }, { timestamps: ['updatedAt'] }),
      put(`coupons/${code}`, { used: 1, lastOrder: id }, { merge: true }),
      put(`users/${user.localId}/coupons/${code}`, { orderId: id }, { timestamps: ['usedAt'] }),
    ];
  };
  await expectHttp(commit(other.idToken, place(other, 'CREDIT-ABC234', { discount: 8000, delivery: 6000, total: 18000 })), 403);
  await expectHttp(commit(buyer.idToken, place(buyer, 'PROTHOM', { discount: 0, delivery: 6000, total: 26000 })), 403);
  await expectHttp(commit(buyer.idToken, place(buyer, 'PROTHOM', { discount: 0, delivery: 0, total: 20000 })), 200);
});

test('demand counts one want per reader', async () => {
  const [reader, other] = await Promise.all([signup(), signup()]);
  const bookId = key();
  const want = (user, count) => [
    put(`demand/${bookId}`, { title: 'Rain', count }, { timestamps: ['updatedAt'] }),
    put(`demand/${bookId}/wants/${user.localId}`, {}, { timestamps: ['createdAt'] }),
  ];
  await expectHttp(commit(reader.idToken, want(reader, 5)), 403);
  await expectHttp(commit(reader.idToken, want(reader, 1)), 200);
  await expectHttp(commit(reader.idToken, want(reader, 2)), 403);
  await expectHttp(commit(other.idToken, want(other, 2)), 200);
  await expectHttp(commit(other.idToken, [
    put(`demand/${bookId}`, { title: 'Rain', count: 1 }, { timestamps: ['updatedAt'] }),
    { delete: `${projectPath}/demand/${bookId}/wants/${other.localId}` },
  ]), 200);
});

test('only buyers review, and helpful votes count once', async () => {
  const [buyer, stranger] = await Promise.all([signup(), signup()]);
  const bookId = key(), orderId = key();
  await expectHttp(commit('owner', [
    put(`orders/${orderId}`, { uid: buyer.localId, kind: 'print', status: 'delivered',
      items: [{ bookId, title: 'Rain', unitPrice: 20000, quantity: 1 }] }),
  ]), 200);
  const review = (user, changes = {}) => [stamp(`books/${bookId}/reviews/${user.localId}`, {
    uid: user.localId, name: 'QA', rating: 5, text: 'Lovely', spoiler: false, helpful: 0,
    verified: 'print', orderId, ...changes })];
  await expectHttp(commit(stranger.idToken, review(stranger)), 403);
  await expectHttp(commit(buyer.idToken, review(buyer, { rating: 6 })), 403);
  await expectHttp(commit(buyer.idToken, review(buyer)), 200);
  const vote = [
    put(`books/${bookId}/reviews/${buyer.localId}`, { helpful: 1 }, { merge: true }),
    put(`books/${bookId}/reviews/${buyer.localId}/helpful/${stranger.localId}`, {}, { timestamps: ['createdAt'] }),
  ];
  await expectHttp(commit(stranger.idToken, vote), 200);
  await expectHttp(commit(stranger.idToken, [
    put(`books/${bookId}/reviews/${buyer.localId}`, { helpful: 2 }, { merge: true }),
  ]), 403);
});

test('আড্ডা posts, likes and replies', async () => {
  const [writer, reader] = await Promise.all([signup(), signup()]);
  const id = key();
  const post = { uid: writer.localId, name: 'QA', kind: 'sale', text: 'Selling my copy', price: 15000,
    condition: 'good', likes: 0, replies: 0, status: 'open' };
  await expectHttp(commit(writer.idToken, [put(`posts/${id}`, { ...post, likes: 4 }, { timestamps: ['createdAt'] })]), 403);
  await expectHttp(commit(writer.idToken, [put(`posts/${id}`, post, { timestamps: ['createdAt'] })]), 200);
  await expectHttp(commit(reader.idToken, [
    put(`posts/${id}`, { likes: 1 }, { merge: true }),
    put(`posts/${id}/likes/${reader.localId}`, {}, { timestamps: ['createdAt'] }),
  ]), 200);
  await expectHttp(commit(reader.idToken, [put(`posts/${id}`, { likes: 2 }, { merge: true })]), 403);
  await expectHttp(commit(reader.idToken, [
    put(`posts/${id}`, { replies: 1 }, { merge: true }),
    put(`posts/${id}/replies/${key()}`, { uid: reader.localId, name: 'QB', text: 'Interested', interested: true },
      { timestamps: ['createdAt'] }),
  ]), 200);
  await expectHttp(commit(reader.idToken, [put(`posts/${id}`, { status: 'removed' }, { merge: true })]), 403);
  // Anyone, signed in or not, can read the feed.
  await expectHttp(fetch(`${api}/posts?pageSize=5`), 200);
  // Only the writer can delete their post; only staff can remove someone else's.
  await expectHttp(commit(reader.idToken, [put(`posts/${id}`, { status: 'closed' }, { merge: true })]), 403);
  await expectHttp(commit(writer.idToken, [put(`posts/${id}`, { status: 'closed' }, { merge: true })]), 200);
  const other = key();
  const talk = { uid: writer.localId, name: 'QA', kind: 'talk', text: 'Loved the ending', likes: 0, replies: 0,
    status: 'open' };
  await expectHttp(commit(writer.idToken, [put(`posts/${other}`, talk, { timestamps: ['createdAt'] })]), 200);
  const staff = await staffMember();
  await expectHttp(commit(staff.idToken, [put(`posts/${other}`, { status: 'removed' }, { merge: true })]), 200);
});

test('buyback pays 40%, and a pre-loved copy sells once', async () => {
  const [seller, buyer, other] = await Promise.all([signup(), signup(), signup()]);
  const staff = await staffMember();
  const bookId = key(), requestId = key();
  await expectHttp(commit('owner', [
    put(`books/${bookId}`, { title: 'Rain', status: 'published', printPrice: 22000, printStock: 0 }),
  ]), 200);
  const request = { uid: seller.localId, name: 'QA', bookId, title: 'Rain', condition: 'good',
    offer: 8800, payout: 'credit', status: 'submitted' };
  await expectHttp(commit(seller.idToken, [put(`buyback/${requestId}`, { ...request, offer: 20000 }, { timestamps: ['createdAt'] })]), 403);
  await expectHttp(commit(seller.idToken, [put(`buyback/${requestId}`, request, { timestamps: ['createdAt'] })]), 200);
  await expectHttp(get(other.idToken, `buyback/${requestId}`), 403);
  await expectHttp(commit(staff.idToken, [
    put(`preloved/${requestId}`, { bookId, title: 'Rain', price: 13200, condition: 'good', status: 'available' },
      { timestamps: ['createdAt'] }),
    put(`buyback/${requestId}`, { status: 'accepted', decidedBy: staff.localId, credit: 'CREDIT-QWE234' },
      { merge: true, timestamps: ['decidedAt'] }),
    put('coupons/CREDIT-QWE234', { kind: 'amount', value: 8800, minOrder: 0, audience: 'reader', uid: seller.localId,
      limit: 1, used: 0, active: true, startsAt: past(), endsAt: future(), note: '' }, { timestamps: ['updatedAt'] }),
  ]), 200);
  const order = (user, id) => [
    stamp(`orders/${id}`, { uid: user.localId, kind: 'preloved', payment: 'cash-on-delivery',
      items: [{ copyId: requestId, bookId, title: 'Rain', unitPrice: 13200, quantity: 1 }],
      deliveryAddress: address, subtotal: 13200, delivery: 6000, total: 19200, status: 'pending' }),
    put(`preloved/${requestId}`, { status: 'sold', orderId: id, soldTo: user.localId }, { merge: true }),
  ];
  await expectHttp(commit(buyer.idToken, order(buyer, key())), 200);
  await expectHttp(commit(other.idToken, order(other, key())), 403);
});
