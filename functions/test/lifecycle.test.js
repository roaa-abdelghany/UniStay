'use strict';
// Beds, visit slots, stays, reschedules, listing removal and the featured mark, against an in-memory
// stand-in for Firestore whose transactions overlap: one that read something since changed runs again.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { decideAcceptance, releaseBed, releaseDeletedBed, releaseStay } = require('../lib/capacity');
const { unfeatureIfRewritten, uninspectIfRewritten } = require('../lib/listing');
const { decideReschedule } = require('../lib/outcomes');
const { cancelListingBookings, removeReviewReports } = require('../lib/erase');
const { syncVisibility } = require('../lib/visibility');
const { overLimits } = require('../lib/listing');
const { backfill } = require('../scripts/backfill-visibility');
const { FieldValue } = require('firebase-admin/firestore');

function matches(actual, op, value) {
  if (op === 'in') return value.includes(actual);
  assert.equal(op, '==', `unsupported filter ${op}`);
  return actual === value;
}

function fakeDb() {
  const docs = new Map(); // path -> { data, createTime, updateTime }
  let clock = 0;
  const time = () => {
    clock += 1;
    return { seconds: clock, nanoseconds: 0 };
  };
  const write = (path, data, { merge = false, at = time() } = {}) => {
    const old = docs.get(path);
    const next = merge && old ? { ...old.data, ...data } : { ...data };
    // A field written as FieldValue.delete() is removed.
    for (const [key, value] of Object.entries(next)) {
      if (value instanceof FieldValue && value.isEqual(FieldValue.delete())) delete next[key];
    }
    docs.set(path, {
      data: next,
      createTime: old ? old.createTime : at,
      updateTime: at,
    });
  };
  const snapshot = (path) => {
    const doc = docs.get(path);
    return {
      id: path.split('/').pop(),
      ref: ref(path),
      exists: !!doc,
      createTime: doc && doc.createTime,
      updateTime: doc && doc.updateTime,
      data: () => doc && { ...doc.data },
      get: (key) => doc && doc.data[key],
    };
  };
  // Results come in id order, which is the only order asked for.
  const query = (collection, filters = [], size = Infinity, after = '') => ({
    where: (key, op, value) => query(collection, [...filters, [key, op, value]], size, after),
    limit: (n) => query(collection, filters, n, after),
    select: () => query(collection, filters, size, after),
    orderBy: () => query(collection, filters, size, after),
    startAfter: (last) => query(collection, filters, size, last.ref.path),
    run: () =>
      [...docs.keys()]
        .filter((p) => p.startsWith(`${collection}/`) && !p.slice(collection.length + 1).includes('/'))
        .filter((p) => p > after)
        .filter((p) => filters.every(([key, op, value]) => matches(docs.get(p).data[key], op, value)))
        .sort()
        .slice(0, size)
        .map(snapshot),
    get: async () => ({ docs: query(collection, filters, size, after).run() }),
  });
  function ref(path) {
    return { path, id: path.split('/').pop(), get: async () => snapshot(path) };
  }
  // What a read saw, to tell at commit time whether it still holds.
  const seen = (target) =>
    JSON.stringify(
      (target.run ? target.run() : [snapshot(target.path)]).map((s) => [s.ref.path, s.exists, s.updateTime]),
    );
  const db = {
    doc: ref,
    collection: (name) => query(name),
    /** Transactions run again because another one changed what they had read. */
    conflicts: 0,
    async runTransaction(body) {
      for (let attempt = 0; attempt < 10; attempt++) {
        const reads = [];
        const writes = [];
        const get = async (target) => {
          assert.equal(writes.length, 0, 'a transaction reads before it writes');
          reads.push([target, seen(target)]);
          const found = target.run ? { docs: target.run() } : snapshot(target.path);
          // The answer arrives later, so transactions started together both read before either
          // commits.
          await new Promise((resolve) => setImmediate(resolve));
          return found;
        };
        const result = await body({
          get,
          getAll: (...targets) => Promise.all(targets.map(get)),
          set: (r, data, options) => writes.push([r.path, data, options && options.merge]),
          update: (r, data) => {
            assert.ok(docs.has(r.path), `${r.path} does not exist`);
            writes.push([r.path, data, true]);
          },
          delete: (r) => writes.push([r.path, null]),
        });
        if (reads.some(([target, then]) => seen(target) !== then)) {
          db.conflicts += 1;
          continue;
        }
        writes.forEach(([path, data, merge]) => (data ? write(path, data, { merge }) : docs.delete(path)));
        return result;
      }
      throw new Error('ABORTED');
    },
    put: (path, data) => {
      docs.delete(path);
      write(path, data);
    },
    /** Several documents written in one batch, so at the same instant. */
    putTogether: (entries) => {
      const at = time();
      for (const [path, data] of entries) write(path, data, { at });
    },
    change: (path, data) => write(path, data, { merge: true }),
    remove: (path) => docs.delete(path),
    read: (path) => docs.get(path) && { ...docs.get(path).data },
  };
  return db;
}

const listing = (over = {}) => ({ landlordId: 'l', availableBeds: 2, availability: 'Available', ...over });
const booking = (over = {}) => ({
  propertyId: 'p',
  studentId: 's',
  landlordId: 'l',
  kind: 'booking',
  date: '2026-12-10',
  timeSlot: 'Move-in',
  durationMonths: 9,
  status: 'Accepted',
  updatedBy: 'l',
  ...over,
});
const visit = (over = {}) => booking({ kind: 'visit', timeSlot: '10:00 AM', durationMonths: null, ...over });

/** The accept of booking `id`, as event `eventId` delivers it. */
const accept = (db, id, eventId = `accept-${id}`) =>
  decideAcceptance(db, { eventId, ref: db.doc(`bookings/${id}`), studentId: db.read(`bookings/${id}`)?.studentId ?? 's' });
const release = (db, id) => releaseBed(db, db.doc(`bookings/${id}`));
const bedsOf = (db, id = 'p') => {
  const p = db.read(`properties/${id}`);
  return [p.availableBeds, p.availability];
};
const stateOf = (db, id) => {
  const b = db.read(`bookings/${id}`);
  return [b.status, b.updatedBy];
};

// ---------------------------------------------------------------- move-ins

