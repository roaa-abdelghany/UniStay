'use strict';
// The review-marker backfill against a small stand-in for Firestore and Auth.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { backfill } = require('../scripts/backfill-reviewers');
const { reviewerKey } = require('../lib/reviewers');

function fakeDb(reviews) {
  const markers = new Map();
  const db = {
    markers,
    collection: () => ({ get: async () => ({ docs: reviews.map((r) => ({ data: () => r })) }) }),
    doc: (path) => ({
      get: async () => ({ exists: markers.has(path) }),
      create: async (data) => {
        if (markers.has(path)) throw Object.assign(new Error('exists'), { code: 6 });
        markers.set(path, data);
      },
    }),
  };
  return db;
}

function fakeAuth(accounts) {
  return {
    getUser: async (uid) => {
      if (uid === 'u-bad') throw Object.assign(new Error('bad uid'), { code: 'auth/invalid-uid' });
      if (!accounts[uid]) throw Object.assign(new Error('no user'), { code: 'auth/user-not-found' });
      return accounts[uid];
    },
  };
}

const reviews = [
  { propertyId: 'p1', userId: 'u-ok' },
  { propertyId: 'p1', userId: 'u-unverified' },
  { propertyId: 'p1', userId: 'u-gone' },
  { propertyId: 'p/1', userId: 'u-ok' }, // a path cannot hold a slash
  { propertyId: 'p1', userId: '' },
  { propertyId: 'p1', userId: 'u-bad' }, // Auth refuses the id
  { propertyId: 'p2', userId: 'u-ok' },
  null, // a row that is not an object at all
];
const accounts = {
  'u-ok': { email: 'ok@cu.edu.eg', emailVerified: true },
  'u-unverified': { email: 'new@cu.edu.eg', emailVerified: false },
};

test('a dry run counts invalid rows and skips them, and writes nothing', async () => {
  const db = fakeDb(reviews);
  const totals = await backfill(db, fakeAuth(accounts), false);
  assert.deepEqual(totals, { reviews: 8, invalid: 4, noAccount: 1, unverified: 1, missing: 2, present: 0 });
  assert.equal(db.markers.size, 0);
});

test('applying writes a marker only for the verified authors, and a repeat changes nothing', async () => {
  const db = fakeDb(reviews);
  await backfill(db, fakeAuth(accounts), true);
  const key = reviewerKey('ok@cu.edu.eg');
  assert.deepEqual([...db.markers.keys()].sort(), [`properties/p1/reviewers/${key}`, `properties/p2/reviewers/${key}`].sort());
  assert.deepEqual(db.markers.get(`properties/p1/reviewers/${key}`), { uid: 'u-ok' });

  const again = await backfill(db, fakeAuth(accounts), true);
  assert.equal(again.present, 2);
  assert.equal(again.missing, 0);
  assert.equal(db.markers.size, 2);
});
