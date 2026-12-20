// Firestore security rules. Each policy item has an allowed case and the abuse case it blocks.
import assert from 'node:assert/strict';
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
  increment,
} from 'firebase/firestore';
import {
  CATS,
  HOUR,
  NOW,
  addMarker,
  addReviewTx,
  authFor,
  markerRef,
  dayFromNow,
  favoriteBatch,
  listing,
  deleteListing,
  makeEnv,
  newListing,
  profile,
  putStay,
  seedBaseline,
  signUpBatch,
  viewBatch,
  withDb,
} from './helpers.js';

let env;
// Signed-in sessions carry a verified token (see authFor); no uid means anonymous.
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const unverified = (uid) =>
  env.authenticatedContext(uid, { email: `${uid}@cu.edu.eg`, email_verified: false }).firestore();
const withEmail = (uid, email) => env.authenticatedContext(uid, { email, email_verified: true }).firestore();
const blockUntil = (uid, ms) =>
  withDb(env, (d) => setDoc(doc(d, 'rateLimits', uid), { blockedUntil: Timestamp.fromMillis(ms), counters: {} }));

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

describe('admins', () => {
  it('admins: a user can read only their own admin doc', async () => {
    await assertSucceeds(getDoc(doc(db('admin1'), 'admins', 'admin1')));
    await assertFails(getDoc(doc(db('s1'), 'admins', 'admin1')));
  });

  it('admins: nobody can write the admin list, not even an admin', async () => {
    await assertFails(setDoc(doc(db('admin1'), 'admins', 'admin2'), { granted: NOW }));
    await assertFails(deleteDoc(doc(db('admin1'), 'admins', 'admin1')));
  });

  it('admins: an unverified admin has no admin rights', async () => {
    await assertFails(updateDoc(doc(unverified('admin1'), 'properties', 'p1'), { featured: true }));
    await assertFails(getDocs(collection(unverified('admin1'), 'reports')));
  });
});

