// Listings hidden from students (properties/{id}.hidden): only the functions write the mark, a hidden
// listing takes no booking or visit request, and its owner can still edit it.
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteField,
  doc,
  getDoc,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import {
  NOW,
  authFor,
  bookingDoc,
  favoriteBatch,
  listing,
  makeEnv,
  newListing,
  seedBaseline,
  viewBatch,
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

const p1 = (d) => doc(d, 'properties', 'p1');
const stored = async (pid = 'p1') => {
  let data;
  await withDb(env, async (d) => {
    data = (await getDoc(doc(d, 'properties', pid))).data();
  });
  return data;
};
// As the functions write it.
const setHidden = (hidden = true, pid = 'p1') => withDb(env, (d) => updateDoc(doc(d, 'properties', pid), { hidden }));
const request = (uid, over = {}) => addDoc(collection(db(uid), 'bookings'), bookingDoc(over));

// What the app writes for a listing edit: every field but the server-managed ones.
const editable = (full) => {
  const {
    landlordId, rating, reviewCount, views, favoritesCount, featured, createdAt, ...rest
  } = full;
  return rest;
};

describe('a listing the landlord paused', () => {
  const pause = (uid, value = true, pid = 'p1') => updateDoc(doc(db(uid), 'properties', pid), { pausedByOwner: value });

  it('only its owner pauses and resumes it, with a true or false', async () => {
    await assertSucceeds(pause('ll1', true));
    await assertSucceeds(pause('ll1', false));
    await assertFails(pause('ll2', true));
    await assertFails(pause('s2', true));
    for (const bad of ['yes', 1, null]) await assertFails(pause('ll1', bad));
  });

  it('a visit and a move-in are refused while it is paused, and taken again once it is resumed', async () => {
    for (const over of [{}, { kind: 'booking', timeSlot: 'Move-in', durationMonths: 9 }]) {
      await assertSucceeds(pause('ll1', true));
      await assertFails(request('s2', over));
      await assertSucceeds(pause('ll1', false));
      await assertSucceeds(request('s2', over));
    }
  });

  it('a request made before still goes on: the student cancels, the landlord accepts or rejects', async () => {
    await assertSucceeds(pause('ll1', true));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('the server\'s pause for being over the plan is apart: the owner cannot set or clear it, and it takes no request', async () => {
    await assertFails(updateDoc(p1(db('ll1')), { paused: true }));
    await withDb(env, (d) => updateDoc(doc(d, 'properties', 'p1'), { paused: true, pausedReason: 'slots' }));
    await assertFails(request('s2'));
    await assertFails(updateDoc(p1(db('ll1')), { paused: false }));
    await assertSucceeds(pause('ll1', false));
    await assertFails(request('s2'));
  });

  it('a new listing can be created paused, and a later edit may keep it', async () => {
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1', { pausedByOwner: true })));
    await assertFails(newListing(db('ll1'), 'p4', listing('ll1', { pausedByOwner: 'x' })));
  });
});

describe('requests for a hidden listing', () => {
  it('a visit and a move-in are refused, and taken again once it is shown', async () => {
    const visit = {};
    const moveIn = { kind: 'booking', timeSlot: 'Move-in', durationMonths: 9 };
    for (const over of [visit, moveIn]) {
      await setHidden(true);
      await assertFails(request('s2', over));
      await setHidden(false);
      await assertSucceeds(request('s2', over));
    }
  });

  it('a listing that never had the mark takes requests, and the mark of one listing leaves the others', async () => {
    assert.equal((await stored()).hidden, undefined);
    await assertSucceeds(request('s2'));
    await setHidden(true, 'p2');
    await assertSucceeds(request('s2', { date: bookingDoc().date, notes: 'Again.' }));
    await assertFails(request('s2', { propertyId: 'p2', propertyTitle: 'Garden Studio', landlordId: 'll2' }));
  });

  it('the request cannot say for itself that the listing is shown', async () => {
    await setHidden(true);
    await assertFails(request('s2', { hidden: false }));
  });

  it('the student can still cancel, and the landlord reject, a request made before', async () => {
    await setHidden(true);
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
    await withDb(env, (d) => updateDoc(doc(d, 'bookings', 'b1'), { status: 'Pending' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', updatedBy: 'll1' }));
  });
});

describe('nobody writes the mark', () => {
  it('a listing cannot be created with it', async () => {
    for (const forged of [false, true, null]) {
      await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { hidden: forged })));
      await assertFails(newListing(db('admin1'), 'p3', listing('admin1', { hidden: forged })));
    }
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
  });

  it('the owner can neither add, change nor remove it, alone or inside an edit', async () => {
    const d = db('ll1');
    for (const value of [true, false, null]) {
      await assertFails(updateDoc(p1(d), { hidden: value }));
      await assertFails(updateDoc(p1(d), { ...editable(listing('ll1')), hidden: value }));
    }
    await setHidden(true);
    await assertFails(updateDoc(p1(d), { hidden: false }));
    await assertFails(updateDoc(p1(d), { hidden: deleteField() }));
    await assertFails(updateDoc(p1(d), { description: 'New', hidden: false }));
    // Replacing the document would drop it.
    await assertFails(setDoc(p1(d), listing('ll1', { description: 'New' })));
    assert.equal((await stored()).hidden, true);
  });

  it('nor can an administrator, a student, or a counter step', async () => {
    for (const hidden of [true, false]) {
      await setHidden(hidden);
      for (const change of [{ hidden: !hidden }, { hidden: deleteField() }]) {
        await assertFails(updateDoc(p1(db('admin1')), change));
        await assertFails(updateDoc(p1(db('admin1')), { featured: true, ...change }));
        await assertFails(updateDoc(p1(db('s1')), change));
        await assertFails(updateDoc(p1(db('ll2')), change));
      }
    }
    // A view counted by a student cannot carry a change of the mark with it.
    await setHidden(true);
    const d = db('s1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p1', 'viewedBy', 's1'), {});
    batch.update(p1(d), { views: 1, hidden: false });
    await assertFails(batch.commit());
  });
});

describe('nobody writes the count of requests', () => {
  it('not at creation, and not the owner, an administrator or a student afterwards', async () => {
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { requestsCount: 50 })));
    for (const uid of ['ll1', 'admin1', 's1']) {
      await assertFails(updateDoc(p1(db(uid)), { requestsCount: 50 }));
    }
    // The owner still edits a listing that carries one.
    await withDb(env, (d) => updateDoc(p1(d), { requestsCount: 2 }));
    await assertSucceeds(updateDoc(p1(db('ll1')), { description: 'New' }));
    await assertFails(updateDoc(p1(db('ll1')), { description: 'Newer', requestsCount: 3 }));
  });
});

