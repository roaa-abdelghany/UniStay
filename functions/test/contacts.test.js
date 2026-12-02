'use strict';
// Contacts and the two contact backfill scripts, against a small stand-in for Firestore.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { recordContact, recordMessageContact, followRename } = require('../lib/contacts');
const phones = require('../scripts/backfill-contacts');
const stays = require('../scripts/backfill-stays');

/** An in-memory Firestore holding `seed` (path to data): what these writes and queries use. */
function fakeDb(seed) {
  const store = new Map(Object.entries(seed).map(([path, data]) => [path, { ...data }]));
  const writes = [];
  const snapshot = (path) => {
    const data = store.get(path);
    return {
      id: path.split('/').pop(),
      ref: ref(path),
      exists: data !== undefined,
      data: () => (data === undefined ? undefined : { ...data }),
      get: (field) => data?.[field],
    };
  };
  const set = (path, data) => {
    writes.push(path);
    store.set(path, { ...data });
  };
  const update = (path, patch) => {
    assert.ok(store.has(path), `update of a missing document: ${path}`);
    writes.push(path);
    store.set(path, { ...store.get(path), ...patch });
  };
  const ref = (path) => ({ path, get: async () => snapshot(path) });
  const query = (collection, filters) => ({
    where: (field, _, value) => query(collection, [...filters, [field, value]]),
    get: async () => ({
      docs: [...store.keys()]
        .filter((path) => path.startsWith(`${collection}/`) && path.split('/').length === 2)
        .filter((path) => filters.every(([field, value]) => store.get(path)[field] === value))
        .map(snapshot),
    }),
  });
  return {
    store,
    writes,
    doc: ref,
    collection: (name) => query(name, []),
    runTransaction: (body) =>
      body({
        get: async (r) => snapshot(r.path),
        set: (r, data) => set(r.path, data),
        update: (r, patch) => update(r.path, patch),
      }),
    batch: () => {
      const ops = [];
      return {
        update: (r, patch) => ops.push(() => update(r.path, patch)),
        commit: async () => ops.forEach((op) => op()),
      };
    },
  };
}

const people = {
  'users/ll1': { name: 'Hana' },
  'users/ll2': { name: 'Omar' },
  'users/s1': { name: 'Sara' },
  'users/s2': { name: 'Mona' },
};
const listings = {
  'properties/p1': { landlordId: 'll1', landlordName: 'Hana' },
  'properties/p2': { landlordId: 'll2', landlordName: 'Omar' },
};

test('a contact carries both profile names, and a repeat writes nothing', async () => {
  const db = fakeDb(people);
  assert.equal(await recordContact(db, { landlordId: 'll1', studentId: 's1' }), true);
  const contact = db.store.get('contacts/ll1__s1');
  assert.deepEqual(
    { ...contact, createdAt: 0 },
    { landlordId: 'll1', studentId: 's1', landlordName: 'Hana', studentName: 'Sara', createdAt: 0 },
  );
  assert.equal(await recordContact(db, { landlordId: 'll1', studentId: 's1' }), false);
  assert.equal(db.writes.length, 1);

  // A later one brings the names up to date and keeps the first moment.
  db.store.set('users/s1', { name: 'Sarah' });
  await recordContact(db, { landlordId: 'll1', studentId: 's1' });
  assert.equal(db.store.get('contacts/ll1__s1').studentName, 'Sarah');
  assert.equal(db.store.get('contacts/ll1__s1').createdAt, contact.createdAt);
});

test('no contact for a deleted account, a bad id or one person', async () => {
  const db = fakeDb({ ...people, 'deletedAccounts/s1': { deletedAt: 1 }, 'deletedAccounts/ll2': { deletedAt: 1 } });
  for (const pair of [
    { landlordId: 'll1', studentId: 's1' },
    { landlordId: 'll2', studentId: 's2' },
    { landlordId: 'll1', studentId: 'll1' },
    { landlordId: 'll1', studentId: 'a/b' },
    { landlordId: '', studentId: 's2' },
    { landlordId: 'll1', studentId: undefined },
  ]) {
    assert.equal(await recordContact(db, pair), false, JSON.stringify(pair));
  }
  assert.equal(db.writes.length, 0);
});

test("only a message to the listing's owner makes a contact", async () => {
  const db = fakeDb({ ...people, ...listings });
  const send = (propertyId, senderId, receiverId) => recordMessageContact(db, { propertyId, senderId, receiverId });
  // The owner's own message, which gives the student nothing to answer with: no reverse record.
  assert.equal(await send('p1', 'll1', 's1'), false);
  // About a listing that is not the receiver's, or is gone.
  assert.equal(await send('p2', 's1', 'll1'), false);
  assert.equal(await send('gone', 's1', 'll1'), false);
  assert.equal(await send('p1/x', 's1', 'll1'), false);
  assert.equal(db.writes.length, 0);

  assert.equal(await send('p1', 's1', 'll1'), true);
  assert.deepEqual(db.writes, ['contacts/ll1__s1']);
});

