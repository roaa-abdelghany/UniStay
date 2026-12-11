// Every legitimate write the apps make, in the shape the core repositories and domain models produce.
// Each one must still pass after the hardening rules (see hardening.test.js for the abuse cases).
// Notifications are no longer written by clients: their cases below assert the refusal, and the
// server side is covered by rules-tests/functions.test.js.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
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
import {
  DAY_MS,
  NOW,
  addReviewTx,
  authFor,
  bookingDoc,
  dayFromNow,
  deleteListing,
  favoriteBatch,
  listing,
  makeEnv,
  markerRef,
  messageDoc,
  newListing,
  notificationDoc,
  putContact,
  reportDoc,
  seedBaseline,
  signUpBatch,
  viewBatch,
  withDb,
} from './helpers.js';

// The keywords the apps build (the same list as Property.keywordsFor).
const { keywordsFor } = createRequire(import.meta.url)('../functions/lib/text.js');

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());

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

describe('sign-up and profile', () => {
  it('sign-up: the profile and its roles record in one batch', async () => {
    await assertSucceeds(signUpBatch(db('s3'), 's3', 'student'));
  });

  it('sign-up as a landlord: the profile and its roles record', async () => {
    await assertSucceeds(signUpBatch(db('ll3'), 'll3', 'landlord'));
  });

  it('sign-up: the welcome notification is the server\'s; the client cannot write it', async () => {
    await assertSucceeds(signUpBatch(db('s3'), 's3', 'student'));
    await assertFails(
      setDoc(doc(db('s3'), 'users', 's3', 'notifications', 'welcome'), notificationDoc({
        senderId: 's3',
        title: 'Welcome to UniStay, User!',
        body: 'Set your budget in Edit Profile to get better AI Smart Recommendations.',
        type: 'match',
      })),
    );
  });

  it('profile edits keep the role and a valid name', async () => {
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1'), { budget: 7000, favorites: [], preferredType: 'Apartment' }));
  });

  it('push: a student registers a device token and removes it on sign-out', async () => {
    const token = 'fcm-token-abc';
    await assertSucceeds(
      setDoc(doc(db('s1'), 'users', 's1', 'devices', token), { token, platform: 'android', updatedAt: NOW, authTime: 0 }),
    );
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1', 'devices', token)));
  });
});

describe('listings', () => {
  it('seed: five sample listings, each in its own batch with its registry doc, backdated', async () => {
    for (let i = 0; i < 5; i++) {
      await assertSucceeds(
        newListing(db('ll1'), `seed${i}`, listing('ll1', { title: `Sample ${i}`, createdAt: NOW - i * DAY_MS })),
      );
    }
  });

  it('publish: a new listing with its registry doc in the same batch', async () => {
    await assertSucceeds(newListing(db('ll1'), 'p9', listing('ll1', { title: 'Fresh listing' })));
    await assertSucceeds(getDoc(doc(db('s1'), 'properties', 'p9')));
  });

  it('edit: the editable fields only (server-managed keys left out, as toEditableMap does)', async () => {
    const {
      landlordId, rating, reviewCount, views, favoritesCount, featured, createdAt, ...editable
    } = listing('ll1');
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { ...editable, monthlyRent: 6500 }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { availability: 'Few spaces left' }));
    await assertSucceeds(
      updateDoc(doc(db('ll1'), 'properties', 'p1'), {
        landlordName: 'New Name',
        landlordPhone: '',
        landlordAvatarUrl: null,
      }),
    );
  });

  it('a student counts one view on a listing, with the view marker', async () => {
    await assertSucceeds(viewBatch(db('s1'), 's1', 'p1'));
  });

  it('the listing feed and the landlord\'s own listings can be read by a signed-in user', async () => {
    await assertSucceeds(getDocs(query(collection(db('s1'), 'properties'), limit(20))));
  });
});