test('each accepted move-in takes one bed and marks the booking; the label follows the beds left', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 3 }));
  const expected = [[2, 'Available'], [1, 'Few spaces left'], [0, 'Fully Booked']];
  for (const [i, after] of expected.entries()) {
    db.put(`bookings/b${i}`, booking({ studentId: `s${i}` }));
    assert.deepEqual(await accept(db, `b${i}`), { result: 'accepted' });
    assert.deepEqual(bedsOf(db), after);
    assert.equal(db.read(`bookings/b${i}`).bedTaken, true);
    assert.deepEqual(stateOf(db, `b${i}`), ['Accepted', 'l']);
  }
});

test('an accept delivered twice, one after the other or at once, takes one bed', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 3 }));
  db.put('bookings/b', booking());
  const both = await Promise.all([accept(db, 'b', 'e1'), accept(db, 'b', 'e1')]);
  assert.deepEqual(both, [{ result: 'accepted' }, { result: 'accepted' }]);
  assert.deepEqual(await accept(db, 'b', 'e1'), { result: 'accepted' });
  assert.deepEqual(bedsOf(db), [2, 'Available']);
});

test('with no free bed the accept is turned into a rejection by the system, once', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 0, availability: 'Fully Booked' }));
  db.put('bookings/b', booking());
  for (let i = 0; i < 2; i++) {
    assert.deepEqual(await accept(db, 'b', 'e1'), { result: 'rejected', reason: 'full' });
  }
  assert.deepEqual(stateOf(db, 'b'), ['Rejected', 'system']);
  assert.equal(db.read('bookings/b').bedTaken, undefined);
  assert.deepEqual(bedsOf(db), [0, 'Fully Booked']);
});

test('two accepts racing for the last bed: one gets it, the other is rejected as full', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 1, availability: 'Few spaces left' }));
  db.putTogether([
    ['bookings/a', booking({ studentId: 's1' })],
    ['bookings/b', booking({ studentId: 's2' })],
  ]);
  const outcomes = await Promise.all([accept(db, 'a'), accept(db, 'b')]);
  assert.ok(db.conflicts > 0, 'the two transactions overlapped');
  assert.deepEqual(outcomes.map((o) => o.result).sort(), ['accepted', 'rejected']);
  assert.deepEqual(bedsOf(db), [0, 'Fully Booked']);
  const [won, lost] = outcomes[0].result === 'accepted' ? ['a', 'b'] : ['b', 'a'];
  assert.equal(db.read(`bookings/${won}`).bedTaken, true);
  assert.deepEqual(stateOf(db, lost), ['Rejected', 'system']);
  assert.equal(db.read(`bookings/${lost}`).bedTaken, undefined);
});

test('a listing its landlord marked full stays so when a bed is taken', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 2, availability: 'Fully Booked' }));
  db.put('bookings/b', booking());
  await accept(db, 'b');
  assert.deepEqual(bedsOf(db), [1, 'Fully Booked']);
});

test('an accept handled after the booking was withdrawn takes nothing', async () => {
  for (const status of ['Cancelled', 'Pending']) {
    const db = fakeDb();
    db.put('properties/p', listing());
    db.put('bookings/b', booking({ status, updatedBy: 's' }));
    assert.deepEqual(await accept(db, 'b'), { result: 'skipped' });
    assert.deepEqual(bedsOf(db), [2, 'Available']);
    assert.equal(db.read('bookings/b').bedTaken, undefined);
  }
});

test('an accept for a booking or a listing that is gone changes nothing', async () => {
  const db = fakeDb();
  db.put('bookings/b', booking());
  assert.deepEqual(await accept(db, 'b'), { result: 'skipped' });
  assert.deepEqual(stateOf(db, 'b'), ['Accepted', 'l']);
  assert.deepEqual(await accept(db, 'missing'), { result: 'skipped' });
});

// ---------------------------------------------------------------- giving beds back

test('a booking that leaves Accepted gives its bed back once, and the listing is no longer full', async () => {
  for (const status of ['Cancelled', 'Rejected', 'Pending']) {
    const db = fakeDb();
    db.put('properties/p', listing({ availableBeds: 1 }));
    db.put('bookings/b', booking());
    await accept(db, 'b', 'e1');
    db.change('bookings/b', { status });

    const both = await Promise.all([release(db, 'b'), release(db, 'b')]);
    assert.deepEqual(both.sort(), [false, true], status);
    assert.equal(await release(db, 'b'), false);
    assert.deepEqual(bedsOf(db), [1, 'Few spaces left']);
    assert.equal(db.read('bookings/b').bedTaken, false);
    // The accept delivered again, after all that.
    await accept(db, 'b', 'e1');
    assert.deepEqual(bedsOf(db), [1, 'Few spaces left']);
  }
});

test('a returned bed moves a listing off Fully Booked, and otherwise leaves its label', async () => {
  const cases = [
    [listing({ availableBeds: 0, availability: 'Fully Booked' }), [1, 'Few spaces left']],
    [listing({ availableBeds: 1, availability: 'Fully Booked' }), [2, 'Available']],
    [listing({ availableBeds: 1, availability: 'Few spaces left' }), [2, 'Few spaces left']],
    [listing({ availableBeds: 3 }), [4, 'Available']],
  ];
  for (const [before, after] of cases) {
    const db = fakeDb();
    db.put('properties/p', before);
    db.put('bookings/b', booking({ status: 'Cancelled', bedTaken: true }));
    await release(db, 'b');
    assert.deepEqual(bedsOf(db), after);
  }
});

test('accepted again before its release ran, a booking keeps its one bed', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 1 }));
  db.put('bookings/b', booking());
  await accept(db, 'b', 'e1');
  // Rescheduled and accepted again before the reschedule's event was handled.
  db.change('bookings/b', { status: 'Pending' });
  db.change('bookings/b', { status: 'Accepted' });
  assert.equal(await release(db, 'b'), false);
  assert.deepEqual(await accept(db, 'b', 'e3'), { result: 'accepted' });
  assert.deepEqual(bedsOf(db), [0, 'Fully Booked']);
});

test('only a marked booking gives a bed back, and a removed listing only loses the mark', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('bookings/plain', booking({ status: 'Cancelled' }));
  assert.equal(await release(db, 'plain'), false);
  assert.equal(await release(db, 'missing'), false);
  assert.deepEqual(bedsOf(db), [2, 'Available']);

  db.put('bookings/orphan', booking({ propertyId: 'gone', status: 'Cancelled', bedTaken: true }));
  assert.equal(await release(db, 'orphan'), true);
  assert.equal(db.read('bookings/orphan').bedTaken, false);
  assert.equal(db.read('properties/gone'), undefined);
});

