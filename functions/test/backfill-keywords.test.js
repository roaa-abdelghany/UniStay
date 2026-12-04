'use strict';
// The keyword backfill against a small stand-in for Firestore.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { backfill } = require('../scripts/backfill-keywords');
const { keywordsFor } = require('../lib/text');

function fakeDb(listings) {
  const docs = new Map(Object.entries(listings));
  const writes = [];
  const snapshot = (id) => ({ id, ref: { id }, exists: docs.has(id), data: () => docs.get(id) });
  const query = (after, size) => ({
    orderBy: () => query(after, size),
    limit: (n) => query(after, n),
    startAfter: (last) => query(last.id, size),
    get: async () => ({
      docs: [...docs.keys()].sort().filter((id) => after === null || id > after).slice(0, size).map(snapshot),
    }),
  });
  return {
    docs,
    writes,
    collection: (name) => {
      assert.equal(name, 'properties');
      return query(null, Infinity);
    },
    runTransaction: async (run) => run({
      get: async (ref) => snapshot(ref.id),
      update: (ref, data) => {
        writes.push([ref.id, Object.keys(data)]);
        docs.set(ref.id, { ...docs.get(ref.id), ...data });
      },
    }),
  };
}

const fields = {
  title: 'شقة الأندلس', area: 'المهندسين', address: '١٢ شارع الأندلس', university: 'Cairo University, Giza', type: 'Apartment',
};
const current = keywordsFor(Object.values(fields));

const listings = () => ({
  // Saved with the words as typed only.
  old: { ...fields, keywords: ['الأندلس', 'شقة'], monthlyRent: 3000 },
  // Saved before listings had keywords.
  none: { ...fields },
  done: { ...fields, keywords: current },
  odd: { title: 7, keywords: 'x' },
});

test('a dry run counts the listings to rewrite and writes nothing', async () => {
  const db = fakeDb(listings());
  assert.deepEqual(await backfill(db, false, 3), { listings: 4, stale: 3, current: 1, gone: 0 });
  assert.deepEqual(db.writes, []);
});

test('applying writes only the keywords, over every page, and a repeat changes nothing', async () => {
  const db = fakeDb(listings());
  await backfill(db, true, 3);
  assert.deepEqual(db.writes.sort(), [['none', ['keywords']], ['odd', ['keywords']], ['old', ['keywords']]]);
  assert.deepEqual(db.docs.get('old').keywords, current);
  assert.equal(db.docs.get('old').monthlyRent, 3000);
  assert.ok(db.docs.get('old').keywords.includes('اندلس'));
  assert.deepEqual(db.docs.get('odd').keywords, []);

  assert.deepEqual(await backfill(db, true, 2), { listings: 4, stale: 0, current: 4, gone: 0 });
  assert.equal(db.writes.length, 3);
});