describe('favorites', () => {
  it('favorite, then unfavorite, with the marker written and removed in the same batch', async () => {
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', true));
    await assertSucceeds(getDoc(doc(db('s1'), 'properties', 'p1', 'favoritedBy', 's1')));
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', false));
  });

  it('favorite a listing that was deleted: the batch is refused, so the client saves the user doc alone', async () => {
    await assertFails(favoriteBatch(db('s1'), 's1', 'gone', true));
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1'), { favorites: ['gone'] }));
  });

  it('unfavorite a listing saved before markers existed: the client saves the user doc alone', async () => {
    await withDb(env, async (d) => {
      await updateDoc(doc(d, 'users', 's2'), { favorites: ['p1'] });
      await setDoc(doc(d, 'properties', 'p1'), listing('ll1', { favoritesCount: 1 }));
    });
    await assertFails(favoriteBatch(db('s2'), 's2', 'p1', false));
    await assertSucceeds(updateDoc(doc(db('s2'), 'users', 's2'), { favorites: [] }));
  });
});

describe('reviews', () => {
  it('review: the review doc and the listing rating/count in one batch', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    await assertSucceeds(getDoc(doc(db('s2'), 'reviews', 'p1__s1')));
  });
});

describe('bookings and their notifications', () => {
  it('booking request: the booking is written; the notifications are the server\'s', async () => {
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc()));
    await assertFails(
      setDoc(doc(db('s2'), 'users', 'll1', 'notifications', 'n2'), notificationDoc({
        senderId: 's2',
        bookingId: 'b2',
        title: 'New Visit Request',
        body: 'User s2 requested a visit for Nile View Flat on 2026-12-06 at 11:00.',
        type: 'visit',
      })),
    );
  });

  it('booking request for move-in (kind booking, no visit time)', async () => {
    await assertSucceeds(
      setDoc(doc(db('s2'), 'bookings', 'b3'), bookingDoc({ kind: 'booking', timeSlot: 'Move-in', durationMonths: 12 })),
    );
  });

  it('landlord accepts (updatedBy is the landlord)', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
  });

  it('landlord rejects (updatedBy is the landlord)', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', updatedBy: 'll1' }));
  });

  it('student reschedules a pending visit (status stays Pending)', async () => {
    await assertSucceeds(
      updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Pending', date: dayFromNow(9), timeSlot: '01:00 PM', updatedBy: 's1' }),
    );
  });

  it('student reschedules an accepted booking back to Pending with a new date', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertSucceeds(
      updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Pending', date: dayFromNow(11), timeSlot: '03:00 PM', updatedBy: 's1' }),
    );
  });

  it('student cancels (updatedBy is the student)', async () => {
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('a party cannot write the status notice to the other party (server only)', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertFails(
      setDoc(doc(db('ll1'), 'users', 's1', 'notifications', 'n4'), notificationDoc({
        senderId: 'll1',
        bookingId: 'b1',
        title: 'Booking Accepted',
        body: 'Nile View Flat: status updated to Accepted.',
        type: 'booking',
      })),
    );
  });
});

describe('chat from both sides', () => {
  it('student writes, landlord replies, and the landlord marks the student\'s message read', async () => {
    await assertSucceeds(setDoc(doc(db('s1'), 'messages', 'm1'), messageDoc()));
    // What the functions record from that message; the reply needs it.
    await putContact(env, 'll1', 's1');
    await assertSucceeds(
      setDoc(doc(db('ll1'), 'messages', 'm2'), messageDoc({
        senderId: 'll1',
        senderName: 'User ll1',
        receiverId: 's1',
        receiverName: 'User s1',
        participants: ['ll1', 's1'],
        text: 'Yes, it is.',
      })),
    );
    await assertSucceeds(updateDoc(doc(db('ll1'), 'messages', 'm1'), { read: true }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'messages', 'm2'), { read: true }));
  });
});