test('a deleted booking gives its bed back once, however often the deletion is delivered', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 0, availability: 'Fully Booked' }));
  const deleted = booking({ bedTaken: true });
  const deliver = () => releaseDeletedBed(db, { eventId: 'del1', booking: deleted });
  const both = await Promise.all([deliver(), deliver()]);
  assert.deepEqual(both.sort(), [false, true]);
  assert.equal(await deliver(), false);
  assert.deepEqual(bedsOf(db), [1, 'Few spaces left']);

  assert.equal(await releaseDeletedBed(db, { eventId: 'del2', booking: booking({ bedTaken: false }) }), false);
  assert.equal(await releaseDeletedBed(db, { eventId: 'del3', booking: booking() }), false);
  assert.deepEqual(bedsOf(db), [1, 'Few spaces left']);
});

// ---------------------------------------------------------------- visit slots

test('two visit accepts for one slot, written at the same instant: exactly one stands', async () => {
  for (const order of [['a', 'b'], ['b', 'a']]) {
    const db = fakeDb();
    db.put('properties/p', listing());
    db.putTogether([
      ['bookings/a', visit({ studentId: 's1' })],
      ['bookings/b', visit({ studentId: 's2' })],
    ]);
    const outcomes = await Promise.all(order.map((id) => accept(db, id)));
    assert.deepEqual(outcomes.map((o) => o.result).sort(), ['accepted', 'rejected']);
    assert.deepEqual(stateOf(db, 'a'), ['Accepted', 'l']);
    assert.deepEqual(stateOf(db, 'b'), ['Rejected', 'system']);
    assert.deepEqual(outcomes.find((o) => o.result === 'rejected'), { result: 'rejected', reason: 'slot' });
    // A visit takes no bed.
    assert.deepEqual(bedsOf(db), [2, 'Available']);
  }
});

test('the visit accepted first keeps the slot, whichever event is handled first', async () => {
  for (const order of [['z-first', 'a-second'], ['a-second', 'z-first']]) {
    const db = fakeDb();
    db.put('properties/p', listing());
    db.put('bookings/z-first', visit({ studentId: 's1' }));
    db.put('bookings/a-second', visit({ studentId: 's2' }));
    for (const id of order) await accept(db, id);
    assert.deepEqual(stateOf(db, 'z-first'), ['Accepted', 'l'], order.join());
    assert.deepEqual(stateOf(db, 'a-second'), ['Rejected', 'system'], order.join());
  }
});

test('a rejected slot clash delivered twice answers the same', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('bookings/held', visit({ studentId: 's1' }));
  db.put('bookings/late', visit({ studentId: 's2' }));
  for (let i = 0; i < 2; i++) {
    assert.deepEqual(await accept(db, 'late', 'e1'), { result: 'rejected', reason: 'slot' });
  }
});

test('another day, time or listing, a closed visit or a move-in does not hold the slot', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('bookings/day', visit({ date: '2026-12-11' }));
  db.put('bookings/time', visit({ timeSlot: '11:00 AM' }));
  db.put('bookings/place', visit({ propertyId: 'other' }));
  db.put('bookings/pending', visit({ status: 'Pending' }));
  db.put('bookings/cancelled', visit({ status: 'Cancelled' }));
  db.put('bookings/movein', booking({ timeSlot: '10:00 AM' }));
  db.put('bookings/b', visit({ studentId: 's2' }));
  assert.deepEqual(await accept(db, 'b'), { result: 'accepted' });
  assert.deepEqual(stateOf(db, 'b'), ['Accepted', 'l']);
});

// ---------------------------------------------------------------- stays

const stayOf = (db, student = 's', property = 'p') => db.read(`stays/${property}__${student}`);
/** What releaseStay does about the student's stay when a booking changes on `today`. */
const releaseOn = (db, today = '2026-12-01') => releaseStay(db, { propertyId: 'p', studentId: 's', today });

/** Puts the visit `id` in the database, with `over`, and delivers its accept. */
async function accepted(db, id, over = {}) {
  db.put(`bookings/${id}`, visit(over));
  return accept(db, id);
}

test('an accepted visit or move-in gives the student a stay from its date', async () => {
  for (const request of [visit(), booking()]) {
    const db = fakeDb();
    db.put('properties/p', listing());
    db.put('bookings/b', request);
    await accept(db, 'b', 'e1');
    await accept(db, 'b', 'e1');
    assert.deepEqual(stayOf(db), { propertyId: 'p', studentId: 's', landlordId: 'l', fromDay: 20261210 });
  }
});

test('a stay keeps the earliest day, in whichever order the bookings are accepted', async () => {
  for (const order of [['2026-12-10', '2027-02-01'], ['2027-02-01', '2026-12-10']]) {
    const db = fakeDb();
    db.put('properties/p', listing());
    for (const [i, date] of order.entries()) await accepted(db, `b${i}`, { date, timeSlot: `0${i + 1}:00 PM` });
    assert.equal(stayOf(db).fromDay, 20261210, order.join());
  }
});

test('an accept that is refused or comes too late gives no stay', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 0, availability: 'Fully Booked' }));
  db.put('bookings/full', booking());
  assert.deepEqual(await accept(db, 'full'), { result: 'rejected', reason: 'full' });
  assert.equal(stayOf(db), undefined);

  db.put('bookings/held', visit({ studentId: 'other' }));
  assert.deepEqual(await accepted(db, 'clash'), { result: 'rejected', reason: 'slot' });
  assert.equal(stayOf(db), undefined);

  assert.deepEqual(await accepted(db, 'withdrawn', { status: 'Cancelled' }), { result: 'skipped' });
  assert.deepEqual(await accepted(db, 'nowhere', { propertyId: 'removed' }), { result: 'skipped' });
  assert.equal(stayOf(db), undefined);
  assert.equal(stayOf(db, 's', 'removed'), undefined);
});

test('a booking without a real date gives no stay', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  assert.deepEqual(await accepted(db, 'b', { date: '2026-02-31' }), { result: 'accepted' });
  assert.equal(stayOf(db), undefined);
});

test('a stay still ahead goes when no accepted booking is left', async () => {
  for (const status of ['Cancelled', 'Rejected', 'Pending', null]) {
    const db = fakeDb();
    db.put('properties/p', listing());
    await accepted(db, 'b');
    if (status) db.change('bookings/b', { status });
    else db.remove('bookings/b');
    // Delivered twice at once, and once more.
    assert.deepEqual((await Promise.all([releaseOn(db), releaseOn(db)])).sort(), [false, true], `${status}`);
    assert.equal(await releaseOn(db), false);
    assert.equal(stayOf(db), undefined);
    // The accept delivered again, after all that.
    await accept(db, 'b');
    assert.equal(stayOf(db), undefined);
  }
});

