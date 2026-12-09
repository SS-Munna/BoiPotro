// Load test for the online (rules-only) checkout. Many buyers race for the
// same title at once; the rules must never sell more copies than exist.
//
// Run against the hosted-mode emulators only:
//   firebase.cmd emulators:exec --project demo-boipotro-hosted --config firebase.hosted.json --only auth,firestore "node functions/test/load-checkout.js 60 15"
const assert = require('node:assert/strict');
const { put, get, commit, key, signup } = require('./hosted-fixtures');

const buyers = Number(process.argv[2] ?? 60);
const stock = Number(process.argv[3] ?? 15);
const retries = 6;

function percentile(values, p) {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * p))] ?? 0;
}

async function currentStock(token, bookId) {
  const response = await get(token, `books/${bookId}`);
  const body = await response.json();
  return Number(body.fields.printStock.integerValue);
}

// One buyer: read stock, try to reserve a copy, retry on contention like a client transaction.
async function buy(user, bookId) {
  const started = Date.now();
  for (let attempt = 0; attempt < retries; attempt += 1) {
    const left = await currentStock(user.idToken, bookId);
    if (left < 1) return { result: 'sold-out', ms: Date.now() - started, attempt };
    const orderId = key();
    const response = await commit(user.idToken, [
      put(`orders/${orderId}`, {
        uid: user.localId, kind: 'print', payment: 'cash-on-delivery', paymentStatus: 'due',
        items: [{ bookId, title: 'Load test', unitPrice: 20000, quantity: 1 }],
        deliveryAddress: { name: 'Load', phone: '01712345678', address: 'Load test road, Dhaka' },
        subtotal: 20000, delivery: 6000, total: 26000, status: 'pending',
      }, { timestamps: ['createdAt', 'updatedAt'] }),
      put(`books/${bookId}`, { printStock: left - 1, stockOrder: orderId, stockIndex: 0 }, { merge: true }),
      put(`orderThrottle/${user.localId}`, { orderId }, { timestamps: ['updatedAt'] }),
    ]);
    if (response.ok) return { result: 'ordered', ms: Date.now() - started, attempt };
    if (response.status >= 500) return { result: `http-${response.status}`, ms: Date.now() - started, attempt };
    await new Promise((resolve) => setTimeout(resolve, 20 * 2 ** attempt * Math.random()));
  }
  return { result: 'gave-up', ms: Date.now() - started, attempt: retries };
}

(async () => {
  const bookId = key();
  await commit('owner', [put(`books/${bookId}`, { title: 'Load test', status: 'published', printPrice: 20000, printStock: stock })]);
  const users = [];
  for (let i = 0; i < buyers; i += 10) {
    users.push(...await Promise.all(Array.from({ length: Math.min(10, buyers - i) }, signup)));
  }
  const started = Date.now();
  const results = await Promise.all(users.map((user) => buy(user, bookId)));
  const elapsed = Date.now() - started;
  const counts = results.reduce((all, { result }) => ({ ...all, [result]: (all[result] ?? 0) + 1 }), {});
  const remaining = await currentStock(users[0].idToken, bookId);
  const latency = results.map(({ ms }) => ms);
  const summary = {
    buyers, stock, elapsedMs: elapsed, ...counts, remainingStock: remaining,
    p50Ms: percentile(latency, 0.5), p95Ms: percentile(latency, 0.95),
  };
  console.log(JSON.stringify(summary, null, 2));

  const ordered = counts.ordered ?? 0;
  assert.ok(ordered <= stock, 'Sold more copies than were in stock.');
  assert.equal(remaining, stock - ordered, 'Stock does not match the orders placed.');
  assert.ok(Object.keys(counts).every((name) => !name.startsWith('http-')), 'The server returned 5xx errors.');
  console.log('PASS: no overselling, stock consistent, no server errors.');
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
