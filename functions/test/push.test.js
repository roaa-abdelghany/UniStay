'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');

// Replace the messaging module before notify.js loads it, so nothing is ever sent.
let sender;
const messagingPath = require.resolve('firebase-admin/messaging');
require.cache[messagingPath] = {
  id: messagingPath,
  filename: messagingPath,
  loaded: true,
  exports: { getMessaging: () => ({ sendEachForMulticast: (m) => sender(m) }) },
};
// The account lookup: replaced per test.
let getUser;
const authPath = require.resolve('firebase-admin/auth');
require.cache[authPath] = {
  id: authPath,
  filename: authPath,
  loaded: true,
  exports: { getAuth: () => ({ getUser: (uid) => getUser(uid) }) },
};
const VALID_SINCE = 1_000_000; // seconds
const account = (over = {}) => async () => ({
  disabled: false,
  tokensValidAfterTime: new Date(VALID_SINCE * 1000).toUTCString(),
  ...over,
});

delete process.env.FUNCTIONS_EMULATOR;
const { pushTo, MAX_DEVICES } = require('../lib/notify');

// A dummy user with `count` devices; token t<n> was registered at time n, under a sign-in that
// is still good unless `authTimes` says otherwise.
function fakeDb(count, authTimes = {}) {
  getUser = account();
  const devices = Array.from({ length: count }, (_, i) => {
    const token = `t${i + 1}`;
    return { token, updatedAt: i + 1, authTime: token in authTimes ? authTimes[token] : VALID_SINCE };
  });
  const deleted = [];
  const queryOf = (rows) => ({
    orderBy: (field, dir) => {
      assert.deepEqual([field, dir], ['updatedAt', 'desc']);
      return queryOf([...rows].sort((a, b) => b.updatedAt - a.updatedAt));
    },
    limit: (n) => queryOf(rows.slice(0, n)),
    select: () => queryOf(rows),
    get: async () => ({ docs: rows.map((r) => ({ id: r.token, get: (key) => r[key] })) }),
  });
  return {
    deleted,
    collection: () => queryOf(devices),
    doc: (path) => ({
      get: async () => ({ exists: true, data: () => ({}) }),
      delete: async () => deleted.push(path.split('/').pop()),
    }),
  };
}

// Answers every token with the error code `codeFor(token)`, or success when it returns nothing.
function answer(codeFor) {
  const sent = [];
  sender = async ({ tokens }) => {
    sent.push(...tokens);
    const responses = tokens.map((t) => {
      const code = codeFor(t);
      return code ? { success: false, error: { code } } : { success: true };
    });
    return { responses, successCount: responses.filter((r) => r.success).length };
  };
  return sent;
}

const text = () => ({ title: 'T', body: 'B' });

test('only the newest devices are read and sent to', async () => {
  const sent = answer(() => null);
  await pushTo(fakeDb(600), 'u', text);
  assert.equal(sent.length, MAX_DEVICES);
  assert.equal(sent[0], 't600');
  assert.equal(sent.at(-1), `t${600 - MAX_DEVICES + 1}`);

  const few = answer(() => null);
  await pushTo(fakeDb(3), 'u', text);
  assert.deepEqual([...few].sort(), ['t1', 't2', 't3']);
});

test('a message refused for every token removes no device', async () => {
  answer(() => 'messaging/invalid-argument');
  const db = fakeDb(3);
  await pushTo(db, 'u', text);
  assert.deepEqual(db.deleted, []);
});

test('a push carries what a tap opens, as strings, with the recipient', async () => {
  const messages = [];
  sender = async (m) => {
    messages.push(m);
    return { responses: m.tokens.map(() => ({ success: true })), successCount: m.tokens.length };
  };
  await pushTo(fakeDb(1), 'u', text, { kind: 'message', id: 'p__l__u' });
  await pushTo(fakeDb(1), 'u', text);
  assert.deepEqual(messages[0].data, { kind: 'message', id: 'p__l__u', uid: 'u' });
  assert.deepEqual(messages[0].notification, { title: 'T', body: 'B' });
  assert.equal('data' in messages[1], false);
});

test('invalid-argument removes a token only when another token accepted the message', async () => {
  answer((t) => (t === 't2' ? 'messaging/invalid-argument' : null));
  const db = fakeDb(3);
  await pushTo(db, 'u', text);
  assert.deepEqual(db.deleted, ['t2']);
});

test('devices from before a revocation, or without a sign-in time, are dropped', async () => {
  const sent = answer(() => null);
  const db = fakeDb(3, { t1: VALID_SINCE - 1, t2: undefined, t3: VALID_SINCE });
  await pushTo(db, 'u', text);
  assert.deepEqual(sent, ['t3']);
  assert.deepEqual([...db.deleted].sort(), ['t1', 't2']);
});

test('a disabled or deleted account gets nothing and keeps no device', async () => {
  const gone = async () => {
    throw Object.assign(new Error('gone'), { code: 'auth/user-not-found' });
  };
  for (const lookup of [account({ disabled: true }), gone]) {
    const sent = answer(() => null);
    const db = fakeDb(2);
    getUser = lookup;
    await pushTo(db, 'u', text);
    assert.deepEqual(sent, []);
    assert.deepEqual([...db.deleted].sort(), ['t1', 't2']);
  }
});

test('when the account cannot be looked up, nothing is sent or removed', async () => {
  const sent = answer(() => null);
  const db = fakeDb(2);
  getUser = async () => {
    throw Object.assign(new Error('unavailable'), { code: 'auth/internal-error' });
  };
  await pushTo(db, 'u', text);
  assert.deepEqual(sent, []);
  assert.deepEqual(db.deleted, []);
});

test('dead tokens are removed even when every send fails', async () => {
  answer(() => 'messaging/registration-token-not-registered');
  const db = fakeDb(2);
  await pushTo(db, 'u', text);
  assert.deepEqual([...db.deleted].sort(), ['t1', 't2']);
});