test('a rename reaches the contacts and the listings, and a suspended owner keeps the listing name', async () => {
  const db = fakeDb({
    ...people,
    ...listings,
    'contacts/ll1__s1': { landlordId: 'll1', studentId: 's1', landlordName: 'Hana', studentName: 'Sara' },
    'contacts/ll2__s1': { landlordId: 'll2', studentId: 's1', landlordName: 'Omar', studentName: 'Sara' },
  });
  db.store.set('users/ll1', { name: 'Hana Adel' });
  db.store.set('users/s1', { name: 'Sarah' });
  await followRename(db, 'll1');
  await followRename(db, 's1');
  assert.equal(db.store.get('properties/p1').landlordName, 'Hana Adel');
  assert.equal(db.store.get('properties/p2').landlordName, 'Omar');
  assert.equal(db.store.get('contacts/ll1__s1').landlordName, 'Hana Adel');
  assert.equal(db.store.get('contacts/ll1__s1').studentName, 'Sarah');
  assert.equal(db.store.get('contacts/ll2__s1').studentName, 'Sarah');
  const written = db.writes.length;
  await followRename(db, 'll1');
  assert.equal(db.writes.length, written);

  db.store.set('suspensions/ll2', { reason: 'x' });
  db.store.set('users/ll2', { name: 'Verified Office' });
  await followRename(db, 'll2');
  assert.equal(db.store.get('properties/p2').landlordName, 'Omar');
});

const withNumbers = {
  ...people,
  'properties/p1': { landlordId: 'll1', landlordName: 'Hana', landlordPhone: '0100' },
  // Already stored privately: the newer number is kept.
  'properties/p2': { landlordId: 'll2', landlordName: 'Old Name', landlordPhone: '0200' },
  'properties/p2/private/contact': { phone: '0299' },
  'properties/p3': { landlordId: 'll1', landlordName: 'Hana', landlordPhone: '' },
};

test('the phone backfill reports in a dry run and writes nothing', async () => {
  const db = fakeDb(withNumbers);
  assert.deepEqual(await phones.backfill(db, false), { listings: 3, phones: 2, alreadyStored: 1, names: 1 });
  assert.equal(db.writes.length, 0);
});

test('the phone backfill moves each number off its listing, once', async () => {
  const db = fakeDb(withNumbers);
  await phones.backfill(db, true);
  assert.deepEqual(db.store.get('properties/p1/private/contact'), { phone: '0100' });
  assert.deepEqual(db.store.get('properties/p2/private/contact'), { phone: '0299' });
  assert.equal(db.store.has('properties/p3/private/contact'), false);
  for (const id of ['p1', 'p2', 'p3']) assert.equal(db.store.get(`properties/${id}`).landlordPhone, '');
  assert.equal(db.store.get('properties/p2').landlordName, 'Omar');

  const written = db.writes.length;
  assert.deepEqual(await phones.backfill(db, true), { listings: 3, phones: 0, alreadyStored: 0, names: 0 });
  assert.equal(db.writes.length, written);
});

const booking = (propertyId, studentId, landlordId, status, date) =>
  ({ propertyId, studentId, landlordId, status, date });

const history = {
  ...people,
  ...listings,
  'users/s3': { name: 'Gone' },
  'deletedAccounts/s3': { deletedAt: 1 },
  'bookings/b1': booking('p1', 's1', 'll1', 'Accepted', '2026-10-05'),
  'bookings/b2': booking('p1', 's1', 'll1', 'Accepted', '2026-09-01'),
  'bookings/b3': booking('p2', 's1', 'll2', 'Pending', '2026-12-01'),
  'bookings/b4': booking('p2', 's3', 'll2', 'Accepted', '2026-10-01'),
  'bookings/b5': booking('gone', 's2', 'll1', 'Accepted', '2026-10-01'),
  'messages/m1': { propertyId: 'p2', senderId: 's2', receiverId: 'll2' },
  // The owner's own message makes no contact.
  'messages/m2': { propertyId: 'p1', senderId: 'll1', receiverId: 's2' },
  'messages/m3': { propertyId: 'gone', senderId: 's1', receiverId: 'll2' },
};

test('the stay backfill reports in a dry run and writes nothing', async () => {
  const db = fakeDb(history);
  assert.deepEqual(await stays.backfill(db, false), {
    bookings: 5,
    skippedBookings: 2,
    messages: 3,
    stays: { missing: 1, later: 0, present: 0 },
    // ll1 with s1 and s2 (their bookings), ll2 with s1 and s2.
    contacts: { missing: 4, present: 0 },
  });
  assert.equal(db.writes.length, 0);
});

test('the stay backfill writes the earliest stay and the contacts, once', async () => {
  const db = fakeDb(history);
  await stays.backfill(db, true);
  assert.deepEqual(db.store.get('stays/p1__s1'), {
    propertyId: 'p1', studentId: 's1', landlordId: 'll1', fromDay: 20260901,
  });
  assert.deepEqual([...db.store.keys()].filter((k) => k.startsWith('stays/')), ['stays/p1__s1']);
  assert.deepEqual(
    [...db.store.keys()].filter((k) => k.startsWith('contacts/')).sort(),
    ['contacts/ll1__s1', 'contacts/ll1__s2', 'contacts/ll2__s1', 'contacts/ll2__s2'],
  );
  assert.equal(db.store.get('contacts/ll2__s2').studentName, 'Mona');

  const written = db.writes.length;
  const again = await stays.backfill(db, true);
  assert.deepEqual(again.stays, { missing: 0, later: 0, present: 1 });
  assert.deepEqual(again.contacts, { missing: 0, present: 4 });
  assert.equal(db.writes.length, written);
});

test('the stay backfill moves a stay that starts too late, and never later', async () => {
  const db = fakeDb({
    ...history,
    'stays/p1__s1': { propertyId: 'p1', studentId: 's1', landlordId: 'll1', fromDay: 20261005 },
  });
  assert.deepEqual((await stays.backfill(db, true)).stays, { missing: 0, later: 1, present: 0 });
  assert.equal(db.store.get('stays/p1__s1').fromDay, 20260901);
  db.store.set('stays/p1__s1', { ...db.store.get('stays/p1__s1'), fromDay: 20260101 });
  await stays.backfill(db, true);
  assert.equal(db.store.get('stays/p1__s1').fromDay, 20260101);
});
