// The inspection mark of a listing (properties/{id}.inspection): written and removed by
// administrators only, beside their activity log entry; owners can neither create it nor touch it.
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteField,
  doc,
  getDoc,
  runTransaction,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import {
  DAY_MS,
  HOUR,
  addReviewTx,
  authFor,
  favoriteBatch,
  listing,
  makeEnv,
  newListing,
  seedBaseline,
  stayDay,
  viewBatch,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();
const unverified = (uid) =>
  env.authenticatedContext(uid, { ...authFor(uid), email_verified: false }).firestore();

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

// A day as the mark holds it, `days` from today as the rules count it.
const day = (days = 0) => String(stayDay(days)).replace(/(\d{4})(\d{2})(\d{2})/, '$1-$2-$3');
const mark = (over = {}) => ({ date: day(-1), note: 'Visited: matches the listing.', at: Date.now(), ...over });

const p1 = (d) => doc(d, 'properties', 'p1');
const stored = async (pid = 'p1') => {
  let data;
  await withDb(env, async (d) => {
    data = (await getDoc(doc(d, 'properties', pid))).data();
  });
  return data;
};
// Marks p1 as an administrator did earlier.
const putMark = (value = mark({ at: Date.now() - DAY_MS }), pid = 'p1') =>
  withDb(env, (d) => updateDoc(doc(d, 'properties', pid), { inspection: value }));

// What the app writes for a listing edit: every field but the server-managed ones.
const editable = (full) => {
  const {
    landlordId, rating, reviewCount, views, favoritesCount, featured, createdAt, ...rest
  } = full;
  return rest;
};

// The dashboard's write (core setInspection): a transaction with the mark and its log entry.
const markTx = (uid, value, pid = 'p1') => {
  const d = db(uid);
  return runTransaction(d, async (tx) => {
    const ref = doc(d, 'properties', pid);
    await tx.get(ref);
    tx.update(ref, { inspection: value ?? deleteField() });
    tx.set(doc(collection(d, 'adminLog')), {
      adminId: uid,
      action: value ? 'listing_inspected' : 'listing_inspection_removed',
      targetId: pid,
      summary: 'Nile View Flat',
      createdAt: Date.now(),
    });
  });
};

describe('an owner and the inspection mark', () => {
  it('cannot create a listing that carries one, in any shape', async () => {
    for (const forged of [mark(), null, true, '2026-01-01', {}]) {
      await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { inspection: forged })));
    }
    for (const field of ['inspected', 'inspectedAt', 'inspectionNote', 'inspectionDate']) {
      await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { [field]: day(-1) })));
    }
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
  });

  it('cannot add one to their listing, alone or inside an edit', async () => {
    const d = db('ll1');
    await assertFails(updateDoc(p1(d), { inspection: mark() }));
    await assertFails(updateDoc(p1(d), { inspection: null }));
    await assertFails(updateDoc(p1(d), { 'inspection.date': day(-1) }));
    await assertFails(updateDoc(p1(d), { ...editable(listing('ll1')), description: 'New', inspection: mark() }));
    await assertFails(setDoc(p1(d), listing('ll1', { inspection: mark() })));
    // Not with the log entry an administrator would write either.
    await assertFails(markTx('ll1', mark()));
    assert.equal((await stored()).inspection, undefined);
  });

  it('cannot change or remove one', async () => {
    await putMark();
    const d = db('ll1');
    for (const change of [
      { inspection: mark() },
      { 'inspection.date': day(0) },
      { 'inspection.note': 'Inspected twice.' },
      { 'inspection.at': Date.now() },
      { inspection: deleteField() },
      { inspection: null },
      { title: 'Renamed', inspection: deleteField() },
    ]) {
      await assertFails(updateDoc(p1(d), change));
    }
    // Replacing the whole listing would drop it.
    await assertFails(setDoc(p1(d), listing('ll1')));
    await assertFails(markTx('ll1', null));
  });

  it('can still edit everything else of an inspected listing', async () => {
    const kept = mark({ at: 5 });
    await putMark(kept);
    const d = db('ll1');
    await assertSucceeds(updateDoc(p1(d), editable(listing('ll1', { description: 'Brighter.', monthlyRent: 6500 }))));
    await assertSucceeds(updateDoc(p1(d), { availability: 'Fully Booked', availableBeds: 0 }));
    // A rewrite is accepted; the server then takes the mark off (functions tests).
    await assertSucceeds(updateDoc(p1(d), { title: 'Another Flat' }));
    assert.deepEqual((await stored()).inspection, kept);
  });

  it('cannot carry a mark to a new listing under a deleted id', async () => {
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
    await putMark(mark(), 'p3');
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.delete(doc(d, 'properties', 'p3'));
    await assertSucceeds(batch.commit());
    await assertFails(setDoc(doc(d, 'properties', 'p3'), listing('ll1', { inspection: mark() })));
    await assertFails(setDoc(doc(d, 'properties', 'p3'), listing('ll1')));
  });
});

