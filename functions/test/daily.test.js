'use strict';
// A listing's daily figures, against a small in-memory stand-in for Firestore whose transactions
// run one after another, as Firestore serializes conflicting ones.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { FieldValue } = require('firebase-admin/firestore');
const { dayId, countView, countSave, countRequest, countAcceptance } = require('../lib/daily');
const { removeListingRecords } = require('../lib/erase');

function fakeDb() {
  const docs = new Map(); // path -> data
  // The increments the code uses are of 0 and 1.
  const applied = (old, value) => {
    if (!(value instanceof FieldValue)) return value;
    const step = [0, 1].find((n) => value.isEqual(FieldValue.increment(n)));
    assert.notEqual(step, undefined, 'unsupported field value');
    return (old ?? 0) + step;
  };
  const write = (path, data, merge) => {
    const next = merge ? { ...docs.get(path) } : {};
    for (const [key, value] of Object.entries(data)) next[key] = applied(next[key], value);
    docs.set(path, next);
  };
  const snapshot = (path) => ({
    id: path.split('/').pop(),
    exists: docs.has(path),
    data: () => docs.has(path) && { ...docs.get(path) },
    get: (key) => docs.get(path)?.[key],
  });
  let queue = Promise.resolve();
  const db = {
    /** How many of the next transactions fail without committing. */
    failures: 0,
    doc: (path) => ({ path }),
    runTransaction(body) {
      const run = queue.then(async () => {
        const writes = [];
        const get = async (ref) => {
          assert.equal(writes.length, 0, 'a transaction reads before it writes');
          return snapshot(ref.path);
        };
        const result = await body({
          get,
          getAll: (...refs) => Promise.all(refs.map(get)),
          set: (ref, data, options) => writes.push(() => write(ref.path, data, options?.merge)),
          update: (ref, data) => writes.push(() => write(ref.path, data, true)),
        });
        if (db.failures > 0) {
          db.failures -= 1;
          throw new Error('ABORTED');
        }
        writes.forEach((apply) => apply());
        return result;
      });
      queue = run.catch(() => {});
      return run;
    },
    put: (path, data) => docs.set(path, { ...data }),
    read: (path) => docs.get(path) && { ...docs.get(path) },
    paths: (prefix) => [...docs.keys()].filter((p) => p.startsWith(prefix)).sort(),
  };
  return db;
}

// Noon in Cairo on 30 November 2026.
const NOON = Date.UTC(2026, 10, 30, 10);
const HOUR = 3600000;

function withListing() {
  const db = fakeDb();
  db.put('properties/p', { landlordId: 'l', views: 7 });
  return db;
}
const figures = (db, day = '20261130') => db.read(`properties/p/dailyStats/${day}`);
const day = (over = {}) => ({ landlordId: 'l', views: 0, saves: 0, requests: 0, accepted: 0, ...over });

const view = (db, over = {}) => countView(db, { propertyId: 'p', uid: 's', eventId: 'v1', atMs: NOON, ...over });
const save = (db, over = {}) => countSave(db, { propertyId: 'p', uid: 's', eventId: 'f1', atMs: NOON, ...over });
const request = (db, over = {}) =>
  countRequest(db, { propertyId: 'p', uid: 's', eventId: 'b1', atMs: NOON, ...over });
const accept = (db, over = {}) =>
  countAcceptance(db, { propertyId: 'p', bookingId: 'b', uid: 's', atMs: NOON, ...over });

test('the day is the Cairo date, in winter and in summer', () => {
  assert.equal(dayId(Date.UTC(2026, 10, 30, 21, 59, 59)), '20261130');
  assert.equal(dayId(Date.UTC(2026, 10, 30, 22)), '20261201');
  assert.equal(dayId(Date.UTC(2026, 6, 10, 20, 59, 59)), '20260710');
  assert.equal(dayId(Date.UTC(2026, 6, 10, 21)), '20260711');
  assert.equal(dayId(Date.UTC(2026, 11, 31, 22)), '20270101');
});

test('things on either side of midnight in Cairo go to two days', async () => {
  const db = withListing();
  const midnight = Date.UTC(2026, 10, 30, 22);
  await view(db, { eventId: 'v1', atMs: midnight - 1 });
  await view(db, { uid: 's2', eventId: 'v2', atMs: midnight });
  assert.deepEqual(figures(db, '20261130'), day({ views: 1 }));
  assert.deepEqual(figures(db, '20261201'), day({ views: 1 }));
});

test('each figure is written with the landlord and every other figure', async () => {
  const db = withListing();
  await view(db);
  assert.deepEqual(figures(db), day({ views: 1 }));
  await save(db);
  await request(db);
  await accept(db);
  assert.deepEqual(figures(db), day({ views: 1, saves: 1, requests: 1, accepted: 1 }));
  // Of the listing itself only the requests are counted: its views and favourites are the apps'.
  assert.deepEqual(db.read('properties/p'), { landlordId: 'l', views: 7, requestsCount: 1 });
});

for (const [name, count, figure] of [['view', view, 'views'], ['save', save, 'saves'], ['request', request, 'requests']]) {
  test(`a ${name} delivered twice counts once, one after the other, at once, or after midnight`, async () => {
    const db = withListing();
    const both = await Promise.all([count(db), count(db)]);
    assert.deepEqual(both.sort(), [false, true]);
    assert.equal(await count(db), false);
    // A repeat carries the event's own time, however late it is handled.
    assert.equal(await count(db), false);
    assert.deepEqual(figures(db), day({ [figure]: 1 }));
    assert.deepEqual(db.paths('properties/p/dailyStats/'), ['properties/p/dailyStats/20261130']);
  });

  test(`a ${name} whose first attempt fails is counted by the retry`, async () => {
    const db = withListing();
    db.failures = 1;
    await assert.rejects(count(db), /ABORTED/);
    assert.equal(figures(db), undefined);
    assert.equal(await count(db), true);
    assert.deepEqual(figures(db), day({ [figure]: 1 }));
  });
}

