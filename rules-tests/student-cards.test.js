// Student cards: studentCards/{uid}, written by the functions, is all a landlord sees of a student.
// Only the student, admins and a landlord the student has contacted may read one, a block either way
// closes it, nobody lists them and no client writes them.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  documentId,
  getDoc,
  getDocs,
  limit,
  query,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import { NOW, authFor, bookingDoc, contactDoc, makeEnv, messageDoc, profile, putContact, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const arrange = (fn) => withDb(env, fn);

const card = (uid, over = {}) => ({
  name: `User ${uid}`,
  avatarUrl: null,
  university: 'Cairo University, Giza',
  memberSince: NOW,
  verified: false,
  ...over,
});
const cardOf = (d, uid = 's1') => doc(d, 'studentCards', uid);
const block = (by, other) =>
  arrange((d) => setDoc(doc(d, 'users', by, 'blocked', other), { name: `User ${other}`, createdAt: NOW }));

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
// The baseline, with a card for s1 and s2. s1 has made contact with ll1; nobody else with anybody.
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
  await arrange(async (d) => {
    for (const uid of ['s1', 's2']) await setDoc(cardOf(d, uid), card(uid));
  });
  await putContact(env, 'll1', 's1');
});

describe('who reads a student card', () => {
  it('the student, an admin and a landlord the student has contacted', async () => {
    for (const uid of ['s1', 'admin1', 'll1']) await assertSucceeds(getDoc(cardOf(db(uid))));
  });

  it('not a landlord without a contact', async () => {
    await assertFails(getDoc(cardOf(db('ll2'))));
    // A contact with one student opens no other card.
    await assertFails(getDoc(cardOf(db('ll1'), 's2')));
    // Nor does it say whether a card exists.
    await assertFails(getDoc(cardOf(db('ll2'), 'nobody')));
  });

  it('not a landlord whose own booking or message made no contact yet', async () => {
    // The contact is the functions' to write: a booking or message by itself opens nothing.
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'bk'), bookingDoc()));
    await assertSucceeds(setDoc(doc(db('s2'), 'messages', 'm1'),
      messageDoc({ threadId: 'p1__s2__ll1', senderId: 's2', senderName: 'User s2', participants: ['s2', 'll1'] })));
    await assertFails(getDoc(cardOf(db('ll1'), 's2')));
  });

  it('not a landlord who writes the contact that would open it', async () => {
    const d = db('ll2');
    await assertFails(setDoc(doc(d, 'contacts', 'll2__s1'), contactDoc('ll2', 's1')));
    const batch = writeBatch(d);
    batch.set(doc(d, 'contacts', 'll2__s1'), contactDoc('ll2', 's1'));
    batch.update(doc(d, 'users', 'll2'), { name: 'Still me' });
    await assertFails(batch.commit());
    await assertFails(getDoc(cardOf(d)));
  });

  it('a contact opens one direction only', async () => {
    // contacts/s2__s1 is not the record that lets s2 read s1.
    await putContact(env, 's1', 's2');
    await assertFails(getDoc(cardOf(db('s2'), 's1')));
  });

  it('not a landlord the student blocked', async () => {
    await block('s1', 'll1');
    await assertFails(getDoc(cardOf(db('ll1'))));
    await arrange((d) => deleteDoc(doc(d, 'users', 's1', 'blocked', 'll1')));
    await assertSucceeds(getDoc(cardOf(db('ll1'))));
  });

  it('not a landlord who blocked the student', async () => {
    await assertSucceeds(setDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's1'), { name: 'User s1', createdAt: NOW }));
    await assertFails(getDoc(cardOf(db('ll1'))));
    await assertSucceeds(deleteDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's1')));
    await assertSucceeds(getDoc(cardOf(db('ll1'))));
  });

  it('the student and admins still read it through a block', async () => {
    await block('s1', 'll1');
    await block('ll1', 's1');
    for (const uid of ['s1', 'admin1']) await assertSucceeds(getDoc(cardOf(db(uid))));
  });

  it('not another student, signed in or out', async () => {
    await assertFails(getDoc(cardOf(db('s2'))));
    await assertFails(getDoc(cardOf(db('s3'))));
    await assertFails(getDoc(cardOf(db())));
  });

  it('the profile behind it stays closed to the landlord', async () => {
    await assertFails(getDoc(doc(db('ll1'), 'users', 's1')));
  });
});

describe('nobody lists the cards', () => {
  for (const uid of ['s1', 's2', 'll1', 'll2', 'admin1', null]) {
    it(`${uid ?? 'a signed-out visitor'}`, async () => {
      const cards = collection(db(uid), 'studentCards');
      await assertFails(getDocs(cards));
      await assertFails(getDocs(query(cards, limit(1))));
      await assertFails(getDocs(query(cards, where('university', '==', 'Cairo University, Giza'))));
      // Not even a query that names one card the caller may get.
      await assertFails(getDocs(query(cards, where(documentId(), '==', 's1'))));
      await assertFails(getDocs(collectionGroup(db(uid), 'studentCards')));
    });
  }
});

describe('no client writes a card', () => {
  for (const uid of ['s1', 's2', 'll1', 'admin1', null]) {
    it(`${uid ?? 'a signed-out visitor'} cannot change or remove one`, async () => {
      const d = db(uid);
      await assertFails(updateDoc(cardOf(d), { verified: true }));
      await assertFails(updateDoc(cardOf(d), { name: 'Someone Else' }));
      await assertFails(setDoc(cardOf(d), card('s1', { verified: true })));
      await assertFails(deleteDoc(cardOf(d)));
    });
  }

  it('a student cannot create their own, not even with their profile', async () => {
    await arrange((d) => deleteDoc(cardOf(d)));
    await assertFails(setDoc(cardOf(db('s1')), card('s1', { verified: true })));
    await assertFails(setDoc(cardOf(db('admin1')), card('s1')));
    const d = db('s3');
    const batch = writeBatch(d);
    batch.set(doc(d, 'users', 's3'), profile('s3', 'student'));
    batch.set(doc(d, 'roles', 's3'), { role: 'student' });
    batch.set(cardOf(d, 's3'), card('s3', { verified: true }));
    await assertFails(batch.commit());
  });
});