describe('users (profiles)', () => {
  it('users: owner creates a profile with the student or landlord role, in one batch with the roles record', async () => {
    await assertSucceeds(signUpBatch(db('s3'), 's3', 'student'));
    await assertSucceeds(signUpBatch(db('ll3'), 'll3', 'landlord'));
  });

  it('users: a profile cannot be created without its roles record in the same batch', async () => {
    await assertFails(setDoc(doc(db('s3'), 'users', 's3'), profile('s3', 'student')));
  });

  it('users: cannot create a profile with an admin or unknown role', async () => {
    await assertFails(signUpBatch(db('s3'), 's3', 'admin'));
  });

  it('users: the roles record must match the profile role', async () => {
    const d = db('s3');
    const batch = writeBatch(d);
    batch.set(doc(d, 'users', 's3'), profile('s3', 'student'));
    batch.set(doc(d, 'roles', 's3'), { role: 'landlord' });
    await assertFails(batch.commit());
  });

  it('users: cannot create a profile for another uid', async () => {
    await assertFails(signUpBatch(db('s3'), 's4', 'student'));
  });

  it('users: a roles record is created only by its owner, once, and never updated or deleted', async () => {
    await assertFails(setDoc(doc(db('s2'), 'roles', 's1'), { role: 'student' }));
    await assertFails(updateDoc(doc(db('s1'), 'roles', 's1'), { role: 'landlord' }));
    await assertFails(deleteDoc(doc(db('s1'), 'roles', 's1')));
    await assertSucceeds(getDoc(doc(db('s1'), 'roles', 's1')));
    await assertFails(getDoc(doc(db('s2'), 'roles', 's1')));
  });

  it('users: name must be 1..100 characters on create and update', async () => {
    await assertFails(signUpBatch(db('s3'), 's3', 'student', { name: '' }));
    await assertFails(signUpBatch(db('s3'), 's3', 'student', { name: 'x'.repeat(101) }));
    await assertSucceeds(signUpBatch(db('s3'), 's3', 'student', { name: 'x'.repeat(100) }));
    await assertFails(updateDoc(doc(db('s1'), 'users', 's1'), { name: '' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1'), { name: 'Sam' }));
  });

  it('users: language is optional and only en or ar', async () => {
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1'), { language: 'ar' }));
    await assertFails(updateDoc(doc(db('s1'), 'users', 's1'), { language: 'fr' }));
    await assertSucceeds(signUpBatch(db('s3'), 's3', 'student', { language: 'en' }));
    await assertFails(signUpBatch(db('s4'), 's4', 'student', { language: 'de' }));
  });

  it('users: owner may update profile fields but cannot change their role', async () => {
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1'), { budget: 7000, favorites: ['p1'] }));
    await assertFails(updateDoc(doc(db('s1'), 'users', 's1'), { role: 'landlord' }));
  });

  it('users: a deleted profile cannot come back with another role', async () => {
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1')));
    await assertFails(setDoc(doc(db('s1'), 'users', 's1'), profile('s1', 'landlord')));
    await assertSucceeds(setDoc(doc(db('s1'), 'users', 's1'), profile('s1', 'student')));
  });

  it('users: profile readable only by the owner or an admin', async () => {
    await assertSucceeds(getDoc(doc(db('s1'), 'users', 's1')));
    await assertSucceeds(getDoc(doc(db('admin1'), 'users', 's1')));
    await assertFails(getDoc(doc(db('s2'), 'users', 's1')));
    await assertFails(getDoc(doc(db(), 'users', 's1')));
  });

  it('users: only the owner can delete their profile, and only while its roles record exists', async () => {
    await assertFails(deleteDoc(doc(db('s2'), 'users', 's1')));
    await withDb(env, (d) => deleteDoc(doc(d, 'roles', 's2')));
    await assertFails(deleteDoc(doc(db('s2'), 'users', 's2')));
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1')));
  });

  it('devices: the owner registers, updates and removes a push token keyed by the token', async () => {
    const dev = (over = {}) => ({ token: 'tok-1', platform: 'android', updatedAt: NOW, authTime: 0, ...over });
    await assertSucceeds(setDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-1'), dev()));
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-1'), { updatedAt: NOW + 1 }));
    await assertSucceeds(getDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-1')));
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-1')));
  });

  it('devices: the record carries the sign-in time of the caller, nothing else', async () => {
    const signedInAt = 1700000000;
    const d = env
      .authenticatedContext('s1', { ...authFor('s1'), auth_time: signedInAt })
      .firestore();
    const ref = doc(d, 'users', 's1', 'devices', 'tok-3');
    const dev = { token: 'tok-3', platform: 'android', updatedAt: NOW };
    await assertFails(setDoc(ref, dev));
    await assertFails(setDoc(ref, { ...dev, authTime: signedInAt + 1 }));
    await assertFails(setDoc(ref, { ...dev, authTime: String(signedInAt) }));
    await assertSucceeds(setDoc(ref, { ...dev, authTime: signedInAt }));
  });

  it('devices: an unverified account cannot register one, but can read and remove its own', async () => {
    const ref = (d) => doc(d, 'users', 's1', 'devices', 'tok-4');
    const dev = { token: 'tok-4', platform: 'android', updatedAt: NOW, authTime: 0 };
    await assertFails(setDoc(ref(unverified('s1')), dev));
    await withDb(env, (d) => setDoc(ref(d), dev));
    await assertFails(updateDoc(ref(unverified('s1')), { updatedAt: NOW + 1 }));
    await assertSucceeds(getDoc(ref(unverified('s1'))));
    await assertSucceeds(deleteDoc(ref(unverified('s1'))));
  });

  it('devices: another user cannot touch them, and the shape is fixed', async () => {
    const dev = { token: 'tok-2', platform: 'ios', updatedAt: NOW, authTime: 0 };
    await assertFails(setDoc(doc(db('s2'), 'users', 's1', 'devices', 'tok-2'), dev));
    await assertFails(getDoc(doc(db('s2'), 'users', 's1', 'devices', 'tok-2')));
    await assertFails(setDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-2'), { ...dev, token: 'other' }));
    await assertFails(setDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-2'), { ...dev, extra: 1 }));
    await assertFails(setDoc(doc(db('s1'), 'users', 's1', 'devices', 'tok-2'), { ...dev, updatedAt: 'now' }));
  });
});

describe('notifications (inbox)', () => {
  const note = (over = {}) => ({
    title: 'New Booking Request',
    body: 'Sam asked for a visit.',
    type: 'booking',
    read: false,
    createdAt: NOW,
    senderId: 's1',
    ...over,
  });

  it('notifications: owner reads and marks read, but cannot edit other fields', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'll1', 'notifications', 'n1'), note({ senderId: 's1' })));
    await assertSucceeds(getDoc(doc(db('ll1'), 'users', 'll1', 'notifications', 'n1')));
    await assertFails(updateDoc(doc(db('ll1'), 'users', 'll1', 'notifications', 'n1'), { title: 'Hacked' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'users', 'll1', 'notifications', 'n1'), { read: true }));
  });

  it('notifications: stranger cannot read another inbox', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'll1', 'notifications', 'n1'), note()));
    await assertFails(getDoc(doc(db('s2'), 'users', 'll1', 'notifications', 'n1')));
  });

  it('notifications: clients cannot write inbox entries, not even to themselves (the functions write them)', async () => {
    await assertFails(setDoc(doc(db('s1'), 'users', 's1', 'notifications', 'self1'), note({ senderId: 's1' })));
  });

  it('notifications: a booking party cannot notify the other party on that booking', async () => {
    await assertFails(
      setDoc(doc(db('ll1'), 'users', 's1', 'notifications', 'n1'), note({ senderId: 'll1', bookingId: 'b1' })),
    );
    await assertFails(
      setDoc(doc(db('s1'), 'users', 'll1', 'notifications', 'n2'), note({ senderId: 's1', bookingId: 'b1' })),
    );
  });

  it('notifications: a stranger cannot notify anyone, with or without a booking id', async () => {
    await assertFails(
      setDoc(doc(db('s2'), 'users', 's1', 'notifications', 'forged'), note({ senderId: 's2', bookingId: 'b1' })),
    );
    await assertFails(setDoc(doc(db('s2'), 'users', 's1', 'notifications', 'spam'), note({ senderId: 's2' })));
  });

  it('notifications: owner may delete their own notification only', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 's1', 'notifications', 'n9'), note())); // rules-disabled seed
    await assertFails(deleteDoc(doc(db('s2'), 'users', 's1', 'notifications', 'n9')));
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1', 'notifications', 'n9')));
  });

  // The query and the batches of "Clear all" (deleteAllBefore in the core repository).
  it('notifications: the owner clears older entries 450 at a time, and newer ones stay; a stranger cannot', async () => {
    await withDb(env, async (d) => {
      for (let from = 0; from < 460; from += 230) {
        const seed = writeBatch(d);
        for (let i = from; i < from + 230; i++) {
          seed.set(doc(d, 'users', 's1', 'notifications', `old${i}`), note({ createdAt: NOW - 1 - i }));
        }
        await seed.commit();
      }
      await setDoc(doc(d, 'users', 's1', 'notifications', 'later'), note({ createdAt: NOW }));
    });
    const older = (d) => query(collection(d, 'users', 's1', 'notifications'), where('createdAt', '<', NOW), limit(450));
    await assertFails(getDocs(older(db('s2'))));
    const own = db('s1'); // one instance: a batch takes references of its own database only

    const sizes = [];
    for (;;) {
      const page = await assertSucceeds(getDocs(older(own)));
      if (page.empty) break;
      sizes.push(page.size);
      const batch = writeBatch(own);
      page.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
    }

    assert.deepEqual(sizes, [450, 10]);
    const left = await getDocs(query(collection(own, 'users', 's1', 'notifications'), limit(20)));
    assert.deepEqual(left.docs.map((d) => d.id), ['later']);
  });
});

