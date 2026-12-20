// Landlord billing: no client writes any billing document, and each reader sees only what is theirs.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, limit, query, setDoc, updateDoc, where } from 'firebase/firestore';
import { deleteObject, getBytes, ref, uploadBytes } from 'firebase/storage';
import { authFor, makeEnv, seedBaseline, withDb } from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();
const st = (uid) => env.authenticatedContext(uid, authFor(uid)).storage();
const image = { contentType: 'image/jpeg' };

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await seedBaseline(env);
  await withDb(env, async (d) => {
    await setDoc(doc(d, 'billingCatalog', 'config'), { items: [], freeTier: { enabled: false, freeListings: 3 } });
    await setDoc(doc(d, 'landlordBilling', 'll1'), { planId: 'pro', planEndsAt: 1 });
    await setDoc(doc(d, 'orders', 'o1'), { landlordId: 'll1', status: 'paid', finalPrice: 100 });
    await setDoc(doc(d, 'orders', 'o2'), { landlordId: 'll2', status: 'paid', finalPrice: 100 });
    await setDoc(doc(d, 'promotions', 'o1'), { landlordId: 'll1', propertyId: 'p1', status: 'active' });
  });
});

describe('billing: the catalog', () => {
  it('any signed-in user reads it; nobody writes it, an administrator included', async () => {
    await assertSucceeds(getDoc(doc(db('ll1'), 'billingCatalog', 'config')));
    await assertSucceeds(getDoc(doc(db('s1'), 'billingCatalog', 'config')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'billingCatalog', 'config')));
    for (const uid of ['ll1', 'admin1']) {
      await assertFails(setDoc(doc(db(uid), 'billingCatalog', 'config'), { items: [] }));
      await assertFails(updateDoc(doc(db(uid), 'billingCatalog', 'config'), { 'freeTier.enabled': true }));
    }
  });
});

describe('billing: orders', () => {
  it('a landlord reads their own order and lists their own, never another landlord one', async () => {
    await assertSucceeds(getDoc(doc(db('ll1'), 'orders', 'o1')));
    await assertFails(getDoc(doc(db('ll1'), 'orders', 'o2')));
    await assertSucceeds(getDocs(query(collection(db('ll1'), 'orders'), where('landlordId', '==', 'll1'), limit(50))));
    await assertFails(getDocs(query(collection(db('ll1'), 'orders'), where('landlordId', '==', 'll2'), limit(50))));
    await assertFails(getDocs(query(collection(db('ll1'), 'orders'), limit(50))));
  });

  it('an administrator reads every order; a student reads none', async () => {
    await assertSucceeds(getDoc(doc(db('admin1'), 'orders', 'o2')));
    await assertSucceeds(getDocs(query(collection(db('admin1'), 'orders'), limit(50))));
    await assertFails(getDoc(doc(db('s1'), 'orders', 'o1')));
  });

  it('nobody writes an order: not to create one, set a price, mark it paid or delete it', async () => {
    for (const uid of ['ll1', 'admin1', 's1']) {
      await assertFails(setDoc(doc(db(uid), 'orders', 'new'), { landlordId: uid, status: 'paid', finalPrice: 0 }));
      await assertFails(updateDoc(doc(db(uid), 'orders', 'o1'), { status: 'paid', finalPrice: 0 }));
      await assertFails(deleteDoc(doc(db(uid), 'orders', 'o1')));
    }
  });
});

