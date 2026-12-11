// Support tickets: each account reads and writes its own, administrators read and answer all.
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
  writeBatch,
} from 'firebase/firestore';
import { NOW, authFor, makeEnv, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid, token = authFor(uid)) => env.authenticatedContext(uid, token).firestore();

before(async () => {
  env = await makeEnv();
});
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
  await withDb(env, async (admin) => {
    await setDoc(doc(admin, 'admins', 'boss'), {});
  });
});
after(async () => {
  await env.cleanup();
});

const ticket = (over = {}) => ({
  userId: 's1',
  userName: 'Student One',
  role: 'student',
  subject: 'Cannot book',
  category: 'booking',
  status: 'open',
  createdAt: NOW,
  updatedAt: NOW,
  lastMessage: 'Help',
  fromSupport: false,
  unread: false,
  ...over,
});
const message = (over = {}) => ({ senderId: 's1', fromSupport: false, text: 'Help', createdAt: NOW, ...over });

function open(uid, { data = ticket(), first = message(), token } = {}) {
  const store = token ? db(uid, token) : db(uid);
  const batch = writeBatch(store);
  batch.set(doc(store, 'supportTickets', 't1'), data);
  batch.set(doc(store, 'supportTickets', 't1', 'messages', 'm1'), first);
  return batch.commit();
}

function say(uid, over, change) {
  const store = db(uid);
  const batch = writeBatch(store);
  batch.set(doc(store, 'supportTickets', 't1', 'messages', 'm2'), message(over));
  batch.update(doc(store, 'supportTickets', 't1'), change);
  return batch.commit();
}

const mine = (uid) =>
  query(collection(db(uid), 'supportTickets'), where('userId', '==', uid), orderBy('updatedAt', 'desc'), limit(50));

describe('support tickets', () => {
  it('an account opens its own ticket, an unverified one too', async () => {
    await assertSucceeds(open('s1'));
    await env.clearFirestore();
    await assertSucceeds(open('s1', { token: { email: 'a@b.test', email_verified: false } }));
  });

  it('refuses a ticket in another name, already answered, or oversized', async () => {
    await assertFails(open('s2'));
    for (const over of [
      { status: 'answered' },
      { fromSupport: true },
      { unread: true },
      { category: 'money' },
      { subject: '   ' },
      { subject: 'x'.repeat(121) },
      { extra: 1 },
    ]) {
      await assertFails(open('s1', { data: ticket(over) }));
    }
    await assertFails(open('s1', { first: message({ fromSupport: true }) }));
    await assertFails(open('s1', { first: message({ text: 'x'.repeat(2001) }) }));
  });

  it('is read by its owner and administrators only', async () => {
    await open('s1');
    await assertSucceeds(getDoc(doc(db('s1'), 'supportTickets', 't1')));
    await assertSucceeds(getDocs(mine('s1')));
    await assertSucceeds(getDocs(query(collection(db('s1'), 'supportTickets', 't1', 'messages'), limit(500))));
    await assertSucceeds(getDocs(query(collection(db('boss'), 'supportTickets'), orderBy('updatedAt'), limit(100))));
    await assertFails(getDoc(doc(db('s2'), 'supportTickets', 't1')));
    await assertFails(getDocs(query(collection(db('s2'), 'supportTickets', 't1', 'messages'), limit(500))));
    await assertFails(getDocs(query(collection(db('s2'), 'supportTickets'), limit(50))));
    await assertFails(getDocs(query(collection(db('s1'), 'supportTickets'), where('userId', '==', 's1'))));
  });

  it('support answers, the owner reads, closes and writes again', async () => {
    await open('s1');
    const answered = { updatedAt: NOW + 1, lastMessage: 'Done', fromSupport: true, status: 'answered', unread: true };
    await assertSucceeds(say('boss', { senderId: 'boss', fromSupport: true, text: 'Done' }, answered));
    const ref = doc(db('s1'), 'supportTickets', 't1');
    await assertSucceeds(updateDoc(ref, { unread: false }));
    await assertSucceeds(updateDoc(ref, { status: 'closed', updatedAt: NOW + 2 }));
    await assertSucceeds(
      updateDoc(ref, { status: 'open', updatedAt: NOW + 3, lastMessage: 'Again', fromSupport: false, unread: false }),
    );
  });

  it('nobody else answers, and the owner cannot answer as support or move the ticket', async () => {
    await open('s1');
    const answered = { updatedAt: NOW + 1, lastMessage: 'Done', fromSupport: true, status: 'answered', unread: true };
    await assertFails(say('s2', { senderId: 's2', fromSupport: true }, answered));
    await assertFails(say('s2', { senderId: 's2' }, { updatedAt: NOW + 1 }));
    await assertFails(say('s1', { fromSupport: true }, answered));
    const ref = doc(db('s1'), 'supportTickets', 't1');
    await assertFails(updateDoc(ref, answered));
    await assertFails(updateDoc(ref, { userId: 's2' }));
    await assertFails(updateDoc(ref, { subject: 'Other' }));
    await assertFails(deleteDoc(ref));
    await assertFails(deleteDoc(doc(db('s1'), 'supportTickets', 't1', 'messages', 'm1')));
  });
});
