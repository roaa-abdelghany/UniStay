// Rules added with the server-side security fixes: deleted accounts, message reports, booking dates
// and ids, message times and receivers, a blocked listing owner, and one-step view counts.
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { ref, uploadBytes } from 'firebase/storage';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  deleteField,
  doc,
  getCountFromServer,
  getDoc,
  getDocs,
  increment,
  limit,
  orderBy,
  query,
  setDoc,
  where,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import {
  DAY_MS,
  HOUR,
  authFor,
  bookingDoc,
  dayFromNow,
  makeEnv,
  messageDoc,
  reviewDoc,
  seedBaseline,
  signUpBatch,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const unverified = (uid) =>
  env.authenticatedContext(uid, { email: `${uid}@cu.edu.eg`, email_verified: false }).firestore();
const blockUntil = (uid, ms) =>
  withDb(env, (d) => setDoc(doc(d, 'rateLimits', uid), { blockedUntil: Timestamp.fromMillis(ms), counters: {} }));

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
});

describe('deleted accounts (item 1)', () => {
  it('deletedAccounts: nobody reads or writes the record from the client, the owner included', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'deletedAccounts', 's9'), { deletedAt: 1 }));
    await assertFails(getDoc(doc(db('s9'), 'deletedAccounts', 's9')));
    await assertFails(getDoc(doc(db('admin1'), 'deletedAccounts', 's9')));
    await assertFails(setDoc(doc(db('s9'), 'deletedAccounts', 's8'), { deletedAt: 1 }));
  });

  it('users: a profile cannot be created while its deletedAccounts record exists, even by a signed-in session', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'deletedAccounts', 's9'), { deletedAt: 1 }));
    await assertFails(signUpBatch(db('s9'), 's9', 'student'));
  });

  it('users: a profile can be created for an account that was never deleted', async () => {
    await assertSucceeds(signUpBatch(db('s8'), 's8', 'student'));
  });
});

describe('message reports (item 4)', () => {
  const report = (over = {}) => ({
    messageId: 'm1',
    reporterId: 'll1',
    senderId: 's1',
    text: 'Is it still available?',
    reason: 'Spam',
    status: 'open',
    createdAt: Date.now(),
    ...over,
  });
  // The message the landlord received from student s1 (messageDoc's defaults).
  beforeEach(async () => {
    await withDb(env, (d) => setDoc(doc(d, 'messages', 'm1'), messageDoc()));
  });
  const file = (uid, over = {}, id = `m1__${uid}`) => setDoc(doc(db(uid), 'messageReports', id), report(over));

  it('reports: the receiver of a message files a report at messageId__uid', async () => {
    await assertSucceeds(file('ll1'));
  });

  it('reports: the sender cannot report their own message, and the id must name the reporter', async () => {
    await assertFails(file('s1', { reporterId: 's1' }));
    await assertFails(file('ll1', {}, 'm1__s1'));
    await assertFails(file('ll1', { reporterId: 's1' }));
  });

  it("reports: senderId and text must be the stored message's", async () => {
    await assertFails(file('ll1', { senderId: 's2' }));
    await assertFails(file('ll1', { text: 'Something else' }));
    await assertFails(file('ll1', { messageId: 'nope' }, 'nope__ll1'));
  });

  it('reports: the fields are fixed, the reason is 1..200 characters, the report is open and timed now', async () => {
    await assertFails(file('ll1', { extra: 1 }));
    await assertFails(file('ll1', { reason: '' }));
    await assertFails(file('ll1', { reason: 'x'.repeat(201) }));
    await assertFails(file('ll1', { status: 'resolved' }));
    await assertFails(file('ll1', { createdAt: Date.now() + 2 * HOUR }));
  });

  it('reports: an unverified or blocked receiver cannot file', async () => {
    await assertFails(setDoc(doc(unverified('ll1'), 'messageReports', 'm1__ll1'), report()));
    await blockUntil('ll1', Date.now() + HOUR);
    await assertFails(file('ll1'));
  });

  it('reports: only admins read, resolve or delete message reports', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'messageReports', 'm1__ll1'), report()));
    const ref = (uid) => doc(db(uid), 'messageReports', 'm1__ll1');
    await assertFails(getDoc(ref('ll1')));
    await assertSucceeds(getDoc(ref('admin1')));
    await assertFails(updateDoc(ref('ll1'), { status: 'resolved' }));
    await assertFails(updateDoc(ref('admin1'), { text: 'changed', status: 'resolved' }));
    await assertSucceeds(updateDoc(ref('admin1'), { status: 'resolved' }));
    await assertFails(deleteDoc(ref('ll1')));
    await assertSucceeds(deleteDoc(ref('admin1')));
  });
});

