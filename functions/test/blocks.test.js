'use strict';
// What a block does to the bookings and notices between two people, against an in-memory
// stand-in for Firestore.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { endPendingBookings, hasBlocked, withholdsStatusNotice } = require('../lib/blocks');

// Server times are plain milliseconds here. A document put in carries its last write time `at`.
function fakeDb() {
  const docs = new Map(); // path -> { data, updateTime }
  let writes = 0;
  const snapshot = (path) => {
    const doc = docs.get(path);
    return { ref: ref(path), exists: !!doc, updateTime: doc && doc.updateTime };
  };
  const ref = (path) => ({ path, get: async () => snapshot(path) });
  const query = (collection, filters) => ({
    where: (key, op, value) => {
      assert.equal(op, '==');
      return query(collection, [...filters, [key, value]]);
    },
    run: () =>
      [...docs.keys()]
        .filter((p) => p.startsWith(`${collection}/`) && !p.slice(collection.length + 1).includes('/'))
        .filter((p) => filters.every(([key, value]) => docs.get(p).data[key] === value))
        .map(snapshot),
  });
  return {
    doc: ref,
    collection: (name) => query(name, []),
    runTransaction: async (body) => {
      const queued = [];
      const result = await body({
        get: async (target) => {
          assert.equal(queued.length, 0, 'a transaction reads before it writes');
          return target.run ? { docs: target.run() } : snapshot(target.path);
        },
        update: (r, data) => queued.push([r.path, data]),
      });
      for (const [path, data] of queued) {
        writes += 1;
        docs.set(path, { data: { ...docs.get(path).data, ...data }, updateTime: Date.now() });
      }
      return result;
    },
    put: (path, data, at = 1000) => docs.set(path, { data, updateTime: at }),
    read: (path) => docs.get(path) && docs.get(path).data,
    writes: () => writes,
  };
}

const BLOCKED_AT = 5000;
const booking = (studentId, landlordId, status = 'Pending') => ({
  studentId, landlordId, status, updatedBy: studentId,
});

/** Bookings between a and b both ways, plus ones a block of a on b must not touch. */
function seeded({ blocker = 'a', blocked = 'b' } = {}) {
  const db = fakeDb();
  db.put(`users/${blocker}/blocked/${blocked}`, { name: 'B' }, BLOCKED_AT);
  // a is the landlord.
  db.put('bookings/toA1', booking('b', 'a'));
  db.put('bookings/toA2', booking('b', 'a'));
  // a is the student.
  db.put('bookings/fromA', booking('a', 'b'));
  db.put('bookings/accepted', booking('b', 'a', 'Accepted'));
  db.put('bookings/rejected', booking('b', 'a', 'Rejected'));
  db.put('bookings/cancelled', booking('a', 'b', 'Cancelled'));
  db.put('bookings/otherStudent', booking('c', 'a'));
  db.put('bookings/otherLandlord', booking('a', 'c'));
  return db;
}

const end = (db) => endPendingBookings(db, { blocker: 'a', blocked: 'b', blockedAt: BLOCKED_AT });

test('pending requests end both ways: rejected for a blocking landlord, cancelled for a blocking student', async () => {
  const db = seeded();
  assert.equal(await end(db), 3);
  for (const id of ['toA1', 'toA2']) {
    assert.deepEqual(db.read(`bookings/${id}`), { ...booking('b', 'a', 'Rejected'), updatedBy: 'system' });
  }
  assert.deepEqual(db.read('bookings/fromA'), { ...booking('a', 'b', 'Cancelled'), updatedBy: 'system' });
});

test('accepted and closed bookings, and bookings with other people, are left alone', async () => {
  const db = seeded();
  await end(db);
  assert.deepEqual(db.read('bookings/accepted'), booking('b', 'a', 'Accepted'));
  assert.deepEqual(db.read('bookings/rejected'), booking('b', 'a', 'Rejected'));
  assert.deepEqual(db.read('bookings/cancelled'), booking('a', 'b', 'Cancelled'));
  assert.deepEqual(db.read('bookings/otherStudent'), booking('c', 'a'));
  assert.deepEqual(db.read('bookings/otherLandlord'), booking('a', 'c'));
});

test('running twice changes nothing', async () => {
  const db = seeded();
  await end(db);
  const writes = db.writes();
  assert.equal(await end(db), 0);
  assert.equal(db.writes(), writes);
});

test('a late run after unblocking ends the old requests but none made or changed since', async () => {
  const db = seeded({ blocker: 'z' }); // no block of a on b stands
  db.put('bookings/madeAfter', booking('b', 'a'), BLOCKED_AT + 1);
  assert.equal(await end(db), 3);
  assert.equal(db.read('bookings/toA1').status, 'Rejected');
  assert.deepEqual(db.read('bookings/madeAfter'), booking('b', 'a'));
});

test('while the block stands, a request written just after it ends too', async () => {
  const db = seeded();
  db.put('bookings/raced', booking('b', 'a'), BLOCKED_AT + 1);
  await end(db);
  assert.equal(db.read('bookings/raced').status, 'Rejected');
});

test('a block belongs to the one who made it', async () => {
  const db = fakeDb();
  assert.equal(await hasBlocked(db, 'a', 'b'), false);
  db.put('users/a/blocked/b', {});
  assert.equal(await hasBlocked(db, 'a', 'b'), true);
  assert.equal(await hasBlocked(db, 'b', 'a'), false);
});

test('booking notices: withheld across a block, except the blocker closing something agreed', async () => {
  const db = fakeDb();
  const withheld = (recipient, actor, from, to) =>
    withholdsStatusNotice(db, { recipient, actor, before: { status: from }, after: { status: to } });

  assert.equal(await withheld('b', 'a', 'Pending', 'Rejected'), false, 'no block');
  db.put('users/a/blocked/b', {});
  // To the blocked person: nothing about the requests the block ends.
  assert.equal(await withheld('b', 'a', 'Pending', 'Rejected'), true);
  assert.equal(await withheld('b', 'a', 'Pending', 'Cancelled'), true);
  // They still learn that an accepted visit was called off.
  assert.equal(await withheld('b', 'a', 'Accepted', 'Cancelled'), false);
  // To the blocker: nothing from the person they blocked.
  assert.equal(await withheld('a', 'b', 'Accepted', 'Cancelled'), true);
  assert.equal(await withheld('a', 'b', 'Pending', 'Pending'), true);
});
