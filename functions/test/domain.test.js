const assert = require('node:assert/strict');
const test = require('node:test');
const { orderTransitions, staffTransitions, normalized, categoryId, isDemoEnvironment, imageExtension, utf8Book } = require('../src/domain');

test('simulated payment is confined to the allowlisted project running in the Functions emulator', () => {
  assert.equal(isDemoEnvironment({ FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'demo-boipotro' }), true);
  assert.equal(isDemoEnvironment({ GCLOUD_PROJECT: 'demo-boipotro' }), false);
  assert.equal(isDemoEnvironment({ FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'boipotro-production' }), false);
});

test('only pending, confirmed and processing print orders can be cancelled', () => {
  assert.deepEqual(Object.keys(orderTransitions).filter((status) => orderTransitions[status].includes('cancelled')), ['pending', 'confirmed', 'processing']);
  assert.deepEqual(orderTransitions.shipped, ['delivered']);
  assert.deepEqual(orderTransitions.cancelled, []);
});

test('staff lifecycle supports approval, rejection, suspension and revocation', () => {
  assert.deepEqual(staffTransitions.pending, ['approved', 'rejected']);
  assert.deepEqual(staffTransitions.approved, ['suspended', 'revoked']);
  assert.deepEqual(staffTransitions.suspended, ['approved', 'revoked']);
  assert.deepEqual(staffTransitions.revoked, []);
});

test('catalogue normalizes Bangla and English without losing Unicode marks', () => {
  assert.equal(normalized('  Gitanjali  গীতাঞ্জলি  '), 'gitanjali গীতাঞ্জলি');
  assert.equal(categoryId('Family stories'), 'family-stories');
  assert.match(categoryId('রহস্য'), /^category-[a-f0-9]{24}$/);
  assert.notEqual(categoryId('রহস্য'), categoryId('কবিতা'));
});

test('uploaded file headers and readable UTF-8 are validated independently of filenames', () => {
  assert.equal(imageExtension(Buffer.from('89504e470d0a1a0a', 'hex'), 'image/png'), 'png');
  assert.equal(imageExtension(Buffer.from('89504e470d0a1a0a', 'hex'), 'image/jpeg'), null);
  assert.equal(utf8Book(Buffer.from('অধ্যায়\n\nA story.')), 'অধ্যায়\n\nA story.');
  assert.throws(() => utf8Book(Buffer.from([0xff])));
  assert.throws(() => utf8Book(Buffer.from('a\0b')));
  assert.throws(() => utf8Book(Buffer.from('  \n  ')));
});