describe('properties (listings)', () => {
  it('properties: any signed-in user can read listings, anonymous cannot', async () => {
    await assertSucceeds(getDocs(query(collection(db('s1'), 'properties'), limit(20))));
    await assertFails(getDocs(query(collection(db(), 'properties'), limit(20))));
  });

  it('properties: landlord creates a valid listing with zero counters', async () => {
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
  });

  it('properties: an unverified landlord cannot create a listing', async () => {
    await assertFails(newListing(unverified('ll1'), 'p3', listing('ll1')));
  });

  it('properties: a blocked landlord cannot create a listing until the block expires', async () => {
    await blockUntil('ll1', Date.now() + HOUR);
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1')));
    await blockUntil('ll1', Date.now() - 1000);
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
  });

  it('properties: a student cannot create a listing', async () => {
    await assertFails(newListing(db('s1'), 'p3', listing('s1')));
  });

  it('properties: landlord cannot create a listing owned by someone else', async () => {
    await assertFails(newListing(db('ll1'), 'p3', listing('ll2')));
  });

  it('properties: create rejects non-zero counters and featured=true', async () => {
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { rating: 5 })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { reviewCount: 3 })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { views: 100 })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { favoritesCount: 2 })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { featured: true })));
  });

  it('properties: listing content is validated (rent range, title, photo count, video URL scheme)', async () => {
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { monthlyRent: 0 })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { monthlyRent: 1000001 })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { title: '' })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { photos: Array(13).fill('https://x.test/a.jpg') })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { videoUrl: 'javascript:alert(1)' })));
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1', { videoUrl: 'https://youtu.be/abc' })));
  });

  it('properties: a new listing needs coordinates, both of them and within range', async () => {
    const { lat, lng, ...none } = listing('ll1');
    await assertFails(newListing(db('ll1'), 'p4', { ...none, lat: 30 }));
    await assertFails(newListing(db('ll1'), 'p4', { ...none, lng: 31 }));
    await assertFails(newListing(db('ll1'), 'p4', listing('ll1', { lat: 91 })));
    await assertFails(newListing(db('ll1'), 'p4', listing('ll1', { lng: -181 })));
    await assertFails(newListing(db('ll1'), 'p4', listing('ll1', { lat: 'north' })));
    await assertFails(newListing(db('ll1'), 'p4', none));
    // The range limits still hold when editing a listing whose distance is not being changed.
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { lat: 91 }));
  });

  it('properties: keywords are a list of at most 200 entries', async () => {
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { keywords: 'nile' })));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { keywords: Array(201).fill('x') })));
    await assertSucceeds(newListing(db('ll1'), 'p4', listing('ll1', { keywords: Array(200).fill('x') })));
  });

  it('properties: owner edits listing content', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { description: 'Renovated in 2026.' }));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { monthlyRent: 0 }));
  });

  it('properties: an unverified owner cannot edit their listing', async () => {
    await assertFails(updateDoc(doc(unverified('ll1'), 'properties', 'p1'), { description: 'x' }));
  });

  it('properties: owner cannot touch rating, counters, featured or ownership', async () => {
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { rating: 5 }));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { views: 900 }));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { favoritesCount: 50 }));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { landlordId: 'll2' }));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { createdAt: 1 }));
  });

  it('properties: landlord cannot feature their own listing', async () => {
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { featured: true }));
  });

  it('properties: admin can feature a listing (featured key only)', async () => {
    await assertSucceeds(updateDoc(doc(db('admin1'), 'properties', 'p1'), { featured: true }));
    await assertFails(updateDoc(doc(db('admin1'), 'properties', 'p1'), { featured: true, description: 'x' }));
  });

  it('properties: admin may correct rating and reviewCount', async () => {
    await assertSucceeds(updateDoc(doc(db('admin1'), 'properties', 'p1'), { rating: 0, reviewCount: 0 }));
    await assertFails(updateDoc(doc(db('admin1'), 'properties', 'p1'), { rating: 2, title: 'x' }));
  });

  it('views: a student counts one view with the view marker in the same batch', async () => {
    await assertSucceeds(viewBatch(db('s1'), 's1', 'p1'));
    await assertSucceeds(getDoc(doc(db('s1'), 'properties', 'p1', 'viewedBy', 's1')));
  });

  it('views: a counter bump without the marker is refused', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { views: increment(1) }));
  });

  it('views: a second view by the same student is refused (the marker exists)', async () => {
    await assertSucceeds(viewBatch(db('s1'), 's1', 'p1'));
    await assertFails(viewBatch(db('s1'), 's1', 'p1'));
  });

  it('views: the counter cannot be set or lowered, and a student cannot count for another student', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { views: 5 }));
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { views: increment(-1) }));
    await assertFails(viewBatch(db('s1'), 's2', 'p1'));
    await assertFails(viewBatch(db(), 's1', 'p1'));
  });

  it('views: the marker holds no data, is readable only by its student, and is never changed or removed', async () => {
    const d = db('s1');
    const withData = writeBatch(d);
    withData.set(doc(d, 'properties', 'p1', 'viewedBy', 's1'), { x: 1 });
    withData.update(doc(d, 'properties', 'p1'), { views: increment(1) });
    await assertFails(withData.commit());
    await assertSucceeds(viewBatch(d, 's1', 'p1'));
    await assertFails(getDoc(doc(db('s2'), 'properties', 'p1', 'viewedBy', 's1')));
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1', 'viewedBy', 's1'), {}));
    await assertFails(deleteDoc(doc(db('s1'), 'properties', 'p1', 'viewedBy', 's1')));
  });

  it('favorites: batched favorite (user doc arrayUnion + favoritesCount +1) is allowed', async () => {
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', true));
  });

  it('favorites: an unverified student cannot save a listing', async () => {
    const d = env.authenticatedContext('s1', { email: 's1@cu.edu.eg', email_verified: false }).firestore();
    await assertFails(favoriteBatch(d, 's1', 'p1', true));
  });

  it('favorites: counter bump without the matching favorites change is blocked (spam)', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { favoritesCount: increment(1) }));
  });

  it('favorites: a batch that bumps the counter by more than one is blocked', async () => {
    const d = db('s1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'users', 's1'), { favorites: ['p1', 'p2'] });
    batch.update(doc(d, 'properties', 'p1'), { favoritesCount: increment(2) });
    await assertFails(batch.commit());
  });

  it('favorites: a favorite batch cannot change the favorites of a different listing', async () => {
    // user adds p2 to favorites but bumps p1's counter
    const d = db('s1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'users', 's1'), { favorites: ['p2'] });
    batch.update(doc(d, 'properties', 'p1'), { favoritesCount: increment(1) });
    await assertFails(batch.commit());
  });

  it('favorites: unfavorite batch is allowed, but the counter cannot go below zero', async () => {
    await withDb(env, async (d) => {
      await setDoc(doc(d, 'users', 's2'), profile('s2', 'student', { favorites: ['p1'] }));
      await setDoc(doc(d, 'properties', 'p1'), listing('ll1', { favoritesCount: 1 }));
      await setDoc(doc(d, 'properties', 'p1', 'favoritedBy', 's2'), {});
    });
    await assertSucceeds(favoriteBatch(db('s2'), 's2', 'p1', false));
    await withDb(env, (d) => setDoc(doc(d, 'properties', 'p1'), listing('ll1', { favoritesCount: 0 })));
    await withDb(env, (d) => setDoc(doc(d, 'users', 's2'), profile('s2', 'student', { favorites: ['p1'] })));
    await assertFails(favoriteBatch(db('s2'), 's2', 'p1', false));
  });

  it('reviews via listing: batched review (review doc + rating/reviewCount) is allowed', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
  });

  it('rating tamper: changing rating or reviewCount without a review is blocked', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { rating: 5 }));
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1'), { reviewCount: 1 }));
  });

  it('reviews via listing: a second review by the same student is blocked', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await assertFails(addReviewTx(db('s1'), 's1', 'p1', 1));
  });

  it('reviews via listing: rating math must match the review being written', async () => {
    const d = db('s1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'reviews', 'p1__s1'), {
      propertyId: 'p1', userId: 's1', userName: 'User s1', rating: 1, comment: 'Bad.',
      categories: CATS, createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    batch.update(doc(d, 'properties', 'p1'), { rating: 5, reviewCount: 1 });
    await assertFails(batch.commit());
  });

  // p1 and p2 predate the registry, so the app's delete (deleteListing) writes it in the same batch.
  it('properties: owner may delete their listing; a stranger may not', async () => {
    await assertFails(deleteDoc(doc(db('s1'), 'properties', 'p1')));
    await assertSucceeds(deleteListing(db('ll1'), 'p1'));
  });

  it('properties: a listing is deleted only if its registry doc survives the delete', async () => {
    // A bare delete of a legacy listing would leave its id unregistered, so it is refused.
    await assertFails(deleteDoc(doc(db('ll1'), 'properties', 'p1')));
    await assertFails(deleteDoc(doc(db('admin1'), 'properties', 'p2')));
    // With the registry doc in place, the owner's own bare delete is allowed.
    await withDb(env, (d) => setDoc(doc(d, 'propertyIds', 'p1'), { landlordId: 'll1' }));
    await assertSucceeds(deleteDoc(doc(db('ll1'), 'properties', 'p1')));
  });

  it('properties: admin may delete any listing', async () => {
    await assertSucceeds(deleteListing(db('admin1'), 'p2'));
  });
});

