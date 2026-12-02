// A listing's daily figures, properties/{id}/dailyStats/{yyyymmdd}: written only by Cloud
// Functions, read by the listing's owner and admins.
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  documentId,
  getDoc,
  getDocs,
  increment,
  limit,
  orderBy,
  query,
  setDoc,
  startAt,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import { authFor, makeEnv, seedBaseline, viewBatch, withDb } from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const figures = (landlordId, over = {}) => ({ landlordId, views: 3, saves: 1, requests: 1, accepted: 0, ...over });
const day = (d, pid, id) => doc(d, 'properties', pid, 'dailyStats', id);
// The app's query (core dailyStats): the landlord's own days of one listing from a day on.
const ask = (as, landlordId, pid = 'p1', fromDay = '20260901') =>
  getDocs(query(collection(db(as), 'properties', pid, 'dailyStats'),
    where('landlordId', '==', landlordId), orderBy(documentId()), startAt(fromDay), limit(400)));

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
    for (const id of ['20260101', '20260901', '20261130']) await setDoc(day(d, 'p1', id), figures('ll1'));
    await setDoc(day(d, 'p2', '20261130'), figures('ll2'));
  });
});

describe('daily figures', () => {
  it('the owner asks for the days from a day on, oldest first, and reads one', async () => {
    const snap = await assertSucceeds(ask('ll1', 'll1'));
    assert.deepEqual(snap.docs.map((d) => d.id), ['20260901', '20261130']);
    await assertSucceeds(getDoc(day(db('ll1'), 'p1', '20261130')));
    // A listing with nothing recorded answers with no days.
    assert.equal((await assertSucceeds(ask('ll1', 'll1', 'unseen'))).size, 0);
  });

  it('an admin reads any listing\'s figures', async () => {
    await assertSucceeds(getDoc(day(db('admin1'), 'p2', '20261130')));
    await assertSucceeds(ask('admin1', 'll2', 'p2'));
    await assertSucceeds(getDocs(collection(db('admin1'), 'properties', 'p1', 'dailyStats')));
  });

  it('another landlord, a student and a signed-out visitor cannot read them', async () => {
    for (const uid of ['ll2', 's1', null]) {
      await assertFails(getDoc(day(db(uid), 'p1', '20261130')));
      await assertFails(ask(uid, 'll1'));
      await assertFails(getDocs(query(collection(db(uid), 'properties', 'p1', 'dailyStats'), limit(20))));
    }
    // Naming oneself gives nothing of another's listing, and there is no query across listings.
    assert.equal((await ask('ll2', 'll2', 'p1')).size, 0);
    await assertFails(getDocs(query(collectionGroup(db('ll1'), 'dailyStats'), where('landlordId', '==', 'll1'))));
  });

  it('no client writes them: not the owner, another landlord, a student or an admin', async () => {
    for (const uid of ['ll1', 'll2', 's1', 'admin1', null]) {
      const d = db(uid);
      await assertFails(setDoc(day(d, 'p1', '20261201'), figures(uid ?? 'll1')));
      await assertFails(setDoc(day(d, 'p1', '20261130'), figures('ll1', { views: 99 })));
      await assertFails(updateDoc(day(d, 'p1', '20261130'), { views: increment(1) }));
      await assertFails(updateDoc(day(d, 'p1', '20261130'), { landlordId: uid ?? 's1' }));
      await assertFails(deleteDoc(day(d, 'p1', '20261130')));
    }
  });

  it('a view cannot carry a figure with it', async () => {
    await assertSucceeds(viewBatch(db('s1'), 's1', 'p1'));
    const d = db('s2');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p1', 'viewedBy', 's2'), {});
    batch.update(doc(d, 'properties', 'p1'), { views: increment(1) });
    batch.set(day(d, 'p1', '20261201'), figures('ll1'));
    await assertFails(batch.commit());
  });
});