describe('reports and admin moderation', () => {
  it('a student reports a listing', async () => {
    await assertSucceeds(
      setDoc(doc(db('s1'), 'reports', 'p2__s1'), reportDoc({
        propertyId: 'p2', propertyTitle: 'Garden Studio', landlordId: 'll2',
      })),
    );
  });

  it('an admin features and unfeatures a listing', async () => {
    await assertSucceeds(updateDoc(doc(db('admin1'), 'properties', 'p1'), { featured: true }));
    await assertSucceeds(updateDoc(doc(db('admin1'), 'properties', 'p1'), { featured: false }));
  });

  it('an admin resolves a report', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'reports', 'p1__s1'), reportDoc()));
    await assertSucceeds(updateDoc(doc(db('admin1'), 'reports', 'p1__s1'), { status: 'resolved' }));
  });

  it('an admin removes a listing', async () => {
    await assertSucceeds(deleteListing(db('admin1'), 'p2'));
  });

  it('an admin removes a review and its marker and resets the listing rating in one batch', async () => {
    await assertSucceeds(addReviewTx(db('s1'), 's1', 'p1', 4));
    const d = db('admin1');
    const batch = writeBatch(d);
    batch.delete(doc(d, 'reviews', 'p1__s1'));
    batch.delete(markerRef(d, 'p1', 's1@cu.edu.eg'));
    batch.update(doc(d, 'properties', 'p1'), { rating: 0, reviewCount: 0 });
    await assertSucceeds(batch.commit());
  });
});

describe('account deletion', () => {
  it('a student deletes their account: bookings cancelled, inbox removed, profile removed', async () => {
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
    await withDb(env, (d) => setDoc(doc(d, 'users', 's1', 'notifications', 'n9'), notificationDoc()));
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1', 'notifications', 'n9')));
    await assertSucceeds(deleteDoc(doc(db('s1'), 'users', 's1')));
  });

  it('a landlord deletes their account: bookings cancelled, listing and registry handled in one batch, profile removed', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 'll1' }));
    // p1 predates the registry: the delete batch creates it.
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.delete(doc(d, 'properties', 'p1'));
    batch.set(doc(d, 'propertyIds', 'p1'), { landlordId: 'll1' });
    await assertSucceeds(batch.commit());
    await assertSucceeds(deleteDoc(doc(db('ll1'), 'users', 'll1')));
  });
});

// A listing at every size limit of firestore.rules: the longest text, the most photos, rules,
// amenities and keywords, and the largest nearby places.
const fullListing = () =>
  listing('ll1', {
    title: 'T'.repeat(120),
    address: 'A'.repeat(200),
    area: 'R'.repeat(200),
    additionalCosts: 'C'.repeat(500),
    description: 'D'.repeat(3000),
    rooms: 50,
    rules: Array.from({ length: 30 }, () => 'r'.repeat(90)),
    amenities: Array.from({ length: 30 }, () => 'a'.repeat(40)),
    photos: Array.from({ length: 12 }, (_, i) => `https://images.example.test/${'p'.repeat(1900)}${i}`),
    keywords: Array.from({ length: 200 }, (_, i) => `kw${i}`.padEnd(150, 'k')),
    videoUrl: `https://video.example.test/${'v'.repeat(1960)}`,
    landlordAvatarUrl: `https://img.example.test/${'a'.repeat(1950)}`,
    nearbyServices: Array.from({ length: 3 }, () => ({ name: 'n'.repeat(60), type: 't'.repeat(40), distance: 'd'.repeat(50) })),
    landlordName: 'Landlord',
    landlordPhone: '',
  });

// The largest listing the listing form itself can produce, in Arabic: every text at the form's
// limit, ten photos, three nearby places, and the keywords built from many different words.
const formListing = () => {
  const words = (prefix, length) =>
    Array.from({ length }, (_, i) => `${i}${prefix}`).join(' ').slice(0, length);
  const title = words('الأندلسية', 120);
  const address = words('الإسكندرية', 200);
  const keywords = keywordsFor([title, address, address, 'Cairo University, Giza', 'Private Room']);
  return listing('ll1', {
    title,
    address,
    area: address,
    type: 'Private Room',
    rooms: 50,
    additionalCosts: 'م'.repeat(500),
    description: 'م'.repeat(3000),
    rules: Array.from({ length: 30 }, () => 'ق'.repeat(99)),
    amenities: ['Wi-Fi', 'Air Conditioning', 'Washing Machine', 'Private Bathroom', 'Constant Electricity',
      'Security', 'Parking', 'Furnished'],
    photos: Array.from({ length: 10 }, (_, i) => `https://images.example.test/${'p'.repeat(1960)}${i}`),
    videoUrl: `https://video.example.test/${'v'.repeat(1970)}`,
    landlordAvatarUrl: `https://img.example.test/${'a'.repeat(1970)}`,
    keywords,
    // NearbyService.maxNameLength and maxDistanceLength.
    nearbyServices: ['transport', 'supermarket', 'pharmacy'].map((type) => ({
      name: 'ص'.repeat(80), type, distance: 'م'.repeat(20),
    })),
  });
};