describe('billing: plans and promotions', () => {
  it('a landlord reads their own billing record and promotions, not another one', async () => {
    await assertSucceeds(getDoc(doc(db('ll1'), 'landlordBilling', 'll1')));
    await assertFails(getDoc(doc(db('ll2'), 'landlordBilling', 'll1')));
    await assertSucceeds(getDoc(doc(db('admin1'), 'landlordBilling', 'll1')));
    await assertSucceeds(getDoc(doc(db('ll1'), 'promotions', 'o1')));
    await assertFails(getDoc(doc(db('ll2'), 'promotions', 'o1')));
  });

  it('nobody writes a plan or a promotion: a landlord cannot grant themselves slots or a boost', async () => {
    for (const uid of ['ll1', 'admin1']) {
      await assertFails(setDoc(doc(db(uid), 'landlordBilling', uid), { planId: 'pro', planSlots: 99, planEndsAt: 9e15 }));
      await assertFails(updateDoc(doc(db(uid), 'landlordBilling', 'll1'), { planSlots: 99 }));
      await assertFails(setDoc(doc(db(uid), 'promotions', 'x'), { landlordId: uid, status: 'active' }));
    }
  });

  it('a landlord cannot boost or pause a listing by writing its fields', async () => {
    const d = db('ll1');
    await assertFails(updateDoc(doc(d, 'properties', 'p1'), { featured: true }));
    await assertFails(updateDoc(doc(d, 'properties', 'p1'), { featuredUntil: 9e15 }));
    await assertFails(updateDoc(doc(d, 'properties', 'p1'), { paused: false }));
    await assertFails(updateDoc(doc(d, 'properties', 'p1'), { pausedReason: 'x' }));
  });

  it('the counters document is closed', async () => {
    await assertFails(getDoc(doc(db('admin1'), 'counters', 'orders')));
    await assertFails(setDoc(doc(db('admin1'), 'counters', 'orders'), { n: 0 }));
  });
});

describe('billing: receipts in storage', () => {
  it('a landlord uploads a receipt picture into their own folder and reads it back', async () => {
    await assertSucceeds(uploadBytes(ref(st('ll1'), 'receipts/ll1/a.jpg'), new Uint8Array(16), image));
    await assertSucceeds(getBytes(ref(st('ll1'), 'receipts/ll1/a.jpg')));
  });

  it('an administrator reads a receipt; another landlord or a student does not', async () => {
    await assertSucceeds(uploadBytes(ref(st('ll1'), 'receipts/ll1/a.jpg'), new Uint8Array(16), image));
    await assertSucceeds(getBytes(ref(st('admin1'), 'receipts/ll1/a.jpg')));
    await assertFails(getBytes(ref(st('ll2'), 'receipts/ll1/a.jpg')));
    await assertFails(getBytes(ref(st('s1'), 'receipts/ll1/a.jpg')));
  });

  it('nobody uploads into another folder, over 5 MB, or a file that is not a picture', async () => {
    await assertFails(uploadBytes(ref(st('ll2'), 'receipts/ll1/a.jpg'), new Uint8Array(16), image));
    await assertFails(uploadBytes(ref(st('ll1'), 'receipts/ll1/big.jpg'), new Uint8Array(5 * 1024 * 1024), image));
    await assertFails(uploadBytes(ref(st('ll1'), 'receipts/ll1/x.jpg'), new Uint8Array(16), { contentType: 'text/html' }));
    await assertFails(uploadBytes(ref(st('ll1'), 'receipts/ll1/x.svg'), new Uint8Array(16), { contentType: 'image/svg+xml' }));
  });

  it('a receipt is not deleted by its landlord after it is sent (the app names every file anew)', async () => {
    await assertSucceeds(uploadBytes(ref(st('ll1'), 'receipts/ll1/a.jpg'), new Uint8Array(16), image));
    await assertFails(deleteObject(ref(st('ll1'), 'receipts/ll1/a.jpg')));
  });
});

describe('billing: provider payments', () => {
  beforeEach(async () => {
    await withDb(env, (d) => setDoc(doc(d, 'payments', 'paymob-1'), { orderId: 'o1', amountCents: 10000, success: true }));
  });

  it('only an administrator reads them; nobody writes them', async () => {
    await assertSucceeds(getDoc(doc(db('admin1'), 'payments', 'paymob-1')));
    await assertSucceeds(getDocs(query(collection(db('admin1'), 'payments'), limit(50))));
    for (const uid of ['ll1', 's1']) {
      await assertFails(getDoc(doc(db(uid), 'payments', 'paymob-1')));
      await assertFails(getDocs(query(collection(db(uid), 'payments'), limit(50))));
    }
    for (const uid of ['ll1', 'admin1']) {
      await assertFails(setDoc(doc(db(uid), 'payments', 'paymob-2'), { orderId: 'o1', success: true }));
      await assertFails(updateDoc(doc(db(uid), 'payments', 'paymob-1'), { flag: '' }));
      await assertFails(deleteDoc(doc(db(uid), 'payments', 'paymob-1')));
    }
  });
});