test('a stay whose day has come is kept when its booking is cancelled or deleted', async () => {
  for (const today of ['2026-12-10', '2027-01-01']) {
    const db = fakeDb();
    db.put('properties/p', listing());
    await accepted(db, 'b');
    db.change('bookings/b', { status: 'Cancelled' });
    assert.equal(await releaseOn(db, today), false);
    db.remove('bookings/b');
    assert.equal(await releaseOn(db, today), false);
    assert.equal(stayOf(db).fromDay, 20261210);
  }
});

test('a stay still ahead moves to the first accepted booking that is left', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  await accepted(db, 'first', { date: '2026-12-05' });
  await accepted(db, 'second', { date: '2027-02-01' });
  await accepted(db, 'third', { date: '2027-01-15', timeSlot: '11:00 AM' });
  db.change('bookings/first', { status: 'Cancelled' });
  assert.equal(await releaseOn(db), true);
  assert.equal(stayOf(db).fromDay, 20270115);
  assert.equal(await releaseOn(db), false);
  // Cancelling a later one changes nothing.
  db.change('bookings/second', { status: 'Cancelled' });
  assert.equal(await releaseOn(db), false);
  assert.equal(stayOf(db).fromDay, 20270115);
});

test('releasing never makes a stay, nor moves one earlier: only an accept that was judged does', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  // Accepted, but its own event (which may yet refuse it) has not run.
  db.put('bookings/unjudged', visit({ date: '2026-12-01' }));
  assert.equal(await releaseOn(db), false);
  assert.equal(stayOf(db), undefined);

  await accepted(db, 'b', { timeSlot: '11:00 AM' });
  db.change('bookings/b', { status: 'Cancelled' });
  await releaseOn(db);
  assert.equal(stayOf(db).fromDay, 20261210);
  // Refused after all.
  db.change('bookings/unjudged', { status: 'Rejected' });
  assert.equal(await releaseOn(db), true);
  assert.equal(stayOf(db), undefined);
});

test("releasing leaves another student's and another listing's stays alone", async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('properties/other', listing());
  await accepted(db, 'theirs', { studentId: 't', timeSlot: '11:00 AM' });
  await accepted(db, 'elsewhere', { propertyId: 'other' });
  assert.equal(await releaseOn(db), false);
  assert.ok(stayOf(db, 't'));
  assert.ok(stayOf(db, 's', 'other'));
});

// ---------------------------------------------------------------- reschedules

const TODAY = '2026-12-01';
const NOON = 12 * 60;

/** A student's pending booking as just rescheduled, and the delivery of that change. */
function rescheduled(db, over = {}, id = 'b') {
  const after = visit({ status: 'Pending', updatedBy: 's', ...over });
  db.put(`bookings/${id}`, after);
  return (eventId = 'r1') =>
    decideReschedule(db, { eventId, ref: db.doc(`bookings/${id}`), booking: after, today: TODAY, minutes: NOON });
}

test('a reschedule to a past day or an earlier time today is cancelled by the system', async () => {
  for (const over of [{ date: '2026-11-30' }, { date: '2026-02-31' }, { date: TODAY, timeSlot: '11:00 AM' }]) {
    const db = fakeDb();
    db.put('properties/p', listing());
    assert.deepEqual(await rescheduled(db, over)(), { result: 'invalid', reason: 'past' });
    assert.deepEqual(stateOf(db, 'b'), ['Cancelled', 'system']);
  }
});

test('a reschedule to a later time today stands', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  assert.deepEqual(await rescheduled(db, { date: TODAY, timeSlot: '01:00 PM' })(), { result: 'valid' });
  assert.deepEqual(stateOf(db, 'b'), ['Pending', 's']);
});

test('a reschedule on a full or removed listing is cancelled', async () => {
  for (const stored of [listing({ availability: 'Fully Booked' }), null]) {
    const db = fakeDb();
    if (stored) db.put('properties/p', stored);
    assert.deepEqual(await rescheduled(db)(), { result: 'invalid', reason: 'full' });
    assert.deepEqual(stateOf(db, 'b'), ['Cancelled', 'system']);
  }
});

test('a reschedule that duplicates an accepted or earlier request is cancelled', async () => {
  for (const status of ['Pending', 'Accepted']) {
    const db = fakeDb();
    db.put('properties/p', listing());
    db.put('bookings/earlier', visit({ status, timeSlot: '03:00 PM' }));
    assert.deepEqual(await rescheduled(db)(), { result: 'invalid', reason: 'duplicate' });
    assert.deepEqual(stateOf(db, 'earlier'), [status, 'l']);
  }
  // A stay under way is still a current request.
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('bookings/stay', booking({ date: '2026-09-01' }));
  assert.deepEqual(await rescheduled(db, { kind: 'booking' })(), { result: 'invalid', reason: 'duplicate' });
});

test('a later request still pending does not cancel a reschedule', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  const deliver = rescheduled(db);
  db.put('bookings/later', visit({ status: 'Pending', updatedBy: 's' }));
  assert.deepEqual(await deliver(), { result: 'valid' });
});

test("rescheduling the stay that holds the last bed is valid once its bed is back", async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availableBeds: 1 }));
  db.put('bookings/b', booking());
  await accept(db, 'b');
  const deliver = rescheduled(db, { kind: 'booking', timeSlot: 'Move-in', date: '2027-01-10', bedTaken: true });
  assert.equal(await release(db, 'b'), true);
  assert.deepEqual(await deliver(), { result: 'valid' });
  assert.deepEqual(bedsOf(db), [1, 'Few spaces left']);
});

test('a reschedule delivered twice is judged once, on the first delivery', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ availability: 'Fully Booked' }));
  const deliver = rescheduled(db);
  assert.deepEqual(await Promise.all([deliver(), deliver()]), [
    { result: 'invalid', reason: 'full' },
    { result: 'invalid', reason: 'full' },
  ]);
  // The listing has room again by the time of a third delivery.
  db.put('properties/p', listing());
  assert.deepEqual(await deliver(), { result: 'invalid', reason: 'full' });

  const other = fakeDb();
  other.put('properties/p', listing());
  const valid = rescheduled(other);
  assert.deepEqual(await valid(), { result: 'valid' });
  other.put('properties/p', listing({ availability: 'Fully Booked' }));
  assert.deepEqual(await valid(), { result: 'valid' });
  assert.deepEqual(stateOf(other, 'b'), ['Pending', 's']);
});

