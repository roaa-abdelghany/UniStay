// Trust and tools: the "Verified landlord" badge (properties/{id}.landlordVerified) is written by
// the functions only; either party of a booking or visit request may report it; a landlord's typical
// reply time is written by the functions and read one at a time.
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  orderBy,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import { HOUR, NOW, authFor, listing, makeEnv, newListing, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();
const unverified = (uid) =>
  env.authenticatedContext(uid, { ...authFor(uid), email_verified: false }).firestore();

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

describe('the verified landlord badge', () => {
  const p1 = (d) => doc(d, 'properties', 'p1');

  it('a listing cannot be created with it', async () => {
    for (const forged of [true, false]) {
      await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { landlordVerified: forged })));
      await assertFails(newListing(db('admin1'), 'p3', listing('admin1', { landlordVerified: forged })));
    }
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
  });

  it('no client can add, change or remove it, an owner or administrator included', async () => {
    for (const badge of [false, true]) {
      await withDb(env, (d) => updateDoc(p1(d), { landlordVerified: badge }));
      for (const uid of ['ll1', 'll2', 's1', 'admin1']) {
        await assertFails(updateDoc(p1(db(uid)), { landlordVerified: !badge }));
        await assertFails(updateDoc(p1(db(uid)), { landlordVerified: deleteField() }));
      }
      await assertFails(updateDoc(p1(db('ll1')), { description: 'New', landlordVerified: !badge }));
      await assertFails(updateDoc(p1(db('admin1')), { featured: true, landlordVerified: !badge }));
    }
    await assertFails(updateDoc(p1(db('ll1')), { description: 'New', landlordVerified: false }));
    // An owner's edit of anything else keeps working.
    await assertSucceeds(updateDoc(p1(db('ll1')), { description: 'New' }));
  });
});

describe('reports on booking requests', () => {
  // The baseline request b1 is student s1's, to landlord ll1, without notes.
  const report = (over = {}) => ({
    bookingId: 'b1',
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    studentId: 's1',
    landlordId: 'll1',
    reporterId: 's1',
    text: '',
    reason: 'Did not show up',
    status: 'open',
    createdAt: Date.now(),
    ...over,
  });
  const file = (uid, over = {}, id = `b1__${uid}`) =>
    setDoc(doc(db(uid), 'bookingReports', id), report({ reporterId: uid, ...over }));

  it('either party can report the request, once', async () => {
    await assertSucceeds(file('s1'));
    await assertSucceeds(file('ll1'));
    await assertFails(file('s1'));
    await assertFails(file('ll1', { reason: 'Spam or scam' }));
  });

  it('the notes are copied as they are stored', async () => {
    await withDb(env, (d) => updateDoc(doc(d, 'bookings', 'b1'), { notes: 'Rude words.' }));
    await assertFails(file('ll1'));
    await assertFails(file('ll1', { text: 'Other words.' }));
    await assertSucceeds(file('ll1', { text: 'Rude words.' }));
  });

  it('nobody else can report it, and the report cannot name another request or reporter', async () => {
    for (const uid of ['s2', 'll2', 'admin1']) await assertFails(file(uid));
    await assertFails(file('s1', {}, 'anything'));
    await assertFails(file('s1', { reporterId: 'll1' }));
    await assertFails(file('s1', { bookingId: 'b2' }));
    await assertFails(file('s1', { bookingId: 'none' }, 'none__s1'));
    const signedOut = env.unauthenticatedContext().firestore();
    await assertFails(setDoc(doc(signedOut, 'bookingReports', 'b1__s1'), report()));
  });

  it('every copied field must match the request', async () => {
    for (const forged of [
      { propertyId: 'p2' },
      { propertyTitle: 'Garden Studio' },
      { studentId: 's2' },
      { landlordId: 'll2' },
    ]) {
      await assertFails(file('s1', forged));
    }
  });

  it('a report is exactly its fields, open, reasoned and filed now', async () => {
    for (const key of Object.keys(report())) {
      const partial = report();
      delete partial[key];
      await assertFails(setDoc(doc(db('s1'), 'bookingReports', 'b1__s1'), partial));
    }
    await assertFails(file('s1', { extra: true }));
    await assertFails(file('s1', { status: 'resolved' }));
    await assertFails(file('s1', { reason: '' }));
    await assertFails(file('s1', { reason: 'x'.repeat(201) }));
    await assertFails(file('s1', { createdAt: NOW - 2 * HOUR }));
    await assertFails(file('s1', { createdAt: NOW + 2 * HOUR }));
    await assertSucceeds(file('s1'));
  });

  it('an unverified, rate-limited or suspended account cannot report', async () => {
    await assertFails(setDoc(doc(unverified('s1'), 'bookingReports', 'b1__s1'), report()));
    await withDb(env, (d) => setDoc(doc(d, 'rateLimits', 's1'), { blockedUntil: new Date(NOW + HOUR) }));
    await assertFails(file('s1'));
    await withDb(env, (d) => setDoc(doc(d, 'suspensions', 'll1'), { reason: 'r', adminId: 'admin1', createdAt: NOW }));
    await assertFails(file('ll1'));
  });

  it('a block between the two does not stop a report', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'll1', 'blocked', 's1'), { name: 'User s1', createdAt: NOW }));
    await assertSucceeds(file('s1'));
    await assertSucceeds(file('ll1'));
  });

  it('only admins read, answer or delete, and answering changes the status only', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'bookingReports', 'b1__s1'), report()));
    const ref = (uid) => doc(db(uid), 'bookingReports', 'b1__s1');
    for (const uid of ['s1', 'll1', 's2']) {
      await assertFails(getDoc(ref(uid)));
      await assertFails(getDocs(collection(db(uid), 'bookingReports')));
      await assertFails(updateDoc(ref(uid), { status: 'resolved' }));
      await assertFails(deleteDoc(ref(uid)));
    }
    await assertSucceeds(getDoc(ref('admin1')));
    const open = query(collection(db('admin1'), 'bookingReports'), where('status', '==', 'open'),
      orderBy('createdAt', 'desc'));
    assert.equal((await assertSucceeds(getDocs(open))).size, 1);
    await assertFails(updateDoc(ref('admin1'), { reason: 'Other' }));
    await assertFails(updateDoc(ref('admin1'), { status: 'dismissed', text: 'Other' }));
    await assertSucceeds(updateDoc(ref('admin1'), { status: 'dismissed' }));
    await assertSucceeds(deleteDoc(ref('admin1')));
  });
});

