'use strict';
// Repeated and failed deliveries, against a small in-memory stand-in for Firestore.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { enforceLimit, countWithinLimit } = require('../lib/enforce');
const { decideBooking, decideListing } = require('../lib/outcomes');
const { withoutReview } = require('../lib/review');
const { LISTING_CAP } = require('../lib/listing');
const { markDone, claimDone } = require('../lib/events');
const { BLOCK_MS } = require('../lib/rate');

// The query filters the code uses: equality and 'in'.
function matches(actual, op, value) {
  if (op === 'in') return value.includes(actual);
  assert.equal(op, '==', `unsupported filter ${op}`);
  return actual === value;
}

function fakeDb() {
  const docs = new Map(); // path -> { data, createTime }
  let clock = 0;
  // Like a Firestore Timestamp: seconds and nanoseconds, and isEqual.
  // toMillis: the write's time in ms, as a Timestamp gives it (the clock here is a counter).
  const time = (n) => ({ n, seconds: n, nanoseconds: 0, toMillis: () => n, isEqual: (other) => !!other && other.n === n });
  const write = (path, data, merge = false) => {
    const old = docs.get(path);
    docs.set(path, {
      data: merge && old ? { ...old.data, ...data } : data,
      createTime: old ? old.createTime : time(++clock),
    });
  };
  const snapshot = (path) => {
    const doc = docs.get(path);
    return {
      id: path.split('/').pop(),
      ref: ref(path),
      exists: !!doc,
      createTime: doc && doc.createTime,
      data: () => doc && { ...doc.data },
      get: (key) => doc && doc.data[key],
    };
  };
  const query = (collection, filters = []) => ({
    where: (key, op, value) => query(collection, [...filters, [key, op, value]]),
    count: () => ({ aggregate: query(collection, filters) }),
    run: () =>
      [...docs.keys()]
        .filter((p) => p.startsWith(`${collection}/`) && !p.slice(collection.length + 1).includes('/'))
        .filter((p) => filters.every(([key, op, value]) => matches(docs.get(p).data[key], op, value)))
        .map(snapshot),
  });
  function ref(path) {
    return {
      path,
      id: path.split('/').pop(),
      collection: (name) => query(`${path}/${name}`),
      set: async (data, options) => write(path, data, options && options.merge),
    };
  }
  const db = {
    /** How many of the next transactions fail without committing, as under contention. */
    failures: 0,
    doc: ref,
    collection: (name) => query(name),
    // Transactions run one after another, as Firestore serializes conflicting ones.
    runTransaction: (body) => {
      const run = queue.then(() => runOnce(body));
      queue = run.catch(() => {});
      return run;
    },
    put: (path, data) => {
      docs.delete(path);
      write(path, data);
      return docs.get(path).createTime;
    },
    remove: (path) => docs.delete(path),
    read: (path) => docs.get(path) && docs.get(path).data,
  };
  let queue = Promise.resolve();
  async function runOnce(body) {
    const writes = [];
    const tx = {
      get: async (target) => {
        assert.equal(writes.length, 0, 'a transaction reads before it writes');
        if (target.aggregate) {
          const count = target.aggregate.run().length;
          return { data: () => ({ count }) };
        }
        if (target.run) return { docs: target.run() };
        return snapshot(target.path);
      },
      set: (r, data, options) => writes.push(() => write(r.path, data, options && options.merge)),
      update: (r, data) => writes.push(() => write(r.path, data, true)),
      create: (r, data) => {
        assert.equal(docs.has(r.path), false, `${r.path} already exists`);
        writes.push(() => write(r.path, data));
      },
      delete: (r) => writes.push(() => docs.delete(r.path)),
    };
    const result = await body(tx);
    if (db.failures > 0) {
      db.failures -= 1;
      throw new Error('ABORTED');
    }
    writes.forEach((apply) => apply());
    return result;
  }
  return db;
}

const used = (kind, count) => ({ counters: { [kind]: { start: Date.now(), count } } });

// A review by student s that is over the daily limit, as the trigger sees it.
function refusedReview(db) {
  db.put('rateLimits/s', used('review_day', 10));
  db.put('properties/p', { rating: 3, reviewCount: 2 });
  db.put('properties/p/reviewers/k', { uid: 's' });
  const createTime = db.put('reviews/p__s', { userId: 's', rating: 5 });
  const listing = db.doc('properties/p');
  return () =>
    enforceLimit(db, {
      uid: 's',
      kind: 'review',
      eventId: 'e1',
      offender: db.doc('reviews/p__s'),
      createTime,
      extraReads: [listing, listing.collection('reviewers').where('uid', '==', 's')],
      onRefused: (tx, [snap, markers]) => {
        markers.docs.forEach((m) => tx.delete(m.ref));
        const p = snap.data();
        tx.update(listing, withoutReview(p.rating, p.reviewCount, 5));
      },
    });
}