test('a reschedule since changed again, answered or deleted is left to that change', async () => {
  for (const later of [{ date: '2026-12-20' }, { timeSlot: '05:00 PM' }, { status: 'Accepted', updatedBy: 'l' }, null]) {
    const db = fakeDb();
    db.put('properties/p', listing({ availability: 'Fully Booked' }));
    const deliver = rescheduled(db);
    if (later) db.change('bookings/b', later);
    else db.remove('bookings/b');
    assert.deepEqual(await deliver(), { result: 'skipped' });
    if (later) assert.notEqual(db.read('bookings/b').status, 'Cancelled');
  }
});

test("a reschedule keeps clear of the edit limit's record of the same event", async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  await rescheduled(db)('e9');
  assert.equal(db.read('rateLimits/s/events/e9'), undefined);
  assert.deepEqual(db.read('rateLimits/s/events/e9_reschedule').outcome, { result: 'valid' });
});

// ---------------------------------------------------------------- listing removal

/** Cancels the removed listing's bookings, recording who was to be told. */
async function remove(db, tell = () => {}) {
  const told = [];
  await cancelListingBookings(db, 'p', async (id, b) => {
    await tell(id, b);
    told.push([id, b.status]);
  });
  return told;
}

function removedListing() {
  const db = fakeDb();
  db.put('bookings/pending', visit({ status: 'Pending', updatedBy: 's' }));
  db.put('bookings/accepted', booking({ bedTaken: true }));
  db.put('bookings/rejected', visit({ status: 'Rejected' }));
  db.put('bookings/cancelled', visit({ status: 'Cancelled', updatedBy: 's' }));
  db.put('bookings/elsewhere', visit({ propertyId: 'other', status: 'Pending' }));
  return db;
}

test('a removed listing cancels its pending and accepted bookings and tells each once', async () => {
  const db = removedListing();
  assert.deepEqual(await remove(db), [['accepted', 'Accepted'], ['pending', 'Pending']]);
  assert.deepEqual(stateOf(db, 'pending'), ['Cancelled', 'system']);
  assert.deepEqual(stateOf(db, 'accepted'), ['Cancelled', 'system']);
  assert.deepEqual(stateOf(db, 'rejected'), ['Rejected', 'l']);
  assert.deepEqual(stateOf(db, 'cancelled'), ['Cancelled', 's']);
  assert.deepEqual(stateOf(db, 'elsewhere'), ['Pending', 'l']);
  // Delivered again.
  assert.deepEqual(await remove(db), []);
});

test('a notice that fails leaves its booking open for the retry', async () => {
  const db = removedListing();
  await assert.rejects(
    remove(db, (id) => {
      if (id === 'pending') throw new Error('unavailable');
    }),
    /unavailable/,
  );
  assert.deepEqual(stateOf(db, 'pending'), ['Pending', 's']);
  assert.deepEqual(await remove(db), [['pending', 'Pending']]);
});

test('a booking closed while its notice was sent keeps who closed it', async () => {
  const db = removedListing();
  await remove(db, (id) => {
    if (id === 'pending') db.change('bookings/pending', { status: 'Cancelled', updatedBy: 's' });
  });
  assert.deepEqual(stateOf(db, 'pending'), ['Cancelled', 's']);
});

test('more bookings than one page are all cancelled', async () => {
  const db = fakeDb();
  for (let i = 0; i < 450; i++) db.put(`bookings/b${i}`, visit({ status: 'Pending' }));
  assert.equal((await remove(db)).length, 450);
  assert.equal(db.collection('bookings').where('status', '==', 'Cancelled').run().length, 450);
});

test('a listing that exists keeps its bookings', async () => {
  const db = removedListing();
  db.put('properties/p', listing());
  assert.deepEqual(await remove(db), []);
  assert.deepEqual(stateOf(db, 'pending'), ['Pending', 's']);
});

// ---------------------------------------------------------------- reports on a removed review

const reviewReport = (over = {}) => ({
  reviewId: 'p__a',
  propertyId: 'p',
  authorId: 'a',
  reporterId: 'r1',
  text: 'Rude words.',
  status: 'open',
  ...over,
});
const reportIds = (db) =>
  db.collection('reviewReports').run().map((d) => d.id);

test('a removed review takes every report on it, resolved ones too, and no other', async () => {
  const db = fakeDb();
  db.put('reviewReports/p__a__r1', reviewReport());
  db.put('reviewReports/p__a__r2', reviewReport({ reporterId: 'r2', status: 'resolved' }));
  db.put('reviewReports/p__b__r1', reviewReport({ reviewId: 'p__b', authorId: 'b' }));
  await removeReviewReports(db, 'p__a');
  assert.deepEqual(reportIds(db), ['p__b__r1']);
  // Delivered again, it finds nothing.
  await removeReviewReports(db, 'p__a');
  assert.deepEqual(reportIds(db), ['p__b__r1']);
});

test('a late run keeps the reports on the review now stored under the same id', async () => {
  const db = fakeDb();
  // The reported review was deleted and its author wrote another, which was reported too.
  db.put('reviews/p__a', { propertyId: 'p', userId: 'a', comment: 'A new review.' });
  db.put('reviewReports/p__a__r1', reviewReport());
  db.put('reviewReports/p__a__r2', reviewReport({ reporterId: 'r2', text: 'A new review.' }));
  await removeReviewReports(db, 'p__a');
  assert.deepEqual(reportIds(db), ['p__a__r2']);
});

test('more reports than one page are all removed', async () => {
  const db = fakeDb();
  for (let i = 0; i < 450; i++) db.put(`reviewReports/p__a__r${i}`, reviewReport({ reporterId: `r${i}` }));
  await removeReviewReports(db, 'p__a');
  assert.deepEqual(reportIds(db), []);
});

// ---------------------------------------------------------------- the featured mark

const featured = (over = {}) =>
  listing({
    title: 'Flat', address: '1 St', area: 'Dokki', university: 'Cairo University, Giza',
    lat: 30.03, lng: 31.21, description: 'Bright.', monthlyRent: 3000, featured: true, ...over,
  });

/** A change to a stored listing, and the delivery of that change. */
function edited(db, change, before = featured()) {
  db.put('properties/p', before);
  db.change('properties/p', change);
  const after = db.read('properties/p');
  return (eventId = 'u1') => unfeatureIfRewritten(db, { eventId, ref: db.doc('properties/p'), before, after });
}