describe('the record of who a listing has counted', () => {
  beforeEach(() => withDb(env, (d) =>
    setDoc(doc(d, 'listingRequesters', 'p1__s1'), { propertyId: 'p1', studentId: 's1' })));

  it('no client reads or writes it, the student, owner and administrator included', async () => {
    for (const uid of ['s1', 's2', 'll1', 'admin1']) {
      const ref = doc(db(uid), 'listingRequesters', 'p1__s1');
      await assertFails(getDoc(ref));
      await assertFails(getDocs(collection(db(uid), 'listingRequesters')));
      await assertFails(setDoc(doc(db(uid), 'listingRequesters', `p1__${uid}`), { propertyId: 'p1', studentId: uid }));
      await assertFails(deleteDoc(ref));
    }
  });
});

describe('reply times', () => {
  beforeEach(() => withDb(env, async (d) => {
    await setDoc(doc(d, 'replyTimes', 'll1'), { minutes: 90, count: 6 });
    await setDoc(doc(d, 'replyTimes', 'll1', 'samples', 'b_b1'), { minutes: 90, at: NOW });
  }));

  it('any signed-in account reads one landlord’s figure, and nobody lists them', async () => {
    for (const uid of ['s1', 'll1', 'll2']) await assertSucceeds(getDoc(doc(db(uid), 'replyTimes', 'll1')));
    await assertSucceeds(getDoc(doc(db('s1'), 'replyTimes', 'll2')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'replyTimes', 'll1')));
    await assertFails(getDocs(collection(db('s1'), 'replyTimes')));
  });

  it('no client writes a figure or reads or writes the waits behind it', async () => {
    for (const uid of ['ll1', 's1', 'admin1']) {
      const figure = doc(db(uid), 'replyTimes', 'll1');
      await assertFails(setDoc(figure, { minutes: 1, count: 50 }));
      await assertFails(updateDoc(figure, { minutes: 1 }));
      await assertFails(deleteDoc(figure));
      const sample = doc(db(uid), 'replyTimes', 'll1', 'samples', 'b_b1');
      await assertFails(getDoc(sample));
      await assertFails(getDocs(collection(db(uid), 'replyTimes', 'll1', 'samples')));
      await assertFails(setDoc(sample, { minutes: 1, at: NOW }));
      await assertFails(deleteDoc(sample));
    }
  });
});
