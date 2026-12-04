'use strict';
// A new conversation about a hidden listing is taken back (lib/conversations.js), against a small
// stand-in for Firestore.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { refuseNewConversation } = require('../lib/conversations');

const createTime = { at: 1, isEqual: (other) => other.at === 1 };

function fakeDb(docs) {
  const store = new Map(Object.entries(docs));
  const ref = (path) => ({ path });
  const snapshot = (path) => ({
    exists: store.has(path),
    createTime,
    get: (key) => store.get(path)?.[key],
  });
  return {
    store,
    doc: ref,
    runTransaction: async (body) =>
      body({
        get: async (r) => snapshot(r.path),
        delete: (r) => store.delete(r.path),
        set: (r, data) => store.set(r.path, { ...store.get(r.path), ...data }),
      }),
  };
}

const message = { propertyId: 'p', senderId: 's', receiverId: 'l' };
const stored = (over = {}) => ({
  'messages/m': { ...message, text: 'hi' },
  'properties/p': { landlordId: 'l', title: 'Garden Rooms', hidden: true },
  ...over,
});
const judge = (db, over = {}) =>
  refuseNewConversation(db, { eventId: 'e1', ref: db.doc('messages/m'), createTime, message, ...over });

test('a student without earlier contact: the message is removed and the listing named', async () => {
  const db = fakeDb(stored());
  assert.deepEqual(await judge(db), { refused: true, property: 'Garden Rooms' });
  assert.equal(db.store.has('messages/m'), false);
});

test('an existing conversation goes on', async () => {
  const db = fakeDb(stored({ 'contacts/l__s': { landlordId: 'l', studentId: 's' } }));
  assert.deepEqual(await judge(db), { refused: false });
  assert.equal(db.store.has('messages/m'), true);
});

test('a listing that is shown, or gone, refuses nothing', async () => {
  for (const listing of [{ landlordId: 'l' }, { landlordId: 'l', hidden: false }, null]) {
    const docs = stored();
    if (listing) docs['properties/p'] = listing;
    else delete docs['properties/p'];
    const db = fakeDb(docs);
    assert.deepEqual(await judge(db), { refused: false });
    assert.equal(db.store.has('messages/m'), true);
  }
});

test("the owner's own message is not refused", async () => {
  const db = fakeDb(stored());
  const reply = { propertyId: 'p', senderId: 'l', receiverId: 's' };
  assert.deepEqual(await judge(db, { message: reply }), { refused: false });
  assert.equal(db.store.has('messages/m'), true);
});

test('a repeat gives the same answer, though the listing is shown again by then', async () => {
  const db = fakeDb(stored());
  await judge(db);
  db.store.set('properties/p', { landlordId: 'l', title: 'Renamed', hidden: false });
  db.store.set('contacts/l__s', {});
  assert.deepEqual(await judge(db), { refused: true, property: 'Garden Rooms' });
});

test('a later message under the same id is left alone', async () => {
  const db = fakeDb(stored());
  const other = { isEqual: () => false };
  await judge(db, { createTime: other });
  assert.equal(db.store.has('messages/m'), true);
});

test('ids that are not one path segment are ignored', async () => {
  const db = fakeDb(stored());
  assert.deepEqual(await judge(db, { message: { ...message, propertyId: 'a/b' } }), { refused: false });
});