test('a featured listing whose title or place changes is no longer featured', async () => {
  const changes = [
    { title: 'Another Flat' },
    { address: '2 St' },
    { university: 'Ain Shams University' },
    { lat: 30.05 },
    { lng: 31.3 },
  ];
  for (const change of changes) {
    const db = fakeDb();
    assert.equal(await edited(db, change)(), true, Object.keys(change).join());
    assert.equal(db.read('properties/p').featured, false);
  }
  // A pin added to a listing that had none.
  const db = fakeDb();
  const { lat, lng, ...noPin } = featured();
  assert.equal(await edited(db, { lat, lng }, noPin)(), true);
});

test('other edits leave the featured mark, and so does saving the same values', async () => {
  const changes = [
    { description: 'Brighter.', monthlyRent: 3500 },
    { availableBeds: 1, availability: 'Few spaces left' },
    { views: 4, favoritesCount: 1 },
    // The app's save of an older listing, whose area was not the first part of its address.
    { area: '1 St', monthlyRent: 3500 },
    { title: 'Flat', address: '1 St', lat: 30.03 },
  ];
  for (const change of changes) {
    const db = fakeDb();
    assert.equal(await edited(db, change)(), false, Object.keys(change).join());
    assert.equal(db.read('properties/p').featured, true);
  }
  const db = fakeDb();
  assert.equal(await edited(db, { title: 'Another' }, featured({ featured: false }))(), false);
});

test('a change delivered again does not undo an administrator featuring the listing again', async () => {
  const db = fakeDb();
  const deliver = edited(db, { title: 'Another Flat' });
  assert.deepEqual((await Promise.all([deliver(), deliver()])).sort(), [false, true]);
  db.change('properties/p', { featured: true });
  assert.equal(await deliver(), false);
  assert.equal(db.read('properties/p').featured, true);
});

test('a listing removed before its change is handled is not written back', async () => {
  const db = fakeDb();
  const deliver = edited(db, { title: 'Another Flat' });
  db.remove('properties/p');
  assert.equal(await deliver(), false);
  assert.equal(db.read('properties/p'), undefined);
});

// ---------------------------------------------------------------- the inspection mark

const MARK = { date: '2026-11-20', note: 'Visited.', at: 1000 };
const inspected = (over = {}) => featured({ featured: false, inspection: { ...MARK }, ...over });

/** A change to a stored inspected listing, and the delivery of that change to the mark. */
function inspectedEdit(db, change, before = inspected()) {
  db.put('properties/p', before);
  db.change('properties/p', change);
  const after = db.read('properties/p');
  return (eventId = 'u1') => uninspectIfRewritten(db, { eventId, ref: db.doc('properties/p'), before, after });
}

const markOf = (db) => db.read('properties/p').inspection;

test('an inspected listing whose title or place changes loses the mark', async () => {
  const changes = [
    { title: 'Another Flat' },
    { address: '2 St' },
    { university: 'Ain Shams University' },
    { lat: 30.05 },
    { lng: 31.3 },
  ];
  for (const change of changes) {
    const db = fakeDb();
    assert.equal(await inspectedEdit(db, change)(), true, Object.keys(change).join());
    assert.equal('inspection' in db.read('properties/p'), false);
    assert.equal(db.read('properties/p').title, change.title ?? 'Flat');
  }
  // A pin added to a listing that had none, and one taken away.
  const { lat, lng, ...noPin } = inspected();
  const added = fakeDb();
  assert.equal(await inspectedEdit(added, { lat, lng }, noPin)(), true);
  const removed = fakeDb();
  assert.equal(await inspectedEdit(removed, { lat: null, lng: null })(), true);
});

test('other edits leave the inspection mark, and so does saving the same values', async () => {
  const changes = [
    { description: 'Brighter.', monthlyRent: 3500, photos: ['x'] },
    { availableBeds: 1, availability: 'Few spaces left' },
    { views: 4, favoritesCount: 1, featured: true },
    { area: '1 St', monthlyRent: 3500 },
    { title: 'Flat', address: '1 St', lat: 30.03 },
  ];
  for (const change of changes) {
    const db = fakeDb();
    assert.equal(await inspectedEdit(db, change)(), false, Object.keys(change).join());
    assert.deepEqual(markOf(db), MARK);
  }
  // A listing that was never inspected is not touched.
  const { inspection, ...plain } = inspected();
  const db = fakeDb();
  assert.equal(await inspectedEdit(db, { title: 'Another' }, plain)(), false);
});

test('a mark written together with the title is not an owner rewriting an inspected listing', async () => {
  // Only the Admin SDK can write both at once (the demo data written again, for one).
  const { inspection, ...plain } = inspected({ title: 'Edited' });
  const db = fakeDb();
  assert.equal(await inspectedEdit(db, { title: 'Flat', inspection: MARK }, plain)(), false);
  assert.deepEqual(markOf(db), MARK);
});

test('a mark recorded after the rewrite stays, even with the same day and note', async () => {
  for (const later of [{ ...MARK, at: 2000 }, { ...MARK, note: 'Seen again.' }]) {
    const db = fakeDb();
    const deliver = inspectedEdit(db, { title: 'Another Flat' });
    // The administrator inspects the new listing before the owner's change is handled.
    db.change('properties/p', { inspection: later });
    assert.equal(await deliver(), false);
    assert.deepEqual(markOf(db), later);
  }
});

test('a change delivered again does not remove a mark recorded since', async () => {
  const db = fakeDb();
  const deliver = inspectedEdit(db, { title: 'Another Flat' });
  assert.deepEqual((await Promise.all([deliver(), deliver()])).sort(), [false, true]);
  db.change('properties/p', { inspection: MARK });
  assert.equal(await deliver(), false);
  assert.deepEqual(markOf(db), MARK);
});

test('a listing that is both featured and inspected loses both marks', async () => {
  const db = fakeDb();
  db.put('properties/p', inspected({ featured: true }));
  const before = db.read('properties/p');
  db.change('properties/p', { title: 'Another Flat' });
  const change = { eventId: 'u1', ref: db.doc('properties/p'), before, after: db.read('properties/p') };
  assert.equal(await unfeatureIfRewritten(db, change), true);
  assert.equal(await uninspectIfRewritten(db, change), true);
  assert.equal(db.read('properties/p').featured, false);
  assert.equal('inspection' in db.read('properties/p'), false);
});

test('an inspected listing removed before its change is handled is not written back', async () => {
  const db = fakeDb();
  const deliver = inspectedEdit(db, { title: 'Another Flat' });
  db.remove('properties/p');
  assert.equal(await deliver(), false);
  assert.equal(db.read('properties/p'), undefined);
});