describe('others and the inspection mark', () => {
  it('students, other landlords, unverified admins and signed-out callers cannot write it', async () => {
    const signedOut = env.unauthenticatedContext().firestore();
    for (const d of [db('s1'), db('ll2'), unverified('admin1'), signedOut]) {
      await assertFails(updateDoc(p1(d), { inspection: mark() }));
    }
    await putMark();
    for (const d of [db('s1'), db('ll2'), unverified('admin1'), signedOut]) {
      await assertFails(updateDoc(p1(d), { inspection: deleteField() }));
    }
  });

  it('it cannot ride on a view, a favourite or a review', async () => {
    await assertFails(updateDoc(p1(db('s1')), { views: 1, inspection: mark() }));
    const d = db('s1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p1', 'viewedBy', 's1'), {});
    batch.update(p1(d), { views: 1, inspection: mark() });
    await assertFails(batch.commit());
    await putMark();
    await assertFails(updateDoc(p1(d), { rating: 5, reviewCount: 1, inspection: deleteField() }));
    // Each of them still works on an inspected listing, and leaves the mark.
    await assertSucceeds(viewBatch(db('s1'), 's1', 'p1'));
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', true));
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    assert.ok((await stored()).inspection);
  });
});

describe('an administrator and the inspection mark', () => {
  it('marks a listing, replaces the mark and removes it, each with its log entry', async () => {
    await assertSucceeds(markTx('admin1', mark()));
    await assertSucceeds(markTx('admin1', mark({ date: day(0), note: 'م'.repeat(200) })));
    assert.equal((await stored()).inspection.date, day(0));
    await assertSucceeds(markTx('admin1', null));
    assert.equal((await stored()).inspection, undefined);
    // The log accepts both actions, and stays append-only for others.
    await assertFails(addDoc(collection(db('ll1'), 'adminLog'), {
      adminId: 'll1', action: 'listing_inspected', targetId: 'p1', summary: '', createdAt: Date.now(),
    }));
  });

  it('writes only a well-formed mark', async () => {
    const d = db('admin1');
    const bad = {
      'no day': { note: 'ok', at: Date.now() },
      'no note': { date: day(-1), at: Date.now() },
      'no time': { date: day(-1), note: 'ok' },
      'another field': mark({ by: 'admin1' }),
      'a day in another format': mark({ date: '01/02/2026' }),
      'a month that does not exist': mark({ date: '2026-13-01' }),
      'text after the day': mark({ date: `${day(-1)}x` }),
      'a numeric day': mark({ date: stayDay(-1) }),
      'a day to come': mark({ date: day(1) }),
      'an empty note': mark({ note: '' }),
      'a blank note': mark({ note: '   ' }),
      'a long note': mark({ note: 'x'.repeat(201) }),
      'a note that is a list': mark({ note: ['ok'] }),
      'a time to come': mark({ at: Date.now() + 2 * HOUR }),
      'no real time': mark({ at: 0 }),
      'a server timestamp': mark({ at: Timestamp.now() }),
    };
    for (const [what, value] of Object.entries(bad)) {
      await assert.doesNotReject(assertFails(updateDoc(p1(d), { inspection: value })), what);
    }
    for (const value of [null, true, 'yes', []]) {
      await assertFails(updateDoc(p1(d), { inspection: value }));
    }
  });

  it('changes nothing else of the listing with it', async () => {
    const d = db('admin1');
    await assertFails(updateDoc(p1(d), { inspection: mark(), title: 'Renamed' }));
    await assertFails(updateDoc(p1(d), { inspection: mark(), featured: true }));
    await assertFails(updateDoc(p1(d), { inspection: mark(), rating: 5 }));
    // Featuring and rating fixes still work on an inspected listing.
    await assertSucceeds(updateDoc(p1(d), { inspection: mark() }));
    await assertSucceeds(updateDoc(p1(d), { featured: true }));
    await assertSucceeds(updateDoc(p1(d), { rating: 0, reviewCount: 0 }));
  });
});

// The listing rules are close to the 1000 expressions a request may evaluate.
describe('the largest listing, inspected', () => {
  const long = (n) => 'x'.repeat(n);
  const service = { name: long(180), type: 'transport', distance: '200 m' };
  const largest = () => listing('ll1', {
    title: long(120),
    address: long(200),
    area: long(200),
    additionalCosts: long(500),
    description: long(3000),
    rooms: 50,
    photos: Array(12).fill(long(2000)),
    amenities: Array(30).fill(long(50)),
    rules: Array(30).fill(long(100)),
    keywords: Array(200).fill(long(200)),
    videoUrl: `https://v.test/${long(1980)}`,
    landlordAvatarUrl: long(2000),
    nearbyServices: Array(3).fill(service),
  });

  it('is created, marked, edited whole with its pin by its owner, and unmarked', async () => {
    // The costliest checks as well: enforcement on, and an expired rate-limit record.
    await withDb(env, async (d) => {
      await setDoc(doc(d, 'config', 'verification'), { enforced: true });
      await setDoc(doc(d, 'verifications', 'll1'), { status: 'approved' });
      await setDoc(doc(d, 'rateLimits', 'll1'), { blockedUntil: new Date(Date.now() - 1000) });
    });
    await assertSucceeds(newListing(db('ll1'), 'big', largest()));
    await assertSucceeds(markTx('admin1', mark({ note: long(200) }), 'big'));
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'properties', 'big'), {
      ...editable(largest()),
      title: 'y'.repeat(120),
      university: 'Cairo University, Giza',
      lat: 30.0439,
      distanceKm: 1.8,
      nearbyServices: Array(3).fill({ ...service, name: 'n'.repeat(180) }),
    });
    batch.set(doc(d, 'properties', 'big', 'private', 'contact'), { phone: '0111111111' });
    await assertSucceeds(batch.commit());
    await assertSucceeds(markTx('admin1', null, 'big'));
  });
});