describe('a hidden listing stays its owner’s to keep', () => {
  beforeEach(() => setHidden(true));

  it('the owner edits it, changes its availability and its photos, and the mark stays', async () => {
    const d = db('ll1');
    const edit = editable(listing('ll1', { description: 'Repainted.', monthlyRent: 6500 }));
    // The app's save: the listing and its private phone number in one batch.
    const save = writeBatch(d);
    save.update(p1(d), edit);
    save.set(doc(d, 'properties', 'p1', 'private', 'contact'), { phone: '0100000009' });
    await assertSucceeds(save.commit());
    await assertSucceeds(updateDoc(p1(d), { availability: 'Fully Booked' }));
    await assertSucceeds(updateDoc(p1(d), { availability: 'Available', availableBeds: 1 }));
    await assertSucceeds(updateDoc(p1(d), { photos: ['https://example.test/a.jpg'] }));
    await assertSucceeds(updateDoc(p1(d), { photos: [] }));
    await assertSucceeds(updateDoc(p1(d), { landlordName: 'New Name', landlordAvatarUrl: null }));
    const now = await stored();
    assert.equal(now.hidden, true);
    assert.equal(now.monthlyRent, 6500);
    assert.equal(now.createdAt, NOW);
  });

  it('administrators still feature and inspect it, and students still count views and saves', async () => {
    await assertSucceeds(updateDoc(p1(db('admin1')), { featured: true }));
    await assertSucceeds(viewBatch(db('s1'), 's1', 'p1'));
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', true));
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', false));
    assert.equal((await stored()).hidden, true);
  });

  it('the owner reads why: their own suspension and verification, which others cannot', async () => {
    await withDb(env, async (d) => {
      await setDoc(doc(d, 'suspensions', 'll1'), { reason: 'x', adminId: 'admin1', createdAt: NOW });
      await setDoc(doc(d, 'verifications', 'll1'), { role: 'landlord', status: 'revoked' });
    });
    for (const collectionName of ['suspensions', 'verifications']) {
      await assertSucceeds(getDoc(doc(db('ll1'), collectionName, 'll1')));
      await assertFails(getDoc(doc(db('s1'), collectionName, 'll1')));
    }
    // Reading a suspension that is not there is allowed to the account too.
    await assertSucceeds(getDoc(doc(db('ll2'), 'suspensions', 'll2')));
  });
});