// ---------------------------------------------------------------- listings hidden from students

const hiddenOf = (db, ...ids) => ids.map((id) => db.read(`properties/${id}`).hidden);
const badgeOf = (db, ...ids) => ids.map((id) => db.read(`properties/${id}`).landlordVerified);
/** What a run of syncVisibility says it did. */
const counts = (over = {}) => ({ hidden: 0, shown: 0, verified: 0, unverified: 0, unchanged: 0, ...over });
const suspend = (db, uid = 'l') => db.put(`suspensions/${uid}`, { reason: 'x', adminId: 'a', createdAt: 1 });
const verdict = (db, status, uid = 'l') => db.put(`verifications/${uid}`, { role: 'landlord', status });

/** Two listings of landlord `l`, one saved before there was such a field, and one of another's. */
function homes() {
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('properties/q', listing({ hidden: false }));
  db.put('properties/other', listing({ landlordId: 'm' }));
  return db;
}

test('a suspension hides every listing of the landlord, and lifting it shows them again', async () => {
  const db = homes();
  suspend(db);
  assert.deepEqual(await syncVisibility(db, 'l'), counts({ hidden: 2 }));
  assert.deepEqual(hiddenOf(db, 'p', 'q', 'other'), [true, true, undefined]);
  // Nothing else about the listing changes.
  assert.deepEqual(db.read('properties/p'), { ...listing(), hidden: true });

  db.remove('suspensions/l');
  assert.deepEqual(await syncVisibility(db, 'l'), counts({ shown: 2 }));
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [false, false]);
});

test('a withdrawn approval hides the listings, and approving again shows them', async () => {
  const db = homes();
  verdict(db, 'revoked');
  await syncVisibility(db, 'l');
  assert.deepEqual(hiddenOf(db, 'p', 'q', 'other'), [true, true, undefined]);
  verdict(db, 'approved');
  await syncVisibility(db, 'l');
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [false, false]);
});

test('an expired approval hides the listings, and approving again shows them', async () => {
  const db = homes();
  verdict(db, 'expired');
  await syncVisibility(db, 'l');
  assert.deepEqual(hiddenOf(db, 'p', 'q', 'other'), [true, true, undefined]);
  verdict(db, 'approved');
  await syncVisibility(db, 'l');
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [false, false]);
});

test('never having been approved hides nothing, and writes nothing', async () => {
  // An approval adds the badge, tested below.
  for (const status of [null, 'pending', 'resubmit', 'rejected']) {
    const db = homes();
    if (status) verdict(db, status);
    assert.deepEqual(await syncVisibility(db, 'l'), counts({ unchanged: 2 }), String(status));
    assert.deepEqual(hiddenOf(db, 'p', 'q'), [undefined, false]);
  }
});

test('with both causes the listings are shown only when neither holds', async () => {
  for (const [first, second] of [['suspension', 'approval'], ['approval', 'suspension']]) {
    const db = homes();
    suspend(db);
    verdict(db, 'revoked');
    await syncVisibility(db, 'l');
    const lift = { suspension: () => db.remove('suspensions/l'), approval: () => verdict(db, 'approved') };
    lift[first]();
    await syncVisibility(db, 'l');
    assert.deepEqual(hiddenOf(db, 'p', 'q'), [true, true], `${first} lifted`);
    lift[second]();
    await syncVisibility(db, 'l');
    assert.deepEqual(hiddenOf(db, 'p', 'q'), [false, false], `${second} lifted`);
  }
});

test('visibility is safe to repeat, and a late run follows the records as they are now', async () => {
  const db = homes();
  suspend(db);
  await syncVisibility(db, 'l');
  assert.deepEqual(await syncVisibility(db, 'l'), counts({ unchanged: 2 }));
  // The suspension was lifted before the run it caused came again.
  db.remove('suspensions/l');
  await syncVisibility(db, 'l');
  await syncVisibility(db, 'l');
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [false, false]);
});

test('a record changed while a run is under way makes it run again, so the newer answer stands', async () => {
  const db = homes();
  suspend(db);
  const first = syncVisibility(db, 'l');
  // The transaction has read the suspension and not yet written.
  await new Promise((resolve) => setImmediate(resolve));
  db.remove('suspensions/l');
  const second = syncVisibility(db, 'l');
  await Promise.all([first, second]);
  assert.ok(db.conflicts > 0, 'the run overlapped the change');
  assert.deepEqual(hiddenOf(db, 'p', 'q').map((h) => h === true), [false, false]);
});

test('a listing removed meanwhile is not written back, and a dry run writes nothing', async () => {
  const db = homes();
  suspend(db);
  assert.deepEqual(await syncVisibility(db, 'l', { apply: false }), counts({ hidden: 2 }));
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [undefined, false]);
  const run = syncVisibility(db, 'l');
  db.remove('properties/p');
  await run;
  assert.equal(db.read('properties/p'), undefined);
  assert.equal(db.read('properties/q').hidden, true);
  // An account without listings, and a listing that names no landlord.
  assert.deepEqual(await syncVisibility(db, 'nobody'), counts());
  assert.deepEqual(await syncVisibility(db, undefined), counts());
});

test('more listings than one transaction takes are all hidden', async () => {
  const db = fakeDb();
  for (let i = 0; i < 950; i++) db.put(`properties/p${i}`, listing());
  suspend(db);
  assert.equal((await syncVisibility(db, 'l')).hidden, 950);
  assert.equal(db.read('properties/p949').hidden, true);
});

test('the backfill reports first, then hides for suspended and revoked accounts and shows stale marks', async () => {
  const db = fakeDb();
  db.put('properties/s', listing({ landlordId: 'suspended' }));
  db.put('properties/r', listing({ landlordId: 'revoked' }));
  db.put('properties/stale', listing({ landlordId: 'restored', hidden: true }));
  db.put('properties/fine', listing({ landlordId: 'fine' }));
  suspend(db, 'suspended');
  verdict(db, 'revoked', 'revoked');
  verdict(db, 'approved', 'fine');
  // No approval here is without an end, so none is dated (see verification.test.js).
  const expected = { dated: 0, accounts: 4, ...counts({ hidden: 2, shown: 1, verified: 1 }) };
  assert.deepEqual(await backfill(db, false), expected);
  assert.deepEqual(hiddenOf(db, 's', 'r', 'stale', 'fine'), [undefined, undefined, true, undefined]);
  assert.deepEqual(await backfill(db, true), expected);
  assert.deepEqual(hiddenOf(db, 's', 'r', 'stale', 'fine'), [true, true, false, undefined]);
  // Again: nothing left to do.
  assert.deepEqual(badgeOf(db, 's', 'r', 'stale', 'fine'), [undefined, undefined, undefined, true]);
  assert.deepEqual(await backfill(db, true), { dated: 0, accounts: 3, ...counts({ unchanged: 3 }) });
});

