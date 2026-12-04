// The roommate home: statuses, fridges, their alarms and task boards are the functions' alone. No client, a roommate and an
// administrator included, reads or writes either (functions/lib/household.js).
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, limit, query, setDoc, updateDoc,
} from 'firebase/firestore';
import { authFor, makeEnv, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();
const everyone = () => [db('s1'), db('s2'), db('ll1'), db('admin1'), env.unauthenticatedContext().firestore()];
const RECORDS = [
  ['homeStatus', 's1'],
  ['fridges', 'p1'],
  ['fridgeCases', 'p1'],
  ['choreBoards', 'p1'],
];

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
  // As the functions write them.
  await withDb(env, async (d) => {
    await setDoc(doc(d, 'homeStatus', 's1'), { propertyId: 'p1', status: 'home', at: 1 });
    await setDoc(doc(d, 'fridges', 'p1'), {
      items: [{ id: 'i1', ownerId: 's1', name: 'Milk', shared: true, at: 1 }],
      ownerIds: ['s1'],
    });
    await setDoc(doc(d, 'choreBoards', 'p1'), { tasks: [], points: { s1: 10 }, ids: ['s1'] });
    await setDoc(doc(d, 'fridgeCases', 'p1'), { caseId: 'c1', reporterId: 's1', players: ['s1', 's2'], votes: { s2: '' } });
  });
});

describe('the roommate home records', () => {
  it('nobody reads them', async () => {
    for (const client of everyone()) {
      for (const [name, id] of RECORDS) {
        await assertFails(getDoc(doc(client, name, id)));
        await assertFails(getDocs(query(collection(client, name), limit(1))));
      }
    }
  });

  it('nobody writes them', async () => {
    for (const client of everyone()) {
      for (const [name, id] of RECORDS) {
        await assertFails(setDoc(doc(client, name, id), { propertyId: 'p1' }));
        await assertFails(updateDoc(doc(client, name, id), { at: 2 }));
        await assertFails(deleteDoc(doc(client, name, id)));
      }
    }
  });
});