test('the record of what was counted expires', async () => {
  const db = withListing();
  await view(db);
  await save(db);
  const records = db.paths('rateLimits/s/events/');
  assert.deepEqual(records, ['rateLimits/s/events/save_p_20261130', 'rateLimits/s/events/v1_daily']);
  for (const path of records) assert.ok(db.read(path).expireAt.toMillis() > Date.now(), path);
});

test('views and requests of different events each count', async () => {
  const db = withListing();
  await view(db, { eventId: 'v1' });
  await view(db, { uid: 's2', eventId: 'v2' });
  await request(db, { eventId: 'b1' });
  await request(db, { eventId: 'b2' });
  assert.deepEqual(figures(db), day({ views: 2, requests: 2 }));
  // Delivered again, it is not counted again.
  await request(db, { eventId: 'b2' });
  assert.deepEqual(figures(db), day({ views: 2, requests: 2 }));
});

test("a listing's requestsCount counts each student once, however often they ask", async () => {
  const db = withListing();
  // Asking, cancelling and asking again: every request is a new event.
  for (let i = 0; i < 5; i++) await request(db, { eventId: `b${i}`, atMs: NOON + i * 24 * HOUR });
  assert.equal(db.read('properties/p').requestsCount, 1);
  assert.deepEqual(db.read('listingRequesters/p__s'), { propertyId: 'p', studentId: 's' });
  // Two of another student's at once.
  await Promise.all([request(db, { uid: 's2', eventId: 'c1' }), request(db, { uid: 's2', eventId: 'c2' })]);
  assert.equal(db.read('properties/p').requestsCount, 2);
});

test("a late request of a deleted account raises no count and records nothing", async () => {
  const db = withListing();
  db.put('deletedAccounts/s', { deletedAt: 1 });
  await request(db);
  assert.equal(db.read('properties/p').requestsCount, undefined);
  assert.equal(db.read('listingRequesters/p__s'), undefined);
});

test('save, unsave and save again counts once that day; a later day and another student count', async () => {
  const db = withListing();
  assert.equal(await save(db, { eventId: 'f1' }), true);
  // Removing a save raises nothing here and takes nothing back; saving again is a new event.
  assert.equal(await save(db, { eventId: 'f2', atMs: NOON + HOUR }), false);
  assert.equal(await save(db, { eventId: 'f3', atMs: NOON + 2 * HOUR }), false);
  assert.deepEqual(figures(db), day({ saves: 1 }));
  assert.equal(await save(db, { uid: 's2', eventId: 'f4' }), true);
  assert.deepEqual(figures(db), day({ saves: 2 }));
  assert.equal(await save(db, { eventId: 'f5', atMs: NOON + 24 * HOUR }), true);
  assert.deepEqual(figures(db, '20261201'), day({ saves: 1 }));
});

test('a booking is counted as accepted once, however often it is accepted', async () => {
  const db = withListing();
  const both = await Promise.all([accept(db), accept(db)]);
  assert.deepEqual(both.sort(), [false, true]);
  // Rescheduled, and accepted again weeks later: its record is still there.
  assert.equal(await accept(db, { atMs: NOON + 30 * 24 * HOUR }), false);
  const kept = db.read('rateLimits/s/events/accepted_b').expireAt.toMillis();
  assert.ok(kept > Date.now() + 365 * 24 * HOUR, 'kept for over a year');
  assert.deepEqual(db.paths('properties/p/dailyStats/'), ['properties/p/dailyStats/20261130']);
  assert.deepEqual(figures(db), day({ accepted: 1 }));
  assert.equal(await accept(db, { bookingId: 'b2' }), true);
  assert.deepEqual(figures(db), day({ accepted: 2 }));
  // No booking is written: the last write of an accepted visit orders the accepts of its slot.
  assert.deepEqual(db.paths('bookings/'), []);
});

test('an accept whose first attempt fails is counted by the retry', async () => {
  const db = withListing();
  db.failures = 1;
  await assert.rejects(accept(db), /ABORTED/);
  assert.equal(figures(db), undefined);
  assert.equal(await accept(db), true);
  assert.deepEqual(figures(db), day({ accepted: 1 }));
});

test('nothing is written for a listing that is gone', async () => {
  const db = fakeDb();
  for (const count of [view, save, request, accept]) assert.equal(await count(db), false);
  assert.deepEqual(db.paths('properties/'), []);
});

test('a removed listing takes its daily figures and the record of who was counted with it', async () => {
  const removed = [];
  const asked = [];
  const empty = { select: () => empty, orderBy: () => empty, limit: () => empty, get: async () => ({ docs: [] }) };
  await removeListingRecords(
    {
      doc: () => ({ get: async () => ({ exists: false }) }),
      collection: (path) => ({ path, where: (field) => (asked.push(`${path}.${field}`), empty) }),
      recursiveDelete: async (ref) => removed.push(ref.path),
    },
    'p',
  );
  assert.ok(removed.includes('properties/p/dailyStats'));
  assert.ok(asked.includes('listingRequesters.propertyId'));
});