describe('reviews', () => {
  it('reviews: student review is allowed only together with the listing counter bump', async () => {
    const lone = setDoc(doc(db('s1'), 'reviews', 'p1__s1'), {
      propertyId: 'p1', userId: 's1', userName: 'User s1', rating: 4, comment: 'Nice', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    await assertFails(lone);
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
  });

  it('reviews: id must be propertyId__uid', async () => {
    const d = db('s1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'reviews', 'anything'), {
      propertyId: 'p1', userId: 's1', userName: 'User s1', rating: 4, comment: 'Nice', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    batch.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
    addMarker(batch, d, 's1');
    await assertFails(batch.commit());
  });

  it('reviews: verifiedStudent must be true only for a university mail', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'sx'), profile('sx', 'student')));
    await putStay(env, 'sx');
    const d = withEmail('sx', 'sx@example.test');
    const claimed = writeBatch(d);
    claimed.set(doc(d, 'reviews', 'p1__sx'), {
      propertyId: 'p1', userId: 'sx', userName: 'User sx', rating: 4, comment: 'Nice', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    claimed.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
    addMarker(claimed, d, 'sx', 'p1', 'sx@example.test');
    await assertFails(claimed.commit());

    const honest = writeBatch(d);
    honest.set(doc(d, 'reviews', 'p1__sx'), {
      propertyId: 'p1', userId: 'sx', userName: 'User sx', rating: 4, comment: 'Nice', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: false,
    });
    honest.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
    addMarker(honest, d, 'sx', 'p1', 'sx@example.test');
    await assertSucceeds(honest.commit());
  });

  it('reviews: a lookalike domain is not a university mail', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'sy'), profile('sy', 'student')));
    await putStay(env, 'sy');
    const d = withEmail('sy', 'sy@evilcu.edu.eg');
    const batch = writeBatch(d);
    batch.set(doc(d, 'reviews', 'p1__sy'), {
      propertyId: 'p1', userId: 'sy', userName: 'User sy', rating: 4, comment: 'Nice', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    batch.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
    addMarker(batch, d, 'sy', 'p1', 'sy@evilcu.edu.eg');
    await assertFails(batch.commit());
  });

  it('reviews: the domain of an unlisted university is not a university mail', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'sz'), profile('sz', 'student')));
    await putStay(env, 'sz');
    const d = withEmail('sz', 'sz@futa.edu.ng');
    const review = (verifiedStudent) => {
      const batch = writeBatch(d);
      batch.set(doc(d, 'reviews', 'p1__sz'), {
        propertyId: 'p1', userId: 'sz', userName: 'User sz', rating: 4, comment: 'Nice', categories: CATS,
        createdAt: NOW, userAvatarUrl: null, verifiedStudent,
      });
      batch.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
      addMarker(batch, d, 'sz', 'p1', 'sz@futa.edu.ng');
      return batch.commit();
    };
    await assertFails(review(true));
    await assertSucceeds(review(false));
  });

  it('reviews: rating must be an integer 1..5', async () => {
    for (const stars of [0, 6, 3.5]) {
      await assertFails(addReviewTx(db('s1'), 's1', 'p1', stars));
    }
  });

  it('reviews: comment must be 1..1000 characters', async () => {
    await assertFails(addReviewTx(db('s1'), 's1', 'p1', 4, ''));
    await assertFails(addReviewTx(db('s1'), 's1', 'p1', 4, 'x'.repeat(1001)));
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4, 'x'.repeat(1000)));
  });

  it('reviews: a landlord cannot review', async () => {
    // With a stay, so that the role is what refuses.
    await putStay(env, 'll2');
    await assertFails(addReviewTx(db('ll2'), 'll2', 'p1', 5));
  });

  it('reviews: an unverified student cannot review', async () => {
    await assertFails(addReviewTx(unverified('s1'), 's1', 'p1', 4));
  });

  it('reviews: reviews are immutable, even for their author', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await assertFails(updateDoc(doc(db('s1'), 'reviews', 'p1__s1'), { rating: 5 }));
  });

  it('reviews: only an admin can delete, and the rating is recalculated in the same batch', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await assertFails(deleteDoc(doc(db('s1'), 'reviews', 'p1__s1')));
    const d = db('admin1');
    const batch = writeBatch(d);
    batch.delete(doc(d, 'reviews', 'p1__s1'));
    batch.update(doc(d, 'properties', 'p1'), { rating: 0, reviewCount: 0 });
    await assertSucceeds(batch.commit());
  });

  // s9 is a second account whose token carries s1's address in another letter case.
  const secondAccount = async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 's9'), profile('s9', 'student')));
    await putStay(env, 's9');
    return withEmail('s9', 'S1@CU.edu.eg');
  };
  const s9Review = (d, email) => {
    const batch = writeBatch(d);
    batch.set(doc(d, 'reviews', 'p1__s9'), {
      propertyId: 'p1', userId: 's9', userName: 'User s9', rating: 1, comment: 'Again', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    batch.update(doc(d, 'properties', 'p1'), { rating: 2.5, reviewCount: 2 });
    if (email) addMarker(batch, d, 's9', 'p1', email);
    return batch.commit();
  };

  it('reviews: the same address cannot review a listing again from a new account', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await withDb(env, (d) => deleteDoc(doc(d, 'users', 's1')));
    const d = await secondAccount();
    await assertFails(s9Review(d, 's1@cu.edu.eg'));
    await assertFails(s9Review(d, null));
    await assertFails(s9Review(d, 'someone-else@cu.edu.eg'));
  });

  it('reviews: another address may review the same listing', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await withDb(env, (d) => setDoc(doc(d, 'users', 's9'), profile('s9', 'student')));
    await putStay(env, 's9');
    await assertSucceeds(s9Review(withEmail('s9', 's9@cu.edu.eg'), 's9@cu.edu.eg'));
  });

  it('reviews: the review and its marker are only written together', async () => {
    const d = db('s1');
    await assertFails(setDoc(markerRef(d, 'p1', 's1@cu.edu.eg'), { uid: 's1' }));
    const batch = writeBatch(d);
    batch.set(doc(d, 'reviews', 'p1__s1'), {
      propertyId: 'p1', userId: 's1', userName: 'User s1', rating: 4, comment: 'Nice', categories: CATS,
      createdAt: NOW, userAvatarUrl: null, verifiedStudent: true,
    });
    batch.update(doc(d, 'properties', 'p1'), { rating: 4, reviewCount: 1 });
    await assertFails(batch.commit());
  });

  it('reviews: the app can look for its own marker before it exists', async () => {
    await assertSucceeds(getDoc(markerRef(db('s1'), 'p1', 's1@cu.edu.eg')));
  });

  it('reviews: a marker is read by its address and admins, and removed only by an admin', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await assertSucceeds(getDoc(markerRef(db('s1'), 'p1', 's1@cu.edu.eg')));
    await assertFails(getDoc(markerRef(db('s2'), 'p1', 's1@cu.edu.eg')));
    await assertFails(getDocs(collection(db('s2'), 'properties', 'p1', 'reviewers')));
    await assertFails(deleteDoc(markerRef(db('s1'), 'p1', 's1@cu.edu.eg')));
    await assertFails(updateDoc(markerRef(db('s1'), 'p1', 's1@cu.edu.eg'), { uid: 's2' }));
  });

  it('reviews: once an admin removes a review and its marker, the author may post again', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    const d = db('admin1');
    const markers = await getDocs(
      query(collection(d, 'properties', 'p1', 'reviewers'), where('uid', '==', 's1')),
    );
    const batch = writeBatch(d);
    batch.delete(doc(d, 'reviews', 'p1__s1'));
    batch.update(doc(d, 'properties', 'p1'), { rating: 0, reviewCount: 0 });
    markers.forEach((m) => batch.delete(m.ref));
    await assertSucceeds(batch.commit());
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 5));
  });

  it('reviews: signed-in users can read reviews, anonymous cannot', async () => {
    await assertSucceeds(getDocs(query(collection(db('s2'), 'reviews'), limit(20))));
    await assertFails(getDocs(query(collection(db(), 'reviews'), limit(20))));
  });
});

