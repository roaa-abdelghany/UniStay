// Conversation records: conversations/{threadId}, made from the messages and written by the
// functions only. Its two participants read it; nobody else does, and no client writes one, not even
// to clear an unread count (that follows the messages marked read).
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import { NOW, authFor, makeEnv, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());

const THREAD = 'p1__ll1__s1';
const record = (over = {}) => ({
  participants: ['ll1', 's1'],
  names: { ll1: 'User ll1', s1: 'User s1' },
  propertyId: 'p1',
  propertyTitle: 'Nile View Flat',
  listingRemoved: false,
  lastText: 'Is it still available?',
  lastSenderId: 's1',
  updatedAt: NOW,
  unread: { ll1: 1, s1: 0 },
  ...over,
});
const recordOf = (d, id = THREAD) => doc(d, 'conversations', id);
/** The apps' list query. */
const listOf = (d, uid) =>
  query(collection(d, 'conversations'), where('participants', 'array-contains', uid), orderBy('updatedAt', 'desc'), limit(50));

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
  await withDb(env, async (d) => {
    await setDoc(recordOf(d), record());
    await setDoc(recordOf(d, 'p2__ll2__s2'), record({
      participants: ['ll2', 's2'], names: { ll2: 'User ll2', s2: 'User s2' }, propertyId: 'p2',
    }));
  });
});

describe('who reads a conversation record', () => {
  it('each of its two participants, by id and in their own list', async () => {
    for (const uid of ['s1', 'll1']) {
      await assertSucceeds(getDoc(recordOf(db(uid))));
      const found = await assertSucceeds(getDocs(listOf(db(uid), uid)));
      if (found.docs.map((d) => d.id).join() !== THREAD) throw new Error(`${uid} was given other records`);
    }
  });

  it('nobody else: not another account, an administrator or a signed-out visitor', async () => {
    for (const uid of ['s2', 'll2', 'admin1', null]) await assertFails(getDoc(recordOf(db(uid))));
  });

  it('no list but one\'s own', async () => {
    await assertFails(getDocs(listOf(db('s2'), 's1')));
    await assertFails(getDocs(listOf(db(null), 's1')));
    await assertFails(getDocs(query(collection(db('s1'), 'conversations'), limit(20))));
    await assertFails(getDocs(query(collection(db('admin1'), 'conversations'), limit(20))));
    await assertFails(getDocs(query(collection(db('s2'), 'conversations'), where('propertyId', '==', 'p1'), limit(20))));
  });

  it('nobody learns whether a record exists', async () => {
    await assertFails(getDoc(recordOf(db('s1'), 'p1__ll1__nobody')));
  });
});

describe('no client writes a conversation record', () => {
  const writers = ['s1', 'll1', 's2', 'admin1', null];

  it('not a new one', async () => {
    for (const uid of writers) {
      await assertFails(setDoc(recordOf(db(uid), 'p1__ll1__s9'), record()));
    }
    await assertFails(setDoc(recordOf(db('s2'), 'p1__ll1__s2'), record({ participants: ['ll1', 's2'] })));
  });

  it('not a change, one\'s own unread count included', async () => {
    for (const uid of writers) {
      await assertFails(updateDoc(recordOf(db(uid)), { lastText: 'forged' }));
      await assertFails(setDoc(recordOf(db(uid)), record({ lastText: 'forged' })));
    }
    await assertFails(updateDoc(recordOf(db('ll1')), { 'unread.ll1': 0 }));
    await assertFails(updateDoc(recordOf(db('s1')), { 'names.s1': 'Someone else' }));
    await assertFails(updateDoc(recordOf(db('s1')), { participants: ['s1', 's2'] }));
  });

  it('and nobody deletes one', async () => {
    for (const uid of writers) await assertFails(deleteDoc(recordOf(db(uid))));
  });
});