test('a refused review is removed and reversed once, however often it is delivered', async () => {
  const db = fakeDb();
  const deliver = refusedReview(db);
  for (let i = 0; i < 3; i++) assert.deepEqual(await deliver(), { allowed: false, done: true });
  assert.equal(db.read('reviews/p__s'), undefined);
  assert.equal(db.read('properties/p/reviewers/k'), undefined);
  assert.deepEqual(db.read('properties/p'), { rating: 1, reviewCount: 1 });
  assert.equal(db.read('rateLimits/s').counters.review_day.count, 11);
});

test('a delivery that fails changes nothing, and the retry enforces the limit', async () => {
  const db = fakeDb();
  const deliver = refusedReview(db);
  db.failures = 1;
  await assert.rejects(deliver(), /ABORTED/);
  assert.ok(db.read('reviews/p__s'));
  assert.equal(db.read('rateLimits/s').counters.review_day.count, 10);

  await deliver();
  assert.equal(db.read('reviews/p__s'), undefined);
  assert.equal(db.read('rateLimits/s').counters.review_day.count, 11);
});

test('a refusal deletes and reverses nothing once the document is gone or replaced', async () => {
  for (const change of [(db) => db.remove('reviews/p__s'), (db) => db.put('reviews/p__s', { userId: 's', rating: 1 })]) {
    const db = fakeDb();
    const deliver = refusedReview(db);
    change(db);
    const left = db.read('reviews/p__s');
    assert.equal((await deliver()).allowed, false);
    assert.deepEqual(db.read('reviews/p__s'), left);
    assert.deepEqual(db.read('properties/p'), { rating: 3, reviewCount: 2 });
    assert.equal(db.read('rateLimits/s').counters.review_day.count, 11);
  }
});

test('an accepted write delivered again after a block is neither counted nor deleted', async () => {
  const db = fakeDb();
  const createTime = db.put('messages/m', { senderId: 's' });
  const deliver = () =>
    enforceLimit(db, { uid: 's', kind: 'message', eventId: 'e1', offender: db.doc('messages/m'), createTime });
  assert.deepEqual(await deliver(), { allowed: true, done: false });
  db.put('rateLimits/s', { counters: {}, blockedUntil: Date.now() + 60_000 });
  assert.deepEqual(await deliver(), { allowed: true, done: false });
  await markDone(db, 's', 'e1');
  assert.deepEqual(await deliver(), { allowed: true, done: true });
  assert.ok(db.read('messages/m'));
  assert.deepEqual(db.read('rateLimits/s').counters, {});
});

test('a booking edit is counted once per event', async () => {
  const db = fakeDb();
  const count = (eventId) => countWithinLimit(db, { uid: 's', kind: 'bookingUpdate', eventId });
  assert.equal(await count('e1'), true);
  assert.equal(await count('e1'), true);
  assert.equal(await count('e2'), true);
  assert.equal(db.read('rateLimits/s').counters.bookingUpdate_hour.count, 2);
});

const newBooking = (over = {}) => ({
  studentId: 's',
  propertyId: 'p',
  kind: 'visit',
  date: '2030-01-10',
  status: 'Pending',
  updatedBy: 's',
  ...over,
});

function bookingRun(db, createTime, booking) {
  return () =>
    decideBooking(db, {
      eventId: 'e1',
      ref: db.doc('bookings/b'),
      createTime,
      booking,
      today: '2030-01-01',
    });
}

test('a booking judged valid stays so when a repeat finds the listing fully booked', async () => {
  const db = fakeDb();
  db.put('properties/p', { availability: 'Available' });
  const createTime = db.put('bookings/b', newBooking());
  const decide = bookingRun(db, createTime, newBooking());
  assert.deepEqual(await decide(), { result: 'valid' });

  db.put('properties/p', { availability: 'Fully Booked' });
  assert.deepEqual(await decide(), { result: 'valid' });
  assert.equal(db.read('bookings/b').status, 'Pending');
});

test('an invalid booking is cancelled once and a repeat reports the same reason', async () => {
  const db = fakeDb();
  db.put('properties/p', { availability: 'Fully Booked' });
  const createTime = db.put('bookings/b', newBooking());
  const decide = bookingRun(db, createTime, newBooking());
  const first = await decide();
  assert.deepEqual(first, { result: 'invalid', reason: 'full' });
  assert.equal(db.read('bookings/b').status, 'Cancelled');
  db.put('properties/p', { availability: 'Available' });
  assert.deepEqual(await decide(), first);
});

test('a booking that has moved on is not cancelled and nothing is announced', async () => {
  const db = fakeDb();
  db.put('properties/p', { availability: 'Fully Booked' });
  const createTime = db.put('bookings/b', newBooking());
  db.doc('bookings/b').set({ status: 'Accepted', updatedBy: 'landlord' }, { merge: true });
  assert.deepEqual(await bookingRun(db, createTime, newBooking())(), { result: 'skipped' });
  assert.equal(db.read('bookings/b').status, 'Accepted');
});