describe('booking dates and ids (items 5e, 5f)', () => {
  const create = (over, id = 'bx') => setDoc(doc(db('s2'), 'bookings', id), bookingDoc(over));

  it('bookings: a date must be a yyyy-mm-dd in the 2000s with a real month and day shape', async () => {
    for (const date of ['1999-01-01', '2100-01-01', '2030-13-01', '2030-00-10', '2030-01-32', '2030-1-01', '2030-01-1']) {
      await assertFails(create({ date }));
    }
    await assertSucceeds(create({ date: '2030-02-28' }));
  });

  it('bookings: a reschedule must also carry such a date', async () => {
    const b1 = (uid, over) => updateDoc(doc(db(uid), 'bookings', 'b1'), { updatedBy: uid, ...over });
    await assertFails(b1('s1', { date: '2030-13-01' }));
    await assertFails(b1('s1', { date: '1999-01-01' }));
    await assertSucceeds(b1('s1', { date: dayFromNow(9) }));
  });

  it('bookings: a propertyId or landlordId that is not one path segment is refused', async () => {
    await assertFails(create({ propertyId: 'p1/x' }));
    await assertFails(create({ landlordId: 'll1/x' }));
  });
});

// `bedTaken` says a booking holds one of its listing's beds. Only the functions write it: a client
// that could would free a bed it never held, or keep one for good.
describe('bed marks and bed counts (P1-2)', () => {
  const b1 = (uid, change) => updateDoc(doc(db(uid), 'bookings', 'b1'), { updatedBy: uid, ...change });
  const seedB1 = (fields) => withDb(env, (d) => updateDoc(doc(d, 'bookings', 'b1'), fields));

  it('bookings: a new request cannot carry a bed mark', async () => {
    for (const bedTaken of [true, false]) {
      await assertFails(setDoc(doc(db('s2'), 'bookings', 'bm'), bookingDoc({ bedTaken })));
    }
  });

  it('bookings: neither party can add a bed mark, with an answer or on its own', async () => {
    await assertFails(b1('s1', { bedTaken: true }));
    await assertFails(b1('s1', { status: 'Cancelled', bedTaken: true }));
    await assertFails(b1('ll1', { bedTaken: true }));
    await assertFails(b1('ll1', { status: 'Accepted', bedTaken: true }));
  });

  it('bookings: neither party can clear or remove a bed mark', async () => {
    await seedB1({ status: 'Accepted', bedTaken: true, updatedBy: 'll1' });
    for (const bedTaken of [false, deleteField()]) {
      await assertFails(b1('s1', { status: 'Cancelled', bedTaken }));
      await assertFails(b1('ll1', { status: 'Rejected', bedTaken }));
    }
    // Nor by writing the whole document again without it.
    let stored;
    await withDb(env, async (d) => {
      stored = (await getDoc(doc(d, 'bookings', 'b1'))).data();
    });
    const { bedTaken, ...rest } = stored;
    await assertFails(setDoc(doc(db('s1'), 'bookings', 'b1'), { ...rest, status: 'Cancelled', updatedBy: 's1' }));
  });

  it('bookings: a booking that holds a bed can still be cancelled, rescheduled or rejected', async () => {
    const held = { status: 'Accepted', bedTaken: true, updatedBy: 'll1' };
    for (const [uid, change] of [
      ['s1', { status: 'Cancelled' }],
      ['s1', { status: 'Pending', date: dayFromNow(9) }],
      ['ll1', { status: 'Rejected' }],
      ['ll1', { status: 'Cancelled' }],
    ]) {
      await seedB1(held);
      await assertSucceeds(b1(uid, change));
    }
  });

  it('bookings: a bed mark does not let a closed request be revived', async () => {
    await seedB1({ status: 'Rejected', bedTaken: true, updatedBy: 'system' });
    await assertFails(b1('ll1', { status: 'Accepted' }));
    await assertFails(b1('s1', { status: 'Pending', date: dayFromNow(9) }));
  });

  it("properties: only the owner marks a listing available with a free bed", async () => {
    await withDb(env, (d) =>
      updateDoc(doc(d, 'properties', 'p1'), { availability: 'Fully Booked', availableBeds: 0 }),
    );
    const free = (uid) =>
      updateDoc(doc(db(uid), 'properties', 'p1'), { availability: 'Available', availableBeds: 1 });
    await assertFails(free('s1'));
    await assertFails(free('ll2'));
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { availableBeds: 5 }));
    await assertSucceeds(free('ll1'));
  });
});

