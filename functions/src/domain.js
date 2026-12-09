const { createHash } = require('node:crypto');

const orderTransitions = Object.freeze({
  pending: ['confirmed', 'cancelled'],
  confirmed: ['processing', 'cancelled'],
  processing: ['shipped', 'cancelled'],
  shipped: ['delivered'],
  delivered: [],
  cancelled: [],
});

const staffTransitions = Object.freeze({
  pending: ['approved', 'rejected'],
  approved: ['suspended', 'revoked'],
  suspended: ['approved', 'revoked'],
  rejected: [],
  revoked: [],
  withdrawn: [],
});

function hash(value) {
  return createHash('sha256').update(value).digest('hex');
}

function normalized(value) {
  return value.normalize('NFC').toLowerCase().trim().replace(/\s+/gu, ' ');
}

function categoryId(name) {
  const key = normalized(name).replace(/[^\p{L}\p{M}\p{N}]+/gu, '-').replace(/^-|-$/gu, '');
  return /^[a-z0-9-]+$/u.test(key) ? key : `category-${hash(normalized(name)).slice(0, 24)}`;
}

function isDemoEnvironment(env = process.env) {
  return env.FUNCTIONS_EMULATOR === 'true' && env.GCLOUD_PROJECT === 'demo-boipotro';
}

function imageExtension(bytes, contentType) {
  if (contentType === 'image/png' && bytes.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex'))) return 'png';
  if (contentType === 'image/jpeg' && bytes.subarray(0, 3).equals(Buffer.from('ffd8ff', 'hex'))) return 'jpg';
  if (contentType === 'image/webp' && bytes.subarray(0, 4).toString() === 'RIFF' && bytes.subarray(8, 12).toString() === 'WEBP') return 'webp';
  return null;
}

function utf8Book(bytes) {
  const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  if (!text.trim() || text.includes('\0')) throw new Error('Expected a non-empty UTF-8 text file.');
  return text;
}

module.exports = { orderTransitions, staffTransitions, hash, normalized, categoryId, isDemoEnvironment, imageExtension, utf8Book };