test('an approval gives the listings the verified badge, and every end of it takes the badge off', async () => {
  const db = homes();
  verdict(db, 'approved');
  assert.deepEqual(await syncVisibility(db, 'l'), counts({ verified: 2 }));
  assert.deepEqual(badgeOf(db, 'p', 'q', 'other'), [true, true, undefined]);
  assert.deepEqual(await syncVisibility(db, 'l'), counts({ unchanged: 2 }));

  for (const status of ['pending', 'resubmit', 'rejected', 'revoked', 'expired']) {
    verdict(db, status);
    await syncVisibility(db, 'l');
    assert.deepEqual(badgeOf(db, 'p', 'q'), [false, false], status);
    verdict(db, 'approved');
    await syncVisibility(db, 'l');
    assert.deepEqual(badgeOf(db, 'p', 'q'), [true, true], `approved after ${status}`);
  }

  suspend(db);
  await syncVisibility(db, 'l');
  assert.deepEqual(badgeOf(db, 'p', 'q'), [false, false]);
  db.remove('suspensions/l');
  db.remove('verifications/l');
  await syncVisibility(db, 'l');
  assert.deepEqual(badgeOf(db, 'p', 'q'), [false, false]);
});

test('a lapsed approval, or one of another role, gives no badge; one still running does', async () => {
  const now = 1_000_000;
  for (const [record, badge] of [
    [{ role: 'landlord', status: 'approved', expiresAt: now + 1 }, true],
    [{ role: 'landlord', status: 'approved', expiresAt: 0 }, true],
    [{ role: 'landlord', status: 'approved', expiresAt: now }, false],
    [{ role: 'student', status: 'approved' }, false],
  ]) {
    const db = homes();
    db.put('verifications/l', record);
    await syncVisibility(db, 'l', { now });
    assert.equal(db.read('properties/p').landlordVerified === true, badge, JSON.stringify(record));
  }
});

test('the backfill takes the badge off the listings of an account that has no approval', async () => {
  const db = fakeDb();
  db.put('properties/p', listing({ landlordVerified: true }));
  assert.deepEqual(await backfill(db, true), { dated: 0, accounts: 1, ...counts({ unverified: 1 }) });
  assert.deepEqual(badgeOf(db, 'p'), [false]);
});

test('the mark does not count against a listing in the size check', () => {
  assert.deepEqual(overLimits({ title: 'Flat', hidden: true }), []);
});

test('the free-from day is a known field and must be a real yyyy-mm-dd day in the size check', () => {
  assert.deepEqual(overLimits({ title: 'Flat', availableFrom: '2027-09-15' }), []);
  assert.deepEqual(overLimits({ title: 'Flat', availableFrom: null }), []);
  for (const bad of ['soon', '2027-13-01', '2027-1-5', '2027-09-32', 20270915]) {
    assert.deepEqual(overLimits({ title: 'Flat', availableFrom: bad }), ['availableFrom'], String(bad));
  }
});

test('nothing the functions write counts against a listing in the size check', async () => {
  // As lib/visibility.js writes a listing, and what lib/daily.js counts on it.
  const db = homes();
  db.put('verifications/l', { role: 'landlord', status: 'approved' });
  await syncVisibility(db, 'l');
  const listing = (await db.doc('properties/p').get()).data();
  assert.equal(listing.landlordVerified, true);
  assert.deepEqual(overLimits({ ...listing, requestsCount: 3 }), []);
});

test('the backfill dates approved students who have no end, and hides for expired approvals', async () => {
  const db = homes();
  verdict(db, 'expired');
  db.put('verifications/s', { role: 'student', status: 'approved' });
  const expected = { dated: 1, accounts: 1, ...counts({ hidden: 2 }) };
  const now = Date.UTC(2027, 0, 15);
  assert.deepEqual(await backfill(db, false, now), expected);
  assert.equal(db.read('verifications/s').expiresAt, undefined);
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [undefined, false]);
  assert.deepEqual(await backfill(db, true, now), expected);
  assert.equal(db.read('verifications/s').expiresAt, Date.UTC(2027, 8, 30, 21));
  assert.deepEqual(hiddenOf(db, 'p', 'q'), [true, true]);
});

test('an accept for a hidden listing is turned into a rejection: no bed, no stay', async () => {
  for (const request of [booking(), visit()]) {
    const db = fakeDb();
    db.put('properties/p', listing({ hidden: true }));
    db.put('bookings/b', request);
    for (let i = 0; i < 2; i++) {
      assert.deepEqual(await accept(db, 'b', 'e1'), { result: 'rejected', reason: 'unavailable' });
    }
    assert.deepEqual(stateOf(db, 'b'), ['Rejected', 'system']);
    assert.equal(db.read('bookings/b').bedTaken, undefined);
    assert.deepEqual(bedsOf(db), [2, 'Available']);
    assert.equal(db.read('stays/p__s'), undefined);
  }
});

test('a booking accepted before its listing was hidden stays, however often its event comes', async () => {
  const db = fakeDb();
  db.put('properties/p', listing());
  db.put('bookings/b', booking());
  await accept(db, 'b', 'e1');
  db.change('properties/p', { hidden: true });
  assert.deepEqual(await accept(db, 'b', 'e1'), { result: 'accepted' });
  assert.deepEqual(stateOf(db, 'b'), ['Accepted', 'l']);
  assert.equal(db.read('bookings/b').bedTaken, true);
});

test('a reschedule for a hidden listing is cancelled by the system', async () => {
  for (const [hidden, expected] of [[true, 'Cancelled'], [false, 'Pending']]) {
    const db = fakeDb();
    db.put('properties/p', listing({ hidden }));
    const moved = visit({ status: 'Pending', updatedBy: 's' });
    db.put('bookings/b', moved);
    const deliver = () =>
      decideReschedule(db, {
        eventId: 'r1', ref: db.doc('bookings/b'), booking: moved, today: '2026-12-01', minutes: 0,
      });
    const outcome = hidden ? { result: 'invalid', reason: 'unavailable' } : { result: 'valid' };
    assert.deepEqual(await deliver(), outcome);
    assert.equal(db.read('bookings/b').status, expected);
    assert.deepEqual(await deliver(), outcome);
  }
});