describe('messages: receiver and send time (items 5e, 5i)', () => {
  it('messages: a receiver id that is not one path segment is refused', async () => {
    await assertFails(
      setDoc(doc(db('s1'), 'messages', 'mx'), messageDoc({ receiverId: 'll1/x', participants: ['s1', 'll1/x'] })),
    );
  });

  it('messages: a message stamped more than a day ago is refused; one from an hour ago is fine', async () => {
    await assertFails(setDoc(doc(db('s1'), 'messages', 'mo'), messageDoc({ createdAt: Date.now() - 2 * DAY_MS })));
    await assertSucceeds(setDoc(doc(db('s1'), 'messages', 'mh'), messageDoc({ createdAt: Date.now() - HOUR })));
  });
});

describe('listing owner who is blocked (item 5h)', () => {
  it('properties: a blocked owner cannot edit the listing; an unblocked one still can', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { title: 'Renamed' }));
    await blockUntil('ll1', Date.now() + HOUR);
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { title: 'Again' }));
  });
});

describe('view counter (item 7)', () => {
  it('views: the counter cannot be bumped twice in one batch, and then does not move', async () => {
    const d = db('s1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p1', 'viewedBy', 's1'), {});
    batch.update(doc(d, 'properties', 'p1'), { views: increment(1) });
    batch.update(doc(d, 'properties', 'p1'), { views: increment(1) });
    await assertFails(batch.commit());
    let snap;
    await env.withSecurityRulesDisabled(async (c) => {
      snap = await getDoc(doc(c.firestore(), 'properties', 'p1'));
    });
    if (snap.get('views') !== 0) throw new Error(`the counter moved: ${JSON.stringify(snap.data())}`);
  });
});

describe('property photos: landlord role and block (item 3)', () => {
  const st = (uid) => env.authenticatedContext(uid, authFor(uid)).storage();
  const jpeg = { contentType: 'image/jpeg' };
  const photo = (uid, name) => uploadBytes(ref(st(uid), `property_photos/${uid}/${name}`), new Uint8Array(16), jpeg);

  it('photos: a student cannot upload into their own folder, a landlord still can', async () => {
    await assertFails(photo('s1', 'student.jpg'));
    await assertSucceeds(photo('ll1', 'landlord.jpg'));
  });

  it('photos: a blocked landlord cannot upload until the block expires', async () => {
    await blockUntil('ll1', Date.now() + HOUR);
    await assertFails(photo('ll1', 'blocked.jpg'));
  });
});

