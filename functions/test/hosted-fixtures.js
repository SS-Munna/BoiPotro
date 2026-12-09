const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
// Isolated hosted-rule emulators. Every write, including administrative
// fixture setup, is sent to loopback under a demo project ID.
const project = 'demo-boipotro-hosted';
const projectPath = `projects/${project}/databases/(default)/documents`;
const api = `http://127.0.0.1:18601/v1/${projectPath}`;
const authApi = 'http://127.0.0.1:18602/identitytoolkit.googleapis.com/v1';
const key = () => randomBytes(18).toString('hex');

function fields(object) {
  return Object.fromEntries(Object.entries(object).map(([name, value]) => [name, wire(value)]));
}

function wire(value) {
  if (value === null) return { nullValue: null };
  if (Array.isArray(value)) return { arrayValue: { values: value.map(wire) } };
  if (typeof value === 'number') return { integerValue: String(value) };
  if (typeof value === 'string') return { stringValue: value };
  if (typeof value === 'boolean') return { booleanValue: value };
  if (value instanceof Date) return { timestampValue: value.toISOString() };
  return { mapValue: { fields: fields(value) } };
}

function put(path, data, { merge = false, timestamps = [] } = {}) {
  return {
    update: { name: `${projectPath}/${path}`, fields: fields(data) },
    ...(merge ? { updateMask: { fieldPaths: Object.keys(data) } } : {}),
    ...(timestamps.length ? { updateTransforms: timestamps.map(fieldPath =>
      ({ fieldPath, setToServerValue: 'REQUEST_TIME' })) } : {}),
  };
}

function commit(token, writes) {
  return fetch(`${api}:commit`, { method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({ writes }),
  });
}

async function expectHttp(request, expected) {
  const response = await request;
  assert.equal(response.status, expected, await response.text());
}

async function signup() {
  const response = await fetch(`${authApi}/accounts:signUp?key=demo`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: `qa-${key()}@example.test`, password: key(), returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return response.json();
}

function get(token, path) {
  return fetch(`${api}/${path}`, { headers: { authorization: `Bearer ${token}` } });
}

module.exports = { api, authApi, projectPath, key, put, get, commit, expectHttp, signup };
