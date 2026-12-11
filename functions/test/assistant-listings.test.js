'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { CACHE_MS, FIELDS, listingCache } = require('../lib/assistant-listings');

function fakeDb(docs) {
  const db = { reads: 0, fail: false, selected: [] };
  const query = {
    select: (...fields) => ((db.selected = fields), query),
    limit: () => query,
    get: async () => {
      db.reads += 1;
      if (db.fail) throw new Error('unavailable');
      return { docs: docs.map((d) => ({ id: d.id, data: () => ({ title: d.title }) })) };
    },
  };
  db.collection = () => query;
  return db;
}

test('listings are read once for a while, then again', async () => {
  const db = fakeDb([{ id: 'a', title: 'A' }]);
  let at = 1000;
  const listings = listingCache(() => db, { now: () => at });
  const [first, second] = await Promise.all([listings(), listings()]);
  assert.deepEqual(first, [{ id: 'a', title: 'A' }]);
  assert.equal(second, first);
  at += CACHE_MS - 1;
  await listings();
  assert.equal(db.reads, 1);
  at += 1;
  await listings();
  assert.equal(db.reads, 2);
});

test('ten minutes of messages cost one read of the listings', async () => {
  const db = fakeDb([{ id: 'a', title: 'A' }]);
  let at = 0;
  const listings = listingCache(() => db, { now: () => at });
  for (; at < 10 * 60 * 1000; at += 1000) await listings();
  assert.equal(db.reads, 1);
});

test('a failed read is not remembered', async () => {
  const db = fakeDb([]);
  const listings = listingCache(() => db);
  db.fail = true;
  await assert.rejects(listings(), /unavailable/);
  db.fail = false;
  assert.deepEqual(await listings(), []);
  assert.equal(db.reads, 2);
});

test("no landlord's name, phone or id is read", async () => {
  const db = fakeDb([]);
  await listingCache(() => db)();
  assert.deepEqual(db.selected, FIELDS);
  assert.deepEqual(FIELDS.filter((f) => f.startsWith('landlord')), []);
});
