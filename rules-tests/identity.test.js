// Reused phone numbers and documents: identityKeys is the functions' alone, and verificationFlags is
// read by administrators only. Neither is written by any client.
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import { authFor, makeEnv, seedBaseline, withDb } from './helpers.js';

const KEY = `phone_${'a'.repeat(64)}`;
const FILE_KEY = `document_${'b'.repeat(32)}`;

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();
// An administrator whose address is not verified, and nobody at all.
const unverifiedAdmin = () =>
  env.authenticatedContext('admin1', { ...authFor('admin1'), email_verified: false }).firestore();
const signedOut = () => env.unauthenticatedContext().firestore();
// The accounts the records are about, another account, and the administrator.
const everyone = () => [db('s1'), db('s2'), db('ll1'), db('admin1'), unverifiedAdmin(), signedOut()];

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
    await setDoc(doc(d, 'identityKeys', KEY), { accounts: ['s1', 's2'] });
    await setDoc(doc(d, 'identityKeys', FILE_KEY), { accounts: ['s1'] });
    await setDoc(doc(d, 'verificationFlags', 's1'), { samePhone: ['s2'], sameDocument: [] });
    await setDoc(doc(d, 'verificationFlags', 's2'), { samePhone: ['s1'], sameDocument: [] });
  });
});

describe('warnings', () => {
  it('an administrator reads one, one that is not there, and lists them', async () => {
    const admin = db('admin1');
    const one = await assertSucceeds(getDoc(doc(admin, 'verificationFlags', 's1')));
    assert.deepEqual(one.data(), { samePhone: ['s2'], sameDocument: [] });
    await assertSucceeds(getDoc(doc(admin, 'verificationFlags', 'll1')));
    await assertSucceeds(getDocs(collection(admin, 'verificationFlags')));
  });

  it('nobody else reads them: not the account, the other one, or an unverified administrator', async () => {
    for (const d of [db('s1'), db('s2'), db('ll1'), unverifiedAdmin(), signedOut()]) {
      await assertFails(getDoc(doc(d, 'verificationFlags', 's1')));
      await assertFails(getDoc(doc(d, 'verificationFlags', 'nobody')));
      await assertFails(getDocs(collection(d, 'verificationFlags')));
      await assertFails(getDocs(query(collection(d, 'verificationFlags'), where('samePhone', 'array-contains', 's1'))));
    }
  });

  it('no client creates, changes or removes one, an administrator included', async () => {
    for (const d of everyone()) {
      await assertFails(setDoc(doc(d, 'verificationFlags', 'll1'), { samePhone: ['s1'], sameDocument: [] }));
      await assertFails(updateDoc(doc(d, 'verificationFlags', 's1'), { samePhone: [] }));
      await assertFails(deleteDoc(doc(d, 'verificationFlags', 's1')));
    }
  });
});

describe('fingerprints', () => {
  it('no client reads a key, by id, by listing or by account', async () => {
    for (const d of everyone()) {
      await assertFails(getDoc(doc(d, 'identityKeys', KEY)));
      await assertFails(getDoc(doc(d, 'identityKeys', FILE_KEY)));
      // Not whether a key exists either.
      await assertFails(getDoc(doc(d, 'identityKeys', `phone_${'c'.repeat(64)}`)));
      await assertFails(getDocs(collection(d, 'identityKeys')));
      await assertFails(getDocs(query(collection(d, 'identityKeys'), where('accounts', 'array-contains', 's1'))));
    }
  });

  it('no client creates, joins, changes or removes a key', async () => {
    for (const d of everyone()) {
      await assertFails(setDoc(doc(d, 'identityKeys', `phone_${'c'.repeat(64)}`), { accounts: ['s1'] }));
      await assertFails(setDoc(doc(d, 'identityKeys', KEY), { accounts: ['s1'] }, { merge: true }));
      await assertFails(updateDoc(doc(d, 'identityKeys', KEY), { accounts: ['s2'] }));
      await assertFails(deleteDoc(doc(d, 'identityKeys', FILE_KEY)));
    }
  });
});