test('the listing over the cap stays "limit" on a repeat, after it has been deleted', async () => {
  const db = fakeDb();
  for (let i = 0; i < LISTING_CAP; i++) db.put(`properties/old${i}`, { landlordId: 'l' });
  const createTime = db.put('properties/new', { landlordId: 'l' });
  const decide = () =>
    decideListing(db, { uid: 'l', eventId: 'e1', ref: db.doc('properties/new'), createTime });
  assert.deepEqual(await decide(), { result: 'limit' });
  assert.equal(db.read('properties/new'), undefined);
  assert.deepEqual(await decide(), { result: 'limit' });
});

// Two requests made at once for the same listing: whichever is decided first, the later one is the
// duplicate and the earlier stands. Only active requests count, so a cancelled one never does.
test('of two requests made at once, the later is cancelled and the earlier stands, in either order', async () => {
  for (const order of [['first', 'second'], ['second', 'first']]) {
    const db = fakeDb();
    db.put('properties/p', { availability: 'Available' });
    const times = { first: db.put('bookings/first', newBooking()), second: db.put('bookings/second', newBooking()) };
    const decide = (id) =>
      decideBooking(db, {
        eventId: `e-${id}`,
        ref: db.doc(`bookings/${id}`),
        createTime: times[id],
        booking: newBooking(),
        today: '2030-01-01',
      });
    const results = {};
    for (const id of order) results[id] = await decide(id);
    assert.deepEqual(results.first, { result: 'valid' }, order.join(','));
    assert.deepEqual(results.second, { result: 'invalid', reason: 'duplicate' }, order.join(','));
    assert.equal(db.read('bookings/first').status, 'Pending');
    assert.equal(db.read('bookings/second').status, 'Cancelled');
  }
});

test('an earlier request that was cancelled does not make a later one a duplicate', async () => {
  const db = fakeDb();
  db.put('properties/p', { availability: 'Available' });
  db.put('bookings/old', newBooking({ status: 'Cancelled' }));
  const createTime = db.put('bookings/new', newBooking());
  const verdict = await decideBooking(db, {
    eventId: 'e1',
    ref: db.doc('bookings/new'),
    createTime,
    booking: newBooking(),
    today: '2030-01-01',
  });
  assert.deepEqual(verdict, { result: 'valid' });
});

test('of two listings created at once past the cap, only the newer is removed', async () => {
  const db = fakeDb();
  for (let i = 0; i < LISTING_CAP - 1; i++) db.put(`properties/old${i}`, { landlordId: 'l' });
  const t1 = db.put('properties/first', { landlordId: 'l' });
  const t2 = db.put('properties/second', { landlordId: 'l' });
  const run = (id, createTime, eventId) =>
    decideListing(db, { uid: 'l', eventId, ref: db.doc(`properties/${id}`), createTime });
  assert.deepEqual(await run('first', t1, 'e1'), { result: 'published' });
  assert.deepEqual(await run('second', t2, 'e2'), { result: 'limit' });
  assert.ok(db.read('properties/first'));
  assert.equal(db.read('properties/second'), undefined);
});

test('a claim is won by one caller only, even when two run at the same time', async () => {
  const db = fakeDb();
  const results = await Promise.all([claimDone(db, 's', 'e1'), claimDone(db, 's', 'e1')]);
  assert.deepEqual(results.sort(), [false, true]);
  assert.equal(await claimDone(db, 's', 'e1'), false);
  assert.equal(await claimDone(db, 's', 'e2'), true);
});

test('a message delivered before a block began is counted and kept, not refused by the block', async () => {
  const db = fakeDb();
  const createTime = db.put('messages/m', { senderId: 's' });
  db.put('rateLimits/s', { counters: {}, blockedUntil: Date.now() + BLOCK_MS });
  const r = await enforceLimit(db, {
    uid: 's', kind: 'message', eventId: 'e-old', offender: db.doc('messages/m'), createTime,
  });
  assert.deepEqual(r, { allowed: true, done: false });
  assert.ok(db.read('messages/m'));
  assert.equal(db.read('rateLimits/s').counters.message_minute.count, 1);
});

test('a message delivered after a block began is refused by it and removed', async () => {
  const db = fakeDb();
  db.put('rateLimits/s', { counters: {}, blockedUntil: Date.now() + BLOCK_MS });
  const createTime = db.put('messages/m', { senderId: 's' });
  createTime.toMillis = () => Date.now(); // written after the block began
  const r = await enforceLimit(db, {
    uid: 's', kind: 'message', eventId: 'e-new', offender: db.doc('messages/m'), createTime,
  });
  assert.deepEqual(r, { allowed: false, done: true });
  assert.equal(db.read('messages/m'), undefined);
});

test('a booking edit written before a block began still counts; one after it does not', async () => {
  const db = fakeDb();
  db.put('rateLimits/s', { counters: {}, blockedUntil: Date.now() + BLOCK_MS });
  const before = await countWithinLimit(db, { uid: 's', kind: 'bookingUpdate', eventId: 'e1', writtenAt: 1 });
  assert.equal(before, true);
  const after = await countWithinLimit(db, { uid: 's', kind: 'bookingUpdate', eventId: 'e2', writtenAt: Date.now() });
  assert.equal(after, false);
  assert.equal(db.read('rateLimits/s').counters.bookingUpdate_hour.count, 1);
});
