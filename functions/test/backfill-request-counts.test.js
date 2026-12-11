'use strict';
// The request counts backfill, against a small in-memory stand-in for Firestore.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { backfill } = require('../scripts/backfill-request-counts');

function fakeDb(entries) {
  const docs = new Map(Object.entries(entries));
  const snapshot = (path) => ({
    id: path.split('/').pop(),
    ref: ref(path),
    exists: docs.has(path),
    get: (key) => docs.get(path)?.[key],
  });
  function ref(path) {
    return { path, id: path.split('/').pop(), get: async () => snapshot(path) };
  }
  const query = (name, { filters = [], size = Infinity, after = '' } = {}) => {
    const next = (change) => query(name, { filters, size, after, ...change });
    const run = () => ({
      docs: [...docs.keys()]
        .filter((p) => p.startsWith(`${name}/`) && p > after)
        .filter((p) => filters.every(([key, value]) => docs.get(p)[key] === value))
        .sort()
        .slice(0, size)
        .map(snapshot),
    });
    return {
      where: (key, op, value) => next({ filters: [...filters, [key, value]] }),
      orderBy: () => next({}),
      limit: (n) => next({ size: n }),
      select: () => next({}),
      startAfter: (last) => next({ after: last.ref.path }),
      count: () => ({ get: async () => ({ data: () => ({ count: run().docs.length }) }) }),
      get: async () => run(),
    };
  };
  return {
    read: (path) => docs.get(path),
    records: () => [...docs.keys()].filter((p) => p.startsWith('listingRequesters/')).sort(),
    doc: ref,
    collection: (name) => query(name),
    runTransaction: (body) => body({
      get: (target) => target.get(),
      getAll: (...targets) => Promise.all(targets.map((t) => t.get())),
      set: (r, data) => docs.set(r.path, data),
      update: (r, data) => docs.set(r.path, { ...docs.get(r.path), ...data }),
    }),
  };
}

const booking = (propertyId, studentId, over = {}) => ({
  propertyId, studentId, landlordId: 'l', status: 'Pending', updatedBy: studentId, ...over,
});

const world = () => fakeDb({
  'properties/a': { landlordId: 'l' },
  'properties/b': { landlordId: 'l', requestsCount: 5 },
  'properties/c': { landlordId: 'l' },
  // One student three times, cancelled by themselves among them; a second student, rejected.
  'bookings/1': booking('a', 's1'),
  'bookings/2': booking('a', 's1', { status: 'Cancelled' }),
  'bookings/3': booking('a', 's1', { status: 'Accepted', updatedBy: 'l' }),
  'bookings/4': booking('a', 's2', { status: 'Rejected', updatedBy: 'l' }),
  // None of these count: cancelled by the system (an invalid request), naming another landlord,
  // made by the owner, or naming no student.
  'bookings/5': booking('a', 's3', { status: 'Cancelled', updatedBy: 'system' }),
  'bookings/6': booking('a', 's4', { landlordId: 'other' }),
  'bookings/7': booking('a', 'l'),
  'bookings/8': booking('a', ''),
  // A deleted account asked: counted, and not recorded again.
  'bookings/9': booking('a', 'gone'),
  'deletedAccounts/gone': { deletedAt: 1 },
  'bookings/10': booking('b', 's1'),
});

test('each student counts once, only when applying, and counts are never lowered', async () => {
  const db = world();
  assert.deepEqual(await backfill(db, false, 2), { listings: 3, stale: 1, current: 2, gone: 0 });
  assert.deepEqual(db.read('properties/a'), { landlordId: 'l' });
  assert.deepEqual(db.records(), []);

  assert.deepEqual(await backfill(db, true, 2), { listings: 3, stale: 1, current: 2, gone: 0 });
  assert.equal(db.read('properties/a').requestsCount, 3);
  assert.equal(db.read('properties/b').requestsCount, 5);
  assert.deepEqual(db.read('properties/c'), { landlordId: 'l' });
  assert.deepEqual(db.records(), ['listingRequesters/a__s1', 'listingRequesters/a__s2', 'listingRequesters/b__s1']);
  assert.deepEqual(db.read('listingRequesters/a__s1'), { propertyId: 'a', studentId: 's1' });
  assert.deepEqual(await backfill(db, true, 2), { listings: 3, stale: 0, current: 3, gone: 0 });
});

test('students the functions have counted since they were deployed are not counted twice', async () => {
  const db = world();
  // Counted live, one of them with a booking an administrator has since removed.
  await db.runTransaction(async (tx) => {
    tx.set(db.doc('listingRequesters/a__s1'), { propertyId: 'a', studentId: 's1' });
    tx.set(db.doc('listingRequesters/a__s9'), { propertyId: 'a', studentId: 's9' });
    tx.update(db.doc('properties/a'), { requestsCount: 2 });
  });
  await backfill(db, true);
  assert.equal(db.read('properties/a').requestsCount, 4);
});
