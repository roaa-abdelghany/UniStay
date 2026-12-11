// Rules behind the admin dashboard: verification decisions, suspensions, the activity log and
// the queries the dashboard runs.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteDoc,
  doc,
  getCountFromServer,
  getDoc,
  getDocs,
  orderBy,
  query,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import {
  HOUR,
  addReviewTx,
  authFor,
  bookingDoc,
  listing,
  makeEnv,
  messageDoc,
  newListing,
  reportDoc,
  seedBaseline,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();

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

const decision = (over = {}) => ({
  role: 'landlord',
  status: 'approved',
  fullName: 'User ll1',
  documents: ['National ID'],
  note: '',
  submittedAt: Date.now(),
  reviewedAt: Date.now(),
  reviewedBy: 'admin1',
  ...over,
});

const suspension = (over = {}) => ({ reason: 'Fake listings', adminId: 'admin1', createdAt: Date.now(), ...over });

const logEntry = (over = {}) => ({
  adminId: 'admin1',
  action: 'user_suspended',
  targetId: 'll1',
  summary: 'User ll1',
  createdAt: Date.now(),
  ...over,
});

const suspend = (uid) => withDb(env, (d) => setDoc(doc(d, 'suspensions', uid), suspension()));

describe('verification records', () => {
  it('an admin decides; the account reads its own record and nobody else does', async () => {
    await assertSucceeds(setDoc(doc(db('admin1'), 'verifications', 'll1'), decision()));
    await assertSucceeds(getDoc(doc(db('ll1'), 'verifications', 'll1')));
    await assertFails(getDoc(doc(db('ll2'), 'verifications', 'll1')));
  });

  it('an account cannot approve itself', async () => {
    await assertFails(setDoc(doc(db('ll1'), 'verifications', 'll1'), decision({ reviewedBy: 'll1' })));
    await withDb(env, (d) => setDoc(doc(d, 'verifications', 'll1'), decision({ status: 'pending', reviewedBy: '' })));
    await assertFails(updateDoc(doc(db('ll1'), 'verifications', 'll1'), { status: 'approved' }));
  });

  it('taking something away needs a note, and the reviewer cannot be forged', async () => {
    const ref = doc(db('admin1'), 'verifications', 'll1');
    await assertFails(setDoc(ref, decision({ status: 'rejected' })));
    await assertFails(setDoc(ref, decision({ status: 'rejected', note: '   ' })));
    await assertSucceeds(setDoc(ref, decision({ status: 'rejected', note: 'Unreadable ID' })));
    await assertFails(setDoc(ref, decision({ reviewedBy: 'someone-else' })));
    await assertFails(setDoc(ref, decision({ status: 'pending' })));
    await assertFails(setDoc(ref, decision({ extra: true })));
    await assertFails(deleteDoc(ref));
  });
});

describe('suspensions', () => {
  it('only an admin suspends, with a reason, and never themselves', async () => {
    await assertFails(setDoc(doc(db('s1'), 'suspensions', 'll1'), suspension({ adminId: 's1' })));
    await assertFails(setDoc(doc(db('admin1'), 'suspensions', 'll1'), suspension({ reason: ' ' })));
    await assertFails(setDoc(doc(db('admin1'), 'suspensions', 'admin1'), suspension()));
    await assertSucceeds(setDoc(doc(db('admin1'), 'suspensions', 'll1'), suspension()));
    await assertSucceeds(getDoc(doc(db('ll1'), 'suspensions', 'll1')));
    await assertFails(getDoc(doc(db('s1'), 'suspensions', 'll1')));
    await assertFails(deleteDoc(doc(db('ll1'), 'suspensions', 'll1')));
    await assertSucceeds(deleteDoc(doc(db('admin1'), 'suspensions', 'll1')));
  });

  it('a suspended student cannot book, message, review or report', async () => {
    await suspend('s2');
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'new'), bookingDoc()));
    await assertFails(setDoc(doc(db('s2'), 'messages', 'm1'),
      messageDoc({ senderId: 's2', senderName: 'User s2', participants: ['s2', 'll1'], threadId: 'p1__s2__ll1' })));
    await assertFails(addReviewTx(db('s2'), 's2', 'p1', 4));
    await assertFails(setDoc(doc(db('s2'), 'reports', 'p1__s2'), reportDoc({ reporterId: 's2' })));
  });

  it('a suspended student can still cancel a request', async () => {
    await suspend('s1');
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('a suspended landlord cannot publish, edit or accept, and can after restore', async () => {
    await suspend('ll1');
    await assertFails(newListing(db('ll1'), 'p9', listing('ll1')));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { title: 'Renamed' }));
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await withDb(env, (d) => deleteDoc(doc(d, 'suspensions', 'll1')));
    await assertSucceeds(newListing(db('ll1'), 'p9', listing('ll1')));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
  });

  it('a suspension holds while a rate limit has expired', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'rateLimits', 's2'), { blockedUntil: new Date(Date.now() - HOUR) }));
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'ok'), bookingDoc()));
    await suspend('s2');
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'no'), bookingDoc({ propertyId: 'p1' })));
  });
});

describe('activity log', () => {
  it('admins append under their own id; nobody edits or deletes', async () => {
    const admin = db('admin1');
    await assertSucceeds(addDoc(collection(admin, 'adminLog'), logEntry()));
    await assertFails(addDoc(collection(admin, 'adminLog'), logEntry({ adminId: 'other' })));
    await assertFails(addDoc(collection(db('s1'), 'adminLog'), logEntry({ adminId: 's1' })));
    await withDb(env, (d) => setDoc(doc(d, 'adminLog', 'e1'), logEntry()));
    await assertFails(updateDoc(doc(admin, 'adminLog', 'e1'), { summary: 'changed' }));
    await assertFails(deleteDoc(doc(admin, 'adminLog', 'e1')));
    await assertFails(getDocs(collection(db('s1'), 'adminLog')));
  });

  it('a decision and its log entry commit together', async () => {
    const admin = db('admin1');
    const batch = writeBatch(admin);
    batch.set(doc(admin, 'verifications', 'll1'), decision());
    batch.set(doc(collection(admin, 'adminLog')), logEntry({ action: 'verification_approved' }));
    await assertSucceeds(batch.commit());
  });
});

describe('dashboard queries', () => {
  it('an admin runs the lists and counts; a student cannot read other accounts', async () => {
    const admin = db('admin1');
    await assertSucceeds(getDocs(query(collection(admin, 'users'), orderBy('name'))));
    await assertSucceeds(getDocs(query(collection(admin, 'bookings'), orderBy('createdAt', 'desc'))));
    await assertSucceeds(getDocs(query(collection(admin, 'verifications'), orderBy('submittedAt', 'desc'))));
    await assertSucceeds(getDocs(query(collection(admin, 'adminLog'), orderBy('createdAt', 'desc'))));
    await assertSucceeds(getDocs(collection(admin, 'suspensions')));
    await assertSucceeds(getCountFromServer(query(collection(admin, 'users'), where('role', '==', 'student'))));
    await assertSucceeds(getCountFromServer(collection(admin, 'suspensions')));
    await assertSucceeds(getDocs(query(collection(admin, 'reports'), where('landlordId', '==', 'll1'))));
    await assertFails(getDocs(collection(db('s1'), 'users')));
    await assertFails(getDocs(collection(db('s1'), 'verifications')));
    await assertFails(getDocs(collection(db('s1'), 'suspensions')));
  });

  it('an admin removes an abusive request', async () => {
    await assertSucceeds(deleteDoc(doc(db('admin1'), 'bookings', 'b1')));
  });
});