describe('the largest listing the form produces', () => {
  it('is created, and edited whole with its pin and nearby places', async () => {
    const full = formListing();
    assert.equal(full.keywords.length, 200);
    await assertSucceeds(newListing(db('ll1'), 'form1', full));
    const {
      landlordId, rating, reviewCount, views, favoritesCount, featured, createdAt, ...editable
    } = full;
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'properties', 'form1'), {
      ...editable, title: 'ع'.repeat(120), lat: 30.0439, distanceKm: 1.8,
      keywords: keywordsFor([editable.address, 'ع'.repeat(120), editable.area, editable.university, editable.type]),
      nearbyServices: [...full.nearbyServices].reverse().map((s) => ({ ...s, name: 'ن'.repeat(80) })),
    });
    batch.set(doc(d, 'properties', 'form1', 'private', 'contact'), { phone: '0111111111' });
    await assertSucceeds(batch.commit());
  });
});

describe('the search query with several spellings of a word', () => {
  it('is allowed with the other filters and each sort, and finds old and new keywords', async () => {
    await withDb(env, async (d) => {
      await setDoc(doc(d, 'properties', 'old'), listing('ll1', { keywords: ['الأندلس', 'الأ'] }));
      await setDoc(doc(d, 'properties', 'new'), listing('ll1', {
        keywords: keywordsFor(['الأندلس', '', '', 'Cairo University, Giza', 'Apartment']),
      }));
    });
    // What planQuery sends for "الأندلس".
    const spellings = ['اندلس', 'الأندلس', 'الاندلس', 'أندلس'];
    const base = [
      where('university', '==', 'Cairo University, Giza'),
      where('type', '==', 'Apartment'),
      where('keywords', 'array-contains-any', spellings),
    ];
    const orders = [
      [orderBy('featured', 'desc'), orderBy('createdAt', 'desc')],
      [where('monthlyRent', '<=', 9000), orderBy('monthlyRent')],
      [orderBy('distanceKm')], [orderBy('rating', 'desc')], [orderBy('createdAt', 'desc')],
    ];
    for (const order of orders) {
      const found = await assertSucceeds(
        getDocs(query(collection(db('s1'), 'properties'), ...base, ...order, limit(20))));
      assert.deepEqual(found.docs.map((x) => x.id).sort(), ['new', 'old']);
    }
  });
});

describe('landlord contact update over several maximum-size listings', () => {
  // The heaviest owner write: every editable field and the pin of a full listing, with its number.
  it('a full listing is edited, moved and its number saved in one batch', async () => {
    await assertSucceeds(newListing(db('ll1'), 'big1', fullListing()));
    const {
      landlordId, rating, reviewCount, views, favoritesCount, featured, createdAt, ...editable
    } = fullListing();
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'properties', 'big1'), {
      ...editable, title: 'U'.repeat(120), monthlyRent: 7000, lat: 30.0439, distanceKm: 1.8,
      availableBeds: 1, availability: 'Few spaces left', landlordAvatarUrl: `https://img.example.test/${'b'.repeat(1950)}`,
    });
    batch.set(doc(d, 'properties', 'big1', 'private', 'contact'), { phone: '0111111111' });
    await assertSucceeds(batch.commit());
  });

  it('one batch writes the name, phone and avatar to five full listings', async () => {
    const pids = ['big1', 'big2', 'big3', 'big4', 'big5'];
    for (const pid of pids) await assertSucceeds(newListing(db('ll1'), pid, fullListing()));
    const d = db('ll1');
    const batch = writeBatch(d);
    for (const pid of pids) {
      batch.update(doc(d, 'properties', pid), {
        landlordName: 'Renamed Owner',
        landlordPhone: '',
        landlordAvatarUrl: `https://img.example.test/${'b'.repeat(1950)}`,
      });
    }
    await assertSucceeds(batch.commit());
  });
});