describe('review reports (S1)', () => {
  const report = (over = {}) => ({
    reviewId: 'p1__s1',
    propertyId: 'p1',
    authorId: 's1',
    reporterId: 's2',
    text: 'Nice place.',
    reason: 'Spam or scam',
    status: 'open',
    createdAt: Date.now(),
    ...over,
  });
  // Student s1's review of ll1's listing p1.
  beforeEach(async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reviews', 'p1__s1'), reviewDoc()));
  });
  const file = (uid, over = {}, id = `p1__s1__${uid}`) =>
    setDoc(doc(db(uid), 'reviewReports', id), report({ reporterId: uid, ...over }));

  it("another student, the listing's owner and any other account may each report a review", async () => {
    await assertSucceeds(file('s2'));
    await assertSucceeds(file('ll1'));
    await assertSucceeds(file('ll2'));
  });

  it('the author cannot report their own review', async () => {
    await assertFails(file('s1'));
  });

  it('the id must be the review and the reporter, and the reporter the caller', async () => {
    await assertFails(file('s2', {}, 'p1__s1__ll1'));
    await assertFails(file('s2', {}, 'p1__s1'));
    await assertFails(file('s2', {}, 'anything'));
    await assertFails(file('s2', { reporterId: 'll1' }));
    await assertFails(file('s2', { reviewId: 'p2__s1' }));
    await assertFails(setDoc(doc(db(null), 'reviewReports', 'p1__s1__s2'), report()));
  });

  it('one report per reporter per review', async () => {
    await assertSucceeds(file('s2'));
    await assertFails(file('s2', { reason: 'Harassment or threats' }));
  });

  it("authorId, propertyId and text must be the stored review's, which must exist", async () => {
    await assertFails(file('s2', { authorId: 'll1' }));
    // Nor may the reporter put their own id in the author's place.
    await assertFails(file('s2', { authorId: 's2' }));
    await assertFails(file('s2', { propertyId: 'p2' }));
    await assertFails(file('s2', { text: 'Something else' }));
    await assertFails(file('s2', { reviewId: 'p1__nobody' }, 'p1__nobody__s2'));
    await assertFails(file('s2', { reviewId: '' }, '__s2'));
    await assertFails(file('s2', { reviewId: 7 }, '7__s2'));
  });

  it('the fields are fixed and all required; the reason is 1..200 characters; the report is open', async () => {
    await assertFails(file('s2', { extra: 1 }));
    for (const field of Object.keys(report())) {
      const partial = report();
      delete partial[field];
      await assertFails(setDoc(doc(db('s2'), 'reviewReports', 'p1__s1__s2'), partial));
    }
    await assertFails(file('s2', { reason: '' }));
    await assertFails(file('s2', { reason: 'x'.repeat(201) }));
    await assertFails(file('s2', { reason: 3 }));
    await assertFails(file('s2', { status: 'resolved' }));
    await assertSucceeds(file('s2', { reason: 'x'.repeat(200) }));
  });

  it('it is timed now: not in the future, nor more than an hour old', async () => {
    await assertFails(file('s2', { createdAt: Date.now() + 2 * HOUR }));
    await assertFails(file('s2', { createdAt: Date.now() - 2 * HOUR }));
    await assertFails(file('s2', { createdAt: 'now' }));
    await assertSucceeds(file('s2', { createdAt: Date.now() - HOUR / 2 }));
  });

  it('an unverified, rate-limited or suspended account cannot report', async () => {
    await assertFails(setDoc(doc(unverified('s2'), 'reviewReports', 'p1__s1__s2'), report()));
    await blockUntil('s2', Date.now() + HOUR);
    await assertFails(file('s2'));
    await withDb(env, (d) => setDoc(doc(d, 'suspensions', 'll1'), { reason: 'Abuse', adminId: 'admin1', createdAt: 1 }));
    await assertFails(file('ll1'));
  });

  it('only admins read, resolve or delete, and resolving changes the status only', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reviewReports', 'p1__s1__s2'), report()));
    const ref = (uid) => doc(db(uid), 'reviewReports', 'p1__s1__s2');
    // Not the reporter, the author or the listing's owner.
    for (const uid of ['s2', 's1', 'll1']) {
      await assertFails(getDoc(ref(uid)));
      await assertFails(getDocs(collection(db(uid), 'reviewReports')));
      await assertFails(updateDoc(ref(uid), { status: 'resolved' }));
      await assertFails(deleteDoc(ref(uid)));
    }
    await assertSucceeds(getDoc(ref('admin1')));
    await assertFails(updateDoc(ref('admin1'), { text: 'changed', status: 'resolved' }));
    await assertFails(updateDoc(ref('admin1'), { reason: 'changed' }));
    await assertSucceeds(updateDoc(ref('admin1'), { status: 'resolved' }));
    await assertSucceeds(deleteDoc(ref('admin1')));
    // The app resolves a report the server may have just removed: the write fails, and the read
    // that tells it so is answered.
    await assertFails(updateDoc(ref('admin1'), { status: 'resolved' }));
    assert.equal((await assertSucceeds(getDoc(ref('admin1')))).exists(), false);
  });

  it('the open, resolved and count queries on each kind of report are for admins only', async () => {
    for (const name of ['reports', 'messageReports', 'reviewReports']) {
      const open = (uid) =>
        query(collection(db(uid), name), where('status', '==', 'open'), orderBy('createdAt', 'desc'), limit(50));
      const closed = (uid) =>
        query(
          collection(db(uid), name),
          where('status', 'in', ['resolved', 'dismissed']),
          orderBy('createdAt', 'desc'),
          limit(100),
        );
      const count = (uid) => getCountFromServer(query(collection(db(uid), name), where('status', '==', 'open')));
      await assertSucceeds(getDocs(open('admin1')));
      await assertSucceeds(getDocs(closed('admin1')));
      await assertSucceeds(count('admin1'));
      await assertFails(getDocs(open('ll1')));
      await assertFails(count('ll1'));
    }
  });
});