describe('bookings', () => {
  const booking = (over = {}) => ({
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    propertyPhoto: '',
    propertyRent: 6000,
    studentId: 's2',
    studentName: 'User s2',
    studentPhone: '0100000000',
    landlordId: 'll1',
    kind: 'visit',
    date: dayFromNow(8),
    timeSlot: '11:00 AM',
    durationMonths: 12,
    roomOption: '',
    notes: 'Please call first.',
    status: 'Pending',
    createdAt: NOW,
    studentVerified: true,
    updatedBy: 's2',
    ...over,
  });

  it('bookings: student creates a Pending visit for a listing', async () => {
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'b2'), booking()));
  });

  it('bookings: an unverified student cannot book', async () => {
    await assertFails(setDoc(doc(unverified('s2'), 'bookings', 'b2'), booking()));
  });

  it('bookings: studentVerified must equal whether the mail is a university mail', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'users', 'sy'), profile('sy', 'student')));
    const lookalike = withEmail('sy', 'sy@evilcu.edu.eg');
    await assertFails(setDoc(doc(lookalike, 'bookings', 'b2'), booking({ studentId: 'sy', studentName: 'User sy', updatedBy: 'sy', studentVerified: true })));
    await assertSucceeds(setDoc(doc(lookalike, 'bookings', 'b2'), booking({ studentId: 'sy', studentName: 'User sy', updatedBy: 'sy', studentVerified: false })));
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b3'), booking({ studentVerified: false })));
  });

  it('bookings: updatedBy must be the caller', async () => {
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking({ updatedBy: 'll1' })));
    const { updatedBy, ...withoutUpdatedBy } = booking();
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), withoutUpdatedBy));
  });

  it('bookings: a student cannot create an already Accepted booking', async () => {
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking({ status: 'Accepted' })));
  });

  it('bookings: landlordId must match the listing owner', async () => {
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking({ landlordId: 'll2' })));
  });

  it('bookings: a landlord cannot book their own listing', async () => {
    await assertFails(setDoc(doc(db('ll1'), 'bookings', 'b2'), booking({ studentId: 'll1', studentName: 'User ll1', updatedBy: 'll1' })));
  });

  it('bookings: the title and name must be the stored ones, and the time one the apps offer', async () => {
    const create = (over) => setDoc(doc(db('s2'), 'bookings', 'b2'), booking(over));
    await assertFails(create({ propertyTitle: 'Send money to this number' }));
    await assertFails(create({ studentName: 'UniStay Support' }));
    await assertFails(create({ timeSlot: 'call 0100' }));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { timeSlot: 'call 0100', updatedBy: 's1' }));
    await assertSucceeds(create({}));
  });

  it('bookings: date must be yyyy-mm-dd, kind must be visit or booking, notes at most 1000', async () => {
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking({ date: '06/12/2026' })));
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking({ kind: 'rent' })));
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking({ notes: 'x'.repeat(1001) })));
  });

  it('bookings: a blocked student cannot book', async () => {
    await blockUntil('s2', Date.now() + HOUR);
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), booking()));
  });

  it('bookings: student cancels their own pending booking (updatedBy is the student)', async () => {
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('bookings: student cannot mark their own booking Accepted', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 's1' }));
  });

  it('bookings: every update must record the caller as updatedBy', async () => {
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted' }));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
  });

  it('bookings: landlord accepts or rejects', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await withDb(env, (d) => updateDoc(doc(d, 'bookings', 'b1'), { status: 'Pending', updatedBy: 's1' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', updatedBy: 'll1' }));
  });

  it('bookings: a rejection may carry a known reason and a short note, nothing else may', async () => {
    const reject = (uid, extra) => updateDoc(doc(db(uid), 'bookings', 'b1'), { status: 'Rejected', updatedBy: uid, ...extra });
    await assertFails(reject('ll1', { rejectReason: 'rude' }));
    await assertFails(reject('ll1', { rejectNote: 'only a note' }));
    await assertFails(reject('ll1', { rejectReason: 'date', rejectNote: 'x'.repeat(301) }));
    await assertFails(reject('ll1', { rejectReason: 'date', rejectNote: 5 }));
    // The student may not write a reason, whatever they do to the request.
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1', rejectReason: 'full' }));
    // Accepting does not explain itself.
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1', rejectReason: 'full' }));
    await assertSucceeds(reject('ll1', { rejectReason: 'date', rejectNote: 'Try the 20th instead' }));
  });

  it('bookings: only status, date, timeSlot and updatedBy may change', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { studentId: 's2', updatedBy: 's1' }));
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { propertyId: 'p2', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { date: dayFromNow(10), timeSlot: '01:00 PM', updatedBy: 's1' }));
  });

  it('rate limits: the event records are closed to clients, their owner included', async () => {
    const record = (d) => doc(d, 'rateLimits', 's1', 'events', 'e1');
    await withDb(env, (d) => setDoc(record(d), { allowed: false }));
    await assertFails(getDoc(record(db('s1'))));
    await assertFails(setDoc(record(db('s1')), { allowed: true }));
    await assertFails(deleteDoc(record(db('s1'))));
    await assertFails(getDoc(record(db('admin1'))));
  });

  it('bookings: a blocked student can cancel but not reschedule', async () => {
    await blockUntil('s1', Date.now() + HOUR);
    const mine = doc(db('s1'), 'bookings', 'b1');
    await assertFails(updateDoc(mine, { timeSlot: '01:00 PM', updatedBy: 's1' }));
    await assertFails(updateDoc(mine, { status: 'Pending', date: dayFromNow(9), updatedBy: 's1' }));
    await assertFails(updateDoc(mine, { status: 'Cancelled', date: dayFromNow(9), updatedBy: 's1' }));
    await assertSucceeds(updateDoc(mine, { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('bookings: a blocked landlord cannot answer, but can cancel', async () => {
    await blockUntil('ll1', Date.now() + HOUR);
    const theirs = doc(db('ll1'), 'bookings', 'b1');
    await assertFails(updateDoc(theirs, { status: 'Accepted', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(theirs, { status: 'Cancelled', updatedBy: 'll1' }));
  });

  it('bookings: an expired block no longer stops edits', async () => {
    await blockUntil('s1', Date.now() - HOUR);
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { timeSlot: '01:00 PM', updatedBy: 's1' }));
  });

  it('bookings: an unverified party can cancel but not accept or reschedule', async () => {
    const student = doc(unverified('s1'), 'bookings', 'b1');
    await assertFails(updateDoc(student, { timeSlot: '01:00 PM', updatedBy: 's1' }));
    await assertFails(updateDoc(doc(unverified('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(student, { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('bookings: a finished (Cancelled or Rejected) booking cannot be changed', async () => {
    await withDb(env, (d) => updateDoc(doc(d, 'bookings', 'b1'), { status: 'Cancelled' }));
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Pending', updatedBy: 's1' }));
  });

  it('bookings: only the two parties and admins can read; only an admin can delete', async () => {
    await assertSucceeds(getDoc(doc(db('s1'), 'bookings', 'b1')));
    await assertSucceeds(getDoc(doc(db('ll1'), 'bookings', 'b1')));
    await assertSucceeds(getDoc(doc(db('admin1'), 'bookings', 'b1')));
    await assertFails(getDoc(doc(db('s2'), 'bookings', 'b1')));
    await assertFails(deleteDoc(doc(db('s1'), 'bookings', 'b1')));
    await assertFails(deleteDoc(doc(db('ll1'), 'bookings', 'b1')));
    await assertSucceeds(deleteDoc(doc(db('admin1'), 'bookings', 'b1')));
  });
});

describe('messages', () => {
  const msg = (over = {}) => ({
    threadId: 'p1__s1__ll1',
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    senderId: 's1',
    senderName: 'User s1',
    receiverId: 'll1',
    receiverName: 'User ll1',
    participants: ['s1', 'll1'],
    text: 'Is it still available?',
    createdAt: NOW,
    read: false,
    ...over,
  });

  it('messages: sender writes a message in a valid thread', async () => {
    await assertSucceeds(setDoc(doc(db('s1'), 'messages', 'm1'), msg()));
  });

  // The app sends a message again under the same id: that must never replace or repeat it.
  it('messages: the sender cannot write a message a second time under its id', async () => {
    await assertSucceeds(setDoc(doc(db('s1'), 'messages', 'm1'), msg()));
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ createdAt: NOW + 1000 })));
  });

  it('messages: an unverified or blocked sender cannot write', async () => {
    await assertFails(setDoc(doc(unverified('s1'), 'messages', 'm1'), msg()));
    await blockUntil('s1', Date.now() + HOUR);
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg()));
  });

  it('messages: senderId must be the caller', async () => {
    await assertFails(setDoc(doc(db('s2'), 'messages', 'm1'), msg({ senderId: 's1', threadId: 'p1__s2__ll1', participants: ['s2', 'll1'] })));
  });

  it('messages: participants must be exactly [sender, receiver] (no extra participant)', async () => {
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ participants: ['s1', 'll1', 's2'] })));
  });

  it('messages: cannot message yourself', async () => {
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ receiverId: 's1', participants: ['s1', 's1'] })));
  });

  it('messages: threadId must be built from the property and the two parties', async () => {
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ threadId: 'p2__s1__ll1' })));
  });

  it('messages: text must be 1..2000 characters', async () => {
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ text: '' })));
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ text: 'x'.repeat(2001) })));
  });

  it('messages: cannot be created already marked read', async () => {
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), msg({ read: true })));
  });

  it('messages: only the receiver can mark a message read, and only to true', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'messages', 'm1'), msg()));
    await assertFails(updateDoc(doc(db('s1'), 'messages', 'm1'), { read: true }));
    await assertFails(updateDoc(doc(db('ll1'), 'messages', 'm1'), { read: false }));
    await assertFails(updateDoc(doc(db('ll1'), 'messages', 'm1'), { text: 'edited' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'messages', 'm1'), { read: true }));
  });

  it('messages: participants and receiver can read; strangers cannot', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'messages', 'm1'), msg()));
    await assertSucceeds(getDoc(doc(db('s1'), 'messages', 'm1')));
    await assertSucceeds(getDoc(doc(db('ll1'), 'messages', 'm1')));
    await assertFails(getDoc(doc(db('s2'), 'messages', 'm1')));
  });

  it('messages: the receiver can run the mark-thread-read query, a stranger cannot', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'messages', 'm1'), msg()));
    const q = (uid) =>
      query(
        collection(db(uid), 'messages'),
        where('receiverId', '==', 'll1'),
        where('threadId', '==', 'p1__s1__ll1'),
        where('read', '==', false),
        limit(450),
      );
    await assertSucceeds(getDocs(q('ll1')));
    await assertFails(getDocs(q('s2')));
  });
});

