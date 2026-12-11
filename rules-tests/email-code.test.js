// Email verification codes: emailCodes and emailCodeLimits are the functions' alone. No client, the
// account itself and an administrator included, reads or writes either.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, limit, query, setDoc, updateDoc,
} from 'firebase/firestore';
import { authFor, makeEnv, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid, over = {}) => env.authenticatedContext(uid, { ...authFor(uid), ...over }).firestore();
// The account the code is for (not verified, as it is while a code runs), another account, the
// administrator and nobody at all.
const everyone = () => [
  db('s1', { email_verified: false }), db('s1'), db('s2'), db('ll1'), db('admin1'),
  env.unauthenticatedContext().firestore(),
];
const RECORDS = [
  ['emailCodes', 's1'],
  ['emailCodeLimits', 'uid_s1'],
  ['emailCodeLimits', `to_${'a'.repeat(64)}`],
  ['emailCodeLimits', 'all'],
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
    for (const [name, id] of RECORDS) {
      await setDoc(doc(d, name, id), { email: 's1@cu.edu.eg', salt: 'aa', hash: 'bb', tries: 0, sends: [] });
    }
  });
});

describe('email verification codes', () => {
  it('nobody reads a code or a limit', async () => {
    for (const client of everyone()) {
      for (const [name, id] of RECORDS) await assertFails(getDoc(doc(client, name, id)));
      for (const name of ['emailCodes', 'emailCodeLimits']) {
        await assertFails(getDocs(query(collection(client, name), limit(1))));
      }
    }
  });

  it('nobody asks whether there is one', async () => {
    for (const client of everyone()) await assertFails(getDoc(doc(client, 'emailCodes', 'nobody')));
  });

  it('nobody writes, changes or removes one', async () => {
    for (const client of everyone()) {
      for (const [name, id] of RECORDS) {
        await assertFails(updateDoc(doc(client, name, id), { tries: 0 }));
        await assertFails(setDoc(doc(client, name, id), { hash: 'mine', salt: 'mine', tries: 0 }));
        await assertFails(deleteDoc(doc(client, name, id)));
      }
      await assertFails(setDoc(doc(client, 'emailCodes', 'new'), { tries: 0 }));
    }
  });
});
