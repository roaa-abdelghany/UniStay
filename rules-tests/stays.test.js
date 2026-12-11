// Only real visitors review, and reviews cannot be laundered away: stays (written by the functions),
// the stay a review needs, and the deletion of a reviewed listing.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  query,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import {
  addMarker,
  addReviewTx,
  authFor,
  deleteListing,
  listing,
  makeEnv,
  profile,
  putStay,
  reviewDoc,
  seedBaseline,
  stayDay,
  stayDoc,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const noStay = (uid, pid = 'p1') => withDb(env, (d) => deleteDoc(doc(d, 'stays', `${pid}__${uid}`)));

// The app's review write with a stay of the client's own making in the same batch.
function reviewWithForgedStay(d, stayId = 'p1__s1') {
  const batch = writeBatch(d);
  batch.set(doc(d, 'stays', stayId), stayDoc('s1'));
  batch.set(doc(d, 'reviews', 'p1__s1'), reviewDoc());
  addMarker(batch, d, 's1');
  batch.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
  return batch.commit();
}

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

describe('stays', () => {
  it('a stay is read by its student, its landlord and an admin, and by nobody else', async () => {
    for (const uid of ['s1', 'll1', 'admin1']) await assertSucceeds(getDoc(doc(db(uid), 'stays', 'p1__s1')));
    for (const uid of ['s2', 'll2', null]) await assertFails(getDoc(doc(db(uid), 'stays', 'p1__s1')));
  });

  // The app asks with this query, which also answers when there is no stay.
  it('a student asks for their own stay at a listing, and cannot ask for another student\'s', async () => {
    const ask = (as, studentId, propertyId = 'p1') =>
      getDocs(query(collection(db(as), 'stays'),
        where('studentId', '==', studentId), where('propertyId', '==', propertyId), limit(1)));
    await assertSucceeds(ask('s1', 's1'));
    await assertSucceeds(ask('s1', 's1', 'p2'));
    await assertFails(ask('s2', 's1'));
    await assertFails(getDocs(query(collection(db('s1'), 'stays'), limit(1))));
  });

  it('no client writes a stay: not its student, its landlord or an admin', async () => {
    for (const uid of ['s1', 'll1', 'admin1']) {
      await assertFails(setDoc(doc(db(uid), 'stays', 'p2__s1'), stayDoc('s1', 'p2')));
      await assertFails(updateDoc(doc(db(uid), 'stays', 'p1__s1'), { fromDay: stayDay(-30) }));
      await assertFails(deleteDoc(doc(db(uid), 'stays', 'p1__s1')));
    }
  });
});

describe('a review needs a stay that has begun', () => {
  it('without a stay there is no review', async () => {
    await noStay('s1');
    await assertFails(addReviewTx(db('s1'), 's1', 'p1', 4));
  });

  it('a stay at another listing, or of another student, does not count', async () => {
    await noStay('s1');
    await putStay(env, 's1', 'p2');
    // s2 keeps the baseline stay at p1.
    await assertFails(addReviewTx(db('s1'), 's1', 'p1', 4));
  });

  it('a stay still ahead does not count yet', async () => {
    for (const days of [1, 30]) {
      await putStay(env, 's1', 'p1', stayDay(days));
      await assertFails(addReviewTx(db('s1'), 's1', 'p1', 4));
    }
  });

  it('a stay that begins today allows the review', async () => {
    await putStay(env, 's1', 'p1', stayDay(0));
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
  });

  it('a forged stay is refused, in the review batch or ahead of it', async () => {
    await noStay('s1');
    await assertFails(reviewWithForgedStay(db('s1')));
    await assertFails(setDoc(doc(db('s1'), 'stays', 'p1__s1'), stayDoc('s1')));
    await assertFails(addReviewTx(db('s1'), 's1', 'p1', 4));
    // Moving a real future stay forward is forging one too.
    await putStay(env, 's1', 'p1', stayDay(10));
    await assertFails(reviewWithForgedStay(db('s1')));
  });

  // The review write already looks up many documents: a rate-limit record adds to them.
  it('the review stays within the lookup limit with a rate-limit record present', async () => {
    await withDb(env, (d) =>
      setDoc(doc(d, 'rateLimits', 's1'), { blockedUntil: Timestamp.fromMillis(Date.now() - 60000), counters: {} }));
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
  });
});

describe('deleting a reviewed listing', () => {
  const reviewed = (over = {}) =>
    withDb(env, async (d) => {
      await setDoc(doc(d, 'properties', 'p1'), listing('ll1', { rating: 4, reviewCount: 1, ...over }));
      await setDoc(doc(d, 'reviews', 'p1__s1'), reviewDoc());
    });

  it('its owner cannot delete it, with the app\'s batch or a bare delete', async () => {
    await reviewed();
    await assertFails(deleteListing(db('ll1'), 'p1'));
    await withDb(env, (d) => setDoc(doc(d, 'propertyIds', 'p1'), { landlordId: 'll1' }));
    await assertFails(deleteDoc(doc(db('ll1'), 'properties', 'p1')));
  });

  it('its owner cannot clear the count first, alone or in the same batch', async () => {
    await reviewed();
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { reviewCount: 0 }));
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'properties', 'p1'), { reviewCount: 0 });
    batch.delete(doc(d, 'reviews', 'p1__s1'));
    await assertFails(batch.commit());
  });

  it('an admin can delete it', async () => {
    await reviewed();
    await assertSucceeds(deleteListing(db('admin1'), 'p1'));
  });

  it('its owner may delete it once an admin has removed the last review', async () => {
    await reviewed({ rating: 0, reviewCount: 0 });
    await assertSucceeds(deleteListing(db('ll1'), 'p1'));
  });

  it('an older listing without a review count can still be deleted by its owner', async () => {
    await withDb(env, async (d) => {
      await setDoc(doc(d, 'users', 'll1'), profile('ll1', 'landlord'));
      const { reviewCount, ...old } = listing('ll1');
      await setDoc(doc(d, 'properties', 'p1'), old);
    });
    await assertSucceeds(deleteListing(db('ll1'), 'p1'));
  });
});