describe('reports', () => {
  const report = (over = {}) => ({
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    landlordId: 'll1',
    reporterId: 's1',
    reason: 'Photos do not match the flat',
    status: 'open',
    createdAt: NOW,
    ...over,
  });

  it('reports: reporter files a report at the deterministic id', async () => {
    await assertSucceeds(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report()));
  });

  it('reports: an unverified or blocked reporter cannot file', async () => {
    await assertFails(setDoc(doc(unverified('s1'), 'reports', 'p1__s1'), report()));
    await blockUntil('s1', Date.now() + HOUR);
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report()));
  });

  it('reports: a second report for the same listing by the same reporter is blocked', async () => {
    await assertSucceeds(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report()));
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report({ reason: 'again' })));
  });

  it('reports: reporterId must be the caller and id must match', async () => {
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report({ reporterId: 's2' })));
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s2'), report()));
  });

  it('reports: must be created open, with a 1..200 character reason', async () => {
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report({ status: 'resolved' })));
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report({ reason: '' })));
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), report({ reason: 'x'.repeat(201) })));
  });

  it('reports: non-admins cannot read reports (get or list)', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reports', 'p1__s1'), report()));
    await assertFails(getDoc(doc(db('s1'), 'reports', 'p1__s1')));
    await assertFails(getDocs(collection(db('ll1'), 'reports')));
    await assertSucceeds(getDocs(collection(db('admin1'), 'reports')));
  });

  it('reports: an admin resolves a report by changing only status', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reports', 'p1__s1'), report()));
    await assertSucceeds(updateDoc(doc(db('admin1'), 'reports', 'p1__s1'), { status: 'resolved' }));
  });

  it('reports: an admin cannot rewrite a report, and a non-admin cannot resolve one', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reports', 'p1__s1'), report()));
    await assertFails(updateDoc(doc(db('admin1'), 'reports', 'p1__s1'), { reason: 'changed', status: 'resolved' }));
    await assertFails(updateDoc(doc(db('s1'), 'reports', 'p1__s1'), { status: 'resolved' }));
  });

  it('reports: only admins can delete reports', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reports', 'p1__s1'), report()));
    await assertFails(deleteDoc(doc(db('s1'), 'reports', 'p1__s1')));
    await assertSucceeds(deleteDoc(doc(db('admin1'), 'reports', 'p1__s1')));
  });
});

describe('rate limit state', () => {
  it('rateLimits: the owner may read their own state; nobody writes it from the client', async () => {
    await blockUntil('s1', Date.now() + HOUR);
    await assertSucceeds(getDoc(doc(db('s1'), 'rateLimits', 's1')));
    await assertFails(getDoc(doc(db('s2'), 'rateLimits', 's1')));
    await assertFails(setDoc(doc(db('s1'), 'rateLimits', 's1'), { blockedUntil: Timestamp.fromMillis(0) }));
    await assertFails(deleteDoc(doc(db('s1'), 'rateLimits', 's1')));
  });
});
