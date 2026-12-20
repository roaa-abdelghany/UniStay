// Cloud Functions against the emulators (auth, firestore, functions). The writes are made with the
// Admin SDK, as the server would make them; results are polled because triggers run asynchronously.
// Run with: npm run test:functions (from rules-tests). Uses project demo-unistay only.
import { after, before, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// firebase-admin lives in functions/; load it from there so rules-tests needs no extra dependency.
const here = dirname(fileURLToPath(import.meta.url));
const requireFromFunctions = createRequire(resolve(here, '..', 'functions', 'package.json'));
const { initializeApp, deleteApp } = requireFromFunctions('firebase-admin/app');
const { getFirestore } = requireFromFunctions('firebase-admin/firestore');
const { getAuth } = requireFromFunctions('firebase-admin/auth');

const app = initializeApp({ projectId: 'demo-unistay' }, 'functions-integration');
const db = getFirestore(app);
const FUTURE = '2099-01-01';

async function until(check, label, ms = 30000) {
  const end = Date.now() + ms;
  for (;;) {
    const value = await check();
    if (value) return value;
    if (Date.now() > end) assert.fail(`timed out waiting for ${label}`);
    await new Promise((r) => setTimeout(r, 250));
  }
}

const notesWithCode = async (uid, code) => {
  const snap = await db.collection('users').doc(uid).collection('notifications').where('code', '==', code).get();
  return snap.docs.map((d) => ({ id: d.id, ...d.data() }));
};

const listingFixture = (landlordId, over = {}) => ({
  title: 'Test Flat',
  address: '1 Test St',
  area: 'Dokki',
  university: 'Cairo University',
  distanceKm: 0.8,
  monthlyRent: 6000,
  deposit: 6000,
  additionalCosts: '',
  type: 'Apartment',
  gender: 'Any',
  furnished: true,
  rooms: 2,
  availableBeds: 2,
  availability: 'Available',
  featured: false,
  rating: 0,
  reviewCount: 0,
  views: 0,
  favoritesCount: 0,
  description: 'Bright flat.',
  rules: [],
  amenities: [],
  photos: [],
  videoUrl: null,
  landlordId,
  landlordName: 'Landlord',
  landlordPhone: '0100000000',
  landlordAvatarUrl: null,
  nearbyServices: [],
  createdAt: Date.now(),
  ...over,
});

const bookingFixture = (over = {}) => ({
  propertyId: 'fn-p1',
  propertyTitle: 'Test Flat',
  propertyPhoto: '',
  propertyRent: 6000,
  studentId: 'fn-s1',
  studentName: 'Sam',
  studentPhone: '0100000000',
  landlordId: 'fn-ll1',
  kind: 'visit',
  date: FUTURE,
  timeSlot: '10:00',
  durationMonths: null,
  roomOption: '',
  notes: '',
  status: 'Pending',
  createdAt: Date.now(),
  studentVerified: true,
  // As the rules require of a new booking: last written by its student.
  updatedBy: over.studentId ?? 'fn-s1',
  ...over,
});

before(async () => {
  // Landlord, students and one listing used by the booking tests.
  await db.doc('users/fn-ll1').set({ name: 'Landlord', role: 'landlord', pushEnabled: true, favorites: [] });
  await db.doc('users/fn-s1').set({ name: 'Sam', role: 'student', pushEnabled: true, favorites: [] });
  await db.doc('users/fn-s2').set({ name: 'Sara', role: 'student', pushEnabled: true, favorites: [] });
  await db.doc('users/fn-s3').set({ name: 'Omar', role: 'student', pushEnabled: true, favorites: [] });
  await db.doc('properties/fn-p1').set(listingFixture('fn-ll1'));
});

after(async () => {
  await deleteApp(app);
});

describe('welcome (item 14)', () => {
  it('a new profile gets a welcome notification with code, args and English text', async () => {
    await db.doc('users/fn-w1').set({ name: 'Wen', role: 'student', pushEnabled: true, favorites: [] });
    const [note] = await until(async () => {
      const notes = await notesWithCode('fn-w1', 'welcome');
      return notes.length ? notes : null;
    }, 'welcome notification');
    assert.deepEqual(note.args, { name: 'Wen', role: 'student' });
    assert.equal(note.type, 'match');
    assert.equal(note.read, false);
    assert.match(note.title, /Welcome/);
    assert.equal(note.body, 'Hi Wen, your student account is ready.');
  });
});

describe('booking notifications (item 15, item 16)', () => {
  it('a valid booking notifies the landlord and the student', async () => {
    const id = 'fn-b-valid';
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: 'fn-s1' }));
    const landlord = await until(async () => {
      const notes = await notesWithCode('fn-ll1', 'new_visit_request');
      return notes.find((n) => n.bookingId === id);
    }, 'landlord visit notice');
    assert.deepEqual(landlord.args, { student: 'Sam', property: 'Test Flat', date: FUTURE, time: '10:00' });
    const student = await until(async () => {
      const notes = await notesWithCode('fn-s1', 'visit_scheduled');
      return notes.find((n) => n.bookingId === id);
    }, 'student visit notice');
    assert.deepEqual(student.args, { property: 'Test Flat', date: FUTURE });
    const snap = await db.doc(`bookings/${id}`).get();
    assert.equal(snap.get('status'), 'Pending');
  });

  it('a party\'s status change notifies the other party; the system\'s own changes do not', async () => {
    const id = 'fn-b-status';
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: 'fn-s2' }));
    await until(async () => (await notesWithCode('fn-s2', 'visit_scheduled')).some((n) => n.bookingId === id), 'sent');
    await db.doc(`bookings/${id}`).update({ status: 'Accepted', updatedBy: 'fn-ll1' });
    const note = await until(async () => {
      const notes = await notesWithCode('fn-s2', 'booking_status');
      return notes.find((n) => n.bookingId === id);
    }, 'status notice');
    assert.equal(note.args.status, 'Accepted');
    assert.equal(note.args.property, 'Test Flat');
    assert.equal(note.title, 'Booking update');
  });

  it('an invalid booking (a past date) is cancelled by the system and the student is told why', async () => {
    const id = 'fn-b-past';
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: 'fn-s3', date: '2001-01-01' }));
    const cancelled = await until(async () => {
      const snap = await db.doc(`bookings/${id}`).get();
      return snap.get('status') === 'Cancelled' ? snap : null;
    }, 'booking cancelled');
    assert.equal(cancelled.get('updatedBy'), 'system');
    const note = await until(async () => {
      const notes = await notesWithCode('fn-s3', 'booking_invalid');
      return notes.find((n) => n.bookingId === id);
    }, 'booking_invalid notice');
    assert.deepEqual(note.args, { property: 'Test Flat', reason: 'past' });
    assert.equal(note.body, 'Test Flat: the date has already passed.');
  });

  it('a second active request for the same listing and kind is a duplicate and is cancelled', async () => {
    const first = 'fn-b-dup1';
    const second = 'fn-b-dup2';
    await db.doc('users/fn-s4').set({ name: 'Dina', role: 'student', pushEnabled: true, favorites: [] });
    await db.doc(`bookings/${first}`).set(bookingFixture({ studentId: 'fn-s4', studentName: 'Dina', timeSlot: '09:00' }));
    await until(async () => (await notesWithCode('fn-s4', 'visit_scheduled')).some((n) => n.bookingId === first), 'first');
    await db.doc(`bookings/${second}`).set(bookingFixture({ studentId: 'fn-s4', studentName: 'Dina', timeSlot: '12:00' }));
    const note = await until(async () => {
      const notes = await notesWithCode('fn-s4', 'booking_invalid');
      return notes.find((n) => n.bookingId === second);
    }, 'duplicate notice');
    assert.equal(note.args.reason, 'duplicate');
    const snap = await db.doc(`bookings/${second}`).get();
    assert.equal(snap.get('status'), 'Cancelled');
    assert.equal((await db.doc(`bookings/${first}`).get()).get('status'), 'Pending');
  });

  it('a fully booked listing cancels the request as full', async () => {
    await db.doc('properties/fn-full').set(listingFixture('fn-ll1', { availability: 'Fully Booked' }));
    const id = 'fn-b-full';
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: 'fn-s1', propertyId: 'fn-full' }));
    const note = await until(async () => {
      const notes = await notesWithCode('fn-s1', 'booking_invalid');
      return notes.find((n) => n.bookingId === id);
    }, 'full notice');
    assert.equal(note.args.reason, 'full');
  });

  it('a student who exceeds 10 booking requests in an hour is blocked and the extra requests are deleted', async () => {
    const uid = 'fn-rl';
    const ids = Array.from({ length: 11 }, (_, i) => `fn-rl-${i + 1}`);
    await Promise.all(
      ids.map((id, i) => db.doc(`bookings/${id}`).set(bookingFixture({ studentId: uid, studentName: 'Rate', date: `2099-02-${String(i + 1).padStart(2, '0')}` }))),
    );
    const state = await until(async () => {
      const snap = await db.doc(`rateLimits/${uid}`).get();
      return snap.exists && snap.get('blockedUntil') ? snap : null;
    }, 'rate limit block');
    assert.ok(state.get('blockedUntil').toMillis() > Date.now());
    const remaining = await until(async () => {
      const snaps = await Promise.all(ids.map((id) => db.doc(`bookings/${id}`).get()));
      const alive = snaps.filter((s) => s.exists).length;
      return alive === 10 ? alive : null;
    }, 'one booking deleted');
    assert.equal(remaining, 10);
  });
});

describe('booking notices name the records', () => {
  it('a notice to the other party uses the listing title and profile name, not the booking text', async () => {
    const id = 'fn-b-text';
    await db.doc('users/fn-s5').set({ name: 'Rana', role: 'student', pushEnabled: true, favorites: [] });
    await db.doc('properties/fn-named').set(listingFixture('fn-ll1', { title: 'Real Title' }));
    await db.doc(`bookings/${id}`).set(
      bookingFixture({ studentId: 'fn-s5', propertyId: 'fn-named', propertyTitle: 'Typed', studentName: 'Support' }),
    );
    const note = async (uid, code) =>
      until(async () => (await notesWithCode(uid, code)).find((n) => n.bookingId === id), code);
    const request = await note('fn-ll1', 'new_visit_request');
    assert.equal(request.args.property, 'Real Title');
    assert.equal(request.args.student, 'Rana');

    // The listing is removed: the notice still goes out, without the booking's own title.
    await db.doc('properties/fn-named').delete();
    await db.doc(`bookings/${id}`).update({ status: 'Cancelled', updatedBy: 'fn-s5' });
    const status = await note('fn-ll1', 'booking_status');
    assert.equal(status.args.property, '');
    assert.match(status.body, /^a listing /);
  });
});

describe('push devices follow the sign-in', () => {
  const authBase = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099'}`;

  // Signs in against the Auth emulator and returns the token's auth_time, as the app reads it.
  async function signInTime(email, password) {
    const res = await fetch(
      `${authBase}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, password, returnSecureToken: true }),
      },
    );
    const { idToken } = await res.json();
    return JSON.parse(Buffer.from(idToken.split('.')[1], 'base64url').toString()).auth_time;
  }

  it('a password change ends earlier registrations and keeps one made after signing in again', async () => {
    const auth = getAuth(app);
    const uid = 'fn-dev';
    const email = 'fn-dev@example.test';
    await auth.createUser({ uid, email, password: 'first-password-1' });
    await db.doc(`users/${uid}`).set({ name: 'Dev', role: 'student', pushEnabled: true, favorites: [] });
    const devices = db.collection(`users/${uid}/devices`);
    const add = (token, authTime) =>
      devices.doc(token).set({ token, platform: 'android', updatedAt: Date.now(), authTime });
    const message = (id) =>
      db.doc(`messages/${id}`).set({ senderId: 'fn-s1', receiverId: uid, senderName: 'Sam', text: 'hi' });
    const tokens = async () => (await devices.get()).docs.map((d) => d.id).sort();

    const before = await signInTime(email, 'first-password-1');
    await add('old-device', before);
    await add('no-sign-in-time', null);
    await message('fn-dev-1');
    await until(async () => (await tokens()).join() === 'old-device', 'the current registration is kept');

    // Revocation times are in whole seconds.
    await new Promise((r) => setTimeout(r, 1500));
    await auth.updateUser(uid, { password: 'second-password-2' });
    const after = await signInTime(email, 'second-password-2');
    await add('new-device', after);
    await message('fn-dev-2');
    await until(async () => (await tokens()).join() === 'new-device', 'only the new registration');
  });
});

describe('booking edit limit', () => {
  const statusNotes = async (uid, id) =>
    (await notesWithCode(uid, 'booking_status')).filter((n) => n.bookingId === id);

  it('a student\'s edits stop notifying after 10 in an hour; the booking stays and the student is blocked', async () => {
    const uid = 'fn-edit';
    const id = 'fn-b-edit';
    await db.doc(`users/${uid}`).set({ name: 'Eda', role: 'student', pushEnabled: true, favorites: [] });
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: uid, studentName: 'Eda' }));
    await until(async () => (await notesWithCode(uid, 'visit_scheduled')).some((n) => n.bookingId === id), 'sent');
    for (let i = 1; i <= 13; i++) {
      await db.doc(`bookings/${id}`).update({ timeSlot: `slot ${i}`, updatedBy: uid });
    }
    await until(async () => (await db.doc(`rateLimits/${uid}`).get()).get('blockedUntil'), 'block');
    await until(async () => (await statusNotes('fn-ll1', id)).length >= 10, 'ten notices');
    // Give any further trigger time to arrive before counting.
    await new Promise((r) => setTimeout(r, 4000));
    assert.equal((await statusNotes('fn-ll1', id)).length, 10);
    assert.equal((await db.doc(`bookings/${id}`).get()).exists, true);
  });

  it('a landlord\'s answers are not counted', async () => {
    const id = 'fn-b-answers';
    await db.doc('users/fn-ll9').set({ name: 'Lord', role: 'landlord', pushEnabled: true, favorites: [] });
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: 'fn-s2', landlordId: 'fn-ll9', kind: 'booking' }));
    await until(async () => (await notesWithCode('fn-ll9', 'new_booking_request')).some((n) => n.bookingId === id), 'sent');
    for (let i = 1; i <= 12; i++) {
      await db.doc(`bookings/${id}`).update({ status: i % 2 ? 'Accepted' : 'Pending', updatedBy: 'fn-ll9' });
    }
    await until(async () => (await statusNotes('fn-s2', id)).length >= 12, 'every answer');
    assert.equal((await db.doc('rateLimits/fn-ll9').get()).get('blockedUntil'), undefined);
  });
});

describe('review rate limit', () => {
  it('a review over the limit is removed with its marker, so the author can post it later', async () => {
    const uid = 'fn-rev';
    const listing = db.doc('properties/fn-reviewed');
    await listing.set(listingFixture('fn-ll1', { rating: 4, reviewCount: 1 }));
    // The caller has used up today's reviews, so the next one is refused.
    await db.doc(`rateLimits/${uid}`).set({ counters: { review_day: { start: Date.now(), count: 10 } } });
    const marker = listing.collection('reviewers').doc('fn-marker');
    const review = db.doc(`reviews/fn-reviewed__${uid}`);
    const batch = db.batch();
    batch.set(marker, { uid });
    batch.set(review, { propertyId: 'fn-reviewed', userId: uid, rating: 4, createdAt: Date.now() });
    await batch.commit();
    await until(async () => !(await review.get()).exists, 'review removed');
    assert.equal((await marker.get()).exists, false);
    assert.equal((await listing.get()).get('reviewCount'), 0);
  });
});

describe('listing cap (item 18)', () => {
  it('a landlord\'s 51st listing is removed and the landlord is told; the first 50 are published', async () => {
    const uid = 'fn-cap';
    await db.doc(`users/${uid}`).set({ name: 'Cap', role: 'landlord', pushEnabled: true, favorites: [] });
    for (let i = 1; i <= 51; i++) {
      // Keep the listing rate limit (20 a day) out of the way: each step starts from a fresh window.
      await db.doc(`rateLimits/${uid}`).set({ counters: {} });
      const id = `fn-cap-${i}`;
      await db.doc(`properties/${id}`).set(listingFixture(uid, { title: `Cap ${i}` }));
      await until(async () => {
        const notes = await notesWithCode(uid, i === 51 ? 'listing_limit' : 'listing_published');
        return notes.some((n) => n.args.property === `Cap ${i}`);
      }, `listing ${i} outcome`);
    }
    assert.equal((await db.doc('properties/fn-cap-50').get()).exists, true);
    assert.equal((await db.doc('properties/fn-cap-51').get()).exists, false);
    const count = await db.collection('properties').where('landlordId', '==', uid).count().get();
    assert.equal(count.data().count, 50);
  });
});

// ---- Account deletion, listing removal, photos, message reports, welcome meter, booking race ----
const { getStorage } = requireFromFunctions('firebase-admin/storage');
const bucket = getStorage(app).bucket('demo-unistay.appspot.com');
const docOf = async (path) => db.doc(path).get();
const absent = (path) => async () => !(await docOf(path)).exists;
const countOf = async (path) => (await db.collection(path).get()).size;

describe('account deletion (item 1)', () => {
  it('deleting the Auth account anonymises what was shared, removes the profile and photos, and keeps the role', async () => {
    const uid = 'fn-gone';
    await getAuth(app).createUser({ uid, email: 'fn-gone@example.test', password: 'gone-password-1' });
    await db.doc(`users/${uid}`).set({ name: 'Gone', role: 'student', pushEnabled: true, favorites: [] });
    await db.doc(`roles/${uid}`).set({ role: 'student' });
    await db.doc(`users/${uid}/notifications/n1`).set({ title: 't', body: 'b', read: false, createdAt: Date.now() });
    // A listing this person owns, saved by a student.
    await db.doc('properties/fn-gone-listing').set(listingFixture(uid, { title: 'Gone Flat' }));
    await db.doc('users/fn-s2').update({ favorites: ['fn-gone-listing'] });
    // A booking by the person (student side) and a booking on their listing (landlord side).
    await db.doc('bookings/fn-gone-b1').set(bookingFixture({ studentId: uid, studentName: 'Gone', studentPhone: '0100', notes: 'hi' }));
    await db.doc('bookings/fn-gone-b2').set(bookingFixture({
      propertyId: 'fn-gone-listing', landlordId: uid, studentId: 'fn-s2', studentName: 'Sara',
      status: 'Accepted', updatedBy: 'fn-s2', kind: 'booking',
    }));
    await db.doc('messages/fn-gone-m1').set({
      threadId: `fn-p1__${uid}__fn-ll1`, propertyId: 'fn-p1', propertyTitle: 'Test Flat', senderId: uid, senderName: 'Gone',
      receiverId: 'fn-ll1', receiverName: 'Landlord', participants: [uid, 'fn-ll1'], text: 'hello', createdAt: Date.now(), read: false,
    });
    await db.doc('messages/fn-gone-m2').set({
      threadId: `fn-p1__fn-s2__${uid}`, propertyId: 'fn-p1', propertyTitle: 'Test Flat', senderId: 'fn-s2', senderName: 'Sara',
      receiverId: uid, receiverName: 'Gone', participants: ['fn-s2', uid], text: 'hi there', createdAt: Date.now(), read: false,
    });
    await db.doc(`reviews/fn-p1__${uid}`).set({
      propertyId: 'fn-p1', userId: uid, userName: 'Gone', userAvatarUrl: null, rating: 4,
      categories: { security: 4, cleanliness: 4, electricity: 4, water: 4, landlord: 4, value: 4 },
      comment: 'Nice place.', createdAt: Date.now(), verifiedStudent: false,
    });
    await db.doc('properties/fn-p1/reviewers/fn-gone-marker').set({ uid });
    await bucket.file(`property_photos/${uid}/a.jpg`).save(Buffer.from('x'), { contentType: 'image/jpeg' });
    // Verification documents and their record, and another account's document that stays.
    const documents = [`verification_docs/${uid}/student-id-1-0.jpg`, `verification_docs/${uid}/enrolment-1-1.jpg`];
    const others = `verification_docs/${uid}-other/student-id-1-0.jpg`;
    for (const path of [...documents, others]) {
      await bucket.file(path).save(Buffer.from('x'), { contentType: 'image/jpeg' });
    }
    await db.doc(`verifications/${uid}`).set({
      role: 'student', status: 'pending', fullName: 'Gone', documents, note: '', submittedAt: Date.now(),
      reviewedAt: 0, reviewedBy: '',
    });

    await getAuth(app).deleteUser(uid);

    await until(absent(`users/${uid}`), 'profile removed');
    assert.equal((await docOf(`deletedAccounts/${uid}`)).exists, true);
    // The profile goes first and its subcollections last.
    await until(async () => (await countOf(`users/${uid}/notifications`)) === 0, 'inbox removed');
    assert.equal((await docOf(`roles/${uid}`)).get('role'), 'student');
    assert.equal((await docOf('properties/fn-p1/reviewers/fn-gone-marker')).exists, true);

    const review = await docOf(`reviews/fn-p1__${uid}`);
    assert.equal(review.get('userName'), '');
    assert.equal(review.get('userAvatarUrl'), null);
    assert.equal(review.get('rating'), 4);
    assert.equal(review.get('comment'), 'Nice place.');

    const own = await until(async () => {
      const s = await docOf('bookings/fn-gone-b1');
      return s.get('status') === 'Cancelled' ? s : null;
    }, 'student booking cancelled');
    assert.equal(own.get('studentName'), '');
    assert.equal(own.get('studentPhone'), '');
    assert.equal(own.get('notes'), '');
    assert.equal(own.get('updatedBy'), 'system');

    const onListing = await docOf('bookings/fn-gone-b2');
    assert.equal(onListing.get('status'), 'Cancelled');
    assert.equal(onListing.get('studentName'), 'Sara');

    assert.equal((await docOf('messages/fn-gone-m1')).get('senderName'), '');
    assert.equal((await docOf('messages/fn-gone-m1')).get('text'), 'hello');
    assert.equal((await docOf('messages/fn-gone-m2')).get('receiverName'), '');
    assert.equal((await docOf('messages/fn-gone-m2')).get('text'), 'hi there');

    await until(absent('properties/fn-gone-listing'), 'listing removed');
    await until(async () => !(await docOf('users/fn-s2')).get('favorites').includes('fn-gone-listing'), 'favorite removed');
    const [photo] = await bucket.file(`property_photos/${uid}/a.jpg`).exists();
    assert.equal(photo, false);
    await until(absent(`verifications/${uid}`), 'verification record removed');
    for (const path of documents) {
      assert.equal((await bucket.file(path).exists())[0], false, path);
    }
    assert.equal((await bucket.file(others).exists())[0], true);
    await bucket.file(others).delete();
  });
});

describe('listing removal (item 2)', () => {
  it('a deleted listing takes its reviews, subcollections and saved favorites with it', async () => {
    const id = 'fn-rm';
    await db.doc(`properties/${id}`).set(listingFixture('fn-ll1', { title: 'Removed' }));
    await db.doc(`reviews/${id}__fn-s3`).set({
      propertyId: id, userId: 'fn-s3', userName: 'Omar', userAvatarUrl: null, rating: 3,
      categories: { security: 3, cleanliness: 3, electricity: 3, water: 3, landlord: 3, value: 3 },
      comment: 'Fine.', createdAt: Date.now(), verifiedStudent: false,
    });
    await db.doc(`properties/${id}/favoritedBy/fn-s3`).set({});
    await db.doc(`properties/${id}/viewedBy/fn-s3`).set({});
    await db.doc(`properties/${id}/reviewers/fn-rm-key`).set({ uid: 'fn-s3' });
    await db.doc('users/fn-s3').update({ favorites: [id, 'fn-other'] });

    await db.doc(`properties/${id}`).delete();

    await until(absent(`reviews/${id}__fn-s3`), 'review removed');
    await until(async () => (await countOf(`properties/${id}/favoritedBy`)) === 0, 'favoritedBy removed');
    await until(async () => (await countOf(`properties/${id}/viewedBy`)) === 0, 'viewedBy removed');
    await until(async () => (await countOf(`properties/${id}/reviewers`)) === 0, 'reviewers removed');
    await until(async () => JSON.stringify((await docOf('users/fn-s3')).get('favorites')) === JSON.stringify(['fn-other']),
      'favorite removed, the other kept');
  });
});

describe('photo uploads (item 3)', () => {
  it('a photo within the limits is kept', async () => {
    const path = 'property_photos/fn-up/keep.jpg';
    // The first bytes of a JPEG: the trigger also checks that the file is a picture.
    await bucket.file(path).save(Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]), {
      contentType: 'image/jpeg',
    });
    await new Promise((r) => setTimeout(r, 4000));
    const [exists] = await bucket.file(path).exists();
    assert.equal(exists, true);
  });

  it('a file that is not a picture is removed, whatever it is called', async () => {
    const path = 'property_photos/fn-up3/fake.jpg';
    await bucket.file(path).save(Buffer.from('<html><script>alert(1)</script></html>'), { contentType: 'image/jpeg' });
    await until(async () => !(await bucket.file(path).exists())[0], 'fake photo removed');
  });

  it('a photo over the upload rate is removed', async () => {
    const now = Date.now();
    await db.doc('rateLimits/fn-up2').set({
      counters: { upload_hour: { start: now, count: 120 }, upload_day: { start: now, count: 120 } },
    });
    const path = 'property_photos/fn-up2/over.jpg';
    await bucket.file(path).save(Buffer.from('x'), { contentType: 'image/jpeg' });
    await until(async () => !(await bucket.file(path).exists())[0], 'photo removed');
  });
});

describe('message reports (item 4)', () => {
  it('a receiver who files more than ten message reports in a day has the extra ones removed', async () => {
    const reporter = 'fn-rep';
    for (let i = 1; i <= 11; i++) {
      await db.doc(`messages/fn-rep-m${i}`).set({
        threadId: `fn-p1__fn-s2__${reporter}`, propertyId: 'fn-p1', propertyTitle: 'Test Flat', senderId: 'fn-s2',
        senderName: 'Sara', receiverId: reporter, receiverName: 'Rep', participants: ['fn-s2', reporter],
        text: `spam ${i}`, createdAt: Date.now(), read: false,
      });
    }
    for (let i = 1; i <= 11; i++) {
      await db.doc(`messageReports/fn-rep-m${i}__${reporter}`).set({
        messageId: `fn-rep-m${i}`, reporterId: reporter, senderId: 'fn-s2', text: `spam ${i}`,
        reason: 'Spam', status: 'open', createdAt: Date.now(),
      });
    }
    await until(async () => (await countOf('messageReports')) === 10, 'extra report removed');
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal(await countOf('messageReports'), 10);
  });
});

describe('welcome notice meter (item 5b)', () => {
  it('a profile deleted and created again repeats the welcome notice at most three times a day', async () => {
    const uid = 'fn-meter';
    for (let i = 1; i <= 4; i++) {
      await db.doc(`users/${uid}`).set({ name: 'Meter', role: 'student', pushEnabled: true, favorites: [] });
      if (i <= 3) await until(async () => (await notesWithCode(uid, 'welcome')).length >= i, `welcome ${i}`);
      await db.doc(`users/${uid}`).delete();
    }
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await notesWithCode(uid, 'welcome')).length, 3);
  });
});

describe('duplicate bookings made at once (item 5a)', () => {
  it('of two requests written together for one listing, one stands and the other is cancelled as a duplicate', async () => {
    const student = 'fn-s6';
    await db.doc(`users/${student}`).set({ name: 'Race', role: 'student', pushEnabled: true, favorites: [] });
    const batch = db.batch();
    batch.set(db.doc('bookings/fn-race-1'), bookingFixture({ studentId: student, studentName: 'Race', timeSlot: '09:00' }));
    batch.set(db.doc('bookings/fn-race-2'), bookingFixture({ studentId: student, studentName: 'Race', timeSlot: '12:00' }));
    await batch.commit();
    await until(async () => (await notesWithCode(student, 'booking_invalid')).length >= 1, 'duplicate notice');
    await new Promise((r) => setTimeout(r, 2000));
    const statuses = (await Promise.all(['fn-race-1', 'fn-race-2'].map((id) => docOf(`bookings/${id}`))))
      .map((s) => s.get('status')).sort();
    assert.deepEqual(statuses, ['Cancelled', 'Pending']);
    const notes = await notesWithCode(student, 'booking_invalid');
    assert.equal(notes.length, 1);
    assert.equal(notes[0].args.reason, 'duplicate');
  });
});

// ---- Security review: erasure leftovers, booking-notice blocks, report limits ----
describe('account deletion: favorites, names left elsewhere, registry (items 2-5)', () => {
  it('a deleted person leaves no favorite count, no notice naming them, no block name; the id stays reserved', async () => {
    const uid = 'fn-gone2';
    await getAuth(app).createUser({ uid, email: 'fn-gone2@example.test', password: 'gone-password-2' });
    await db.doc(`users/${uid}`).set({ name: 'Gone Two', role: 'student', pushEnabled: true, favorites: ['fn-fav-l'] });
    await db.doc(`roles/${uid}`).set({ role: 'student' });
    await db.doc('properties/fn-fav-l').set(listingFixture('fn-ll1', { title: 'Fav Flat', favoritesCount: 1 }));
    await db.doc(`properties/fn-fav-l/favoritedBy/${uid}`).set({});
    await db.doc('bookings/fn-gone2-b').set(bookingFixture({ studentId: uid, studentName: 'Gone Two' }));
    await db.doc('users/fn-ll1/notifications/fn-gone2-note').set({
      title: 'New visit request', body: 'Gone Two asked', read: false, createdAt: Date.now(),
      code: 'new_visit_request', bookingId: 'fn-gone2-b',
    });
    await db.doc('users/fn-ll1/notifications/fn-keep-note').set({
      title: 'Other', body: 'Other', read: false, createdAt: Date.now(), code: 'booking_status', bookingId: 'fn-other-b',
    });
    await db.doc(`users/fn-ll1/blocked/${uid}`).set({ name: 'Gone Two', createdAt: Date.now() });
    // A listing of this person that predates the registry: its id must be reserved on removal.
    await db.doc('properties/fn-orphan').set(listingFixture(uid, { title: 'Orphan' }));

    await getAuth(app).deleteUser(uid);

    await until(absent(`users/${uid}`), 'profile removed');
    assert.deepEqual((await docOf(`deletedAccounts/${uid}`)).get('favorites'), ['fn-fav-l']);
    await until(absent(`properties/fn-fav-l/favoritedBy/${uid}`), 'favorite marker removed');
    await until(async () => (await docOf('properties/fn-fav-l')).get('favoritesCount') === 0, 'count stepped back');
    await until(absent('users/fn-ll1/notifications/fn-gone2-note'), 'notice naming the person removed');
    assert.equal((await docOf('users/fn-ll1/notifications/fn-keep-note')).exists, true);
    await until(async () => (await docOf(`users/fn-ll1/blocked/${uid}`)).get('name') === '', 'block name blanked');
    await until(absent('properties/fn-orphan'), 'orphan listing removed');
    const registry = await until(async () => {
      const r = await docOf('propertyIds/fn-orphan');
      return r.exists ? r : null;
    }, 'registry reserved');
    assert.equal(registry.get('landlordId'), uid);
  });
});

describe('booking notices and blocks (item 11)', () => {
  const statusNotes = async (uid, id) =>
    (await notesWithCode(uid, 'booking_status')).filter((n) => n.bookingId === id);

  it('a landlord who blocked a student gets no status notice for that student\'s change; an unblocked one does', async () => {
    for (const [student, id, blocked] of [['fn-blk', 'fn-b-blocked', true], ['fn-blk2', 'fn-b-open', false]]) {
      await db.doc(`users/${student}`).set({ name: 'Blk', role: 'student', pushEnabled: true, favorites: [] });
      if (blocked) await db.doc(`users/fn-ll1/blocked/${student}`).set({ name: 'Blk', createdAt: Date.now() });
      await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: student, studentName: 'Blk' }));
      await until(async () => (await notesWithCode('fn-ll1', 'new_visit_request')).some((n) => n.bookingId === id), 'request sent');
      await db.doc(`bookings/${id}`).update({ timeSlot: '11:00', updatedBy: student });
    }
    await until(async () => (await statusNotes('fn-ll1', 'fn-b-open')).length === 1, 'unblocked student notice');
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await statusNotes('fn-ll1', 'fn-b-blocked')).length, 0);
  });
});

describe('a block ends the pending requests between two people (P1-1)', () => {
  const landlord = 'fn-bk-ll';
  const person = (uid, role, name) =>
    db.doc(`users/${uid}`).set({ name, role, pushEnabled: true, favorites: [] });
  const noticesAbout = async (uid, id) =>
    (await db.collection(`users/${uid}/notifications`).get()).docs
      .map((d) => d.data())
      .filter((n) => n.bookingId === id);
  const state = async (id) => {
    const b = await docOf(`bookings/${id}`);
    return [b.get('status'), b.get('updatedBy')];
  };

  /** A pending visit and an accepted move-in between a new student and the landlord. */
  async function pair(student, prefix) {
    await person(landlord, 'landlord', 'Block Landlord');
    await person(student, 'student', 'Block Student');
    await db.doc('properties/fn-bk-p').set(listingFixture(landlord, { title: 'Block Flat' }));
    const own = { studentId: student, studentName: 'Block Student', landlordId: landlord, propertyId: 'fn-bk-p' };
    await db.doc(`bookings/${prefix}-pending`).set(bookingFixture(own));
    await until(async () => (await noticesAbout(landlord, `${prefix}-pending`)).length === 1, 'request announced');
    await db.doc(`bookings/${prefix}-accepted`).set(bookingFixture({ ...own, kind: 'booking', status: 'Accepted' }));
    await until(async () => (await noticesAbout(landlord, `${prefix}-accepted`)).length === 1, 'accepted announced');
  }

  const block = (by, other) => db.doc(`users/${by}/blocked/${other}`).set({ name: 'Blocked', createdAt: Date.now() });

  it('a blocking landlord: the pending request is rejected by the system and the student is not told', async () => {
    const student = 'fn-bk-s1';
    await pair(student, 'fn-bk1');
    const before = (await noticesAbout(student, 'fn-bk1-pending')).length;
    await block(landlord, student);
    await until(async () => (await docOf('bookings/fn-bk1-pending')).get('status') === 'Rejected', 'rejected');
    assert.deepEqual(await state('fn-bk1-pending'), ['Rejected', 'system']);
    assert.deepEqual(await state('fn-bk1-accepted'), ['Accepted', student]);
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await noticesAbout(student, 'fn-bk1-pending')).length, before);
  });

  it('a blocking student: the pending request is cancelled by the system and the landlord is not told', async () => {
    const student = 'fn-bk-s2';
    await pair(student, 'fn-bk2');
    await block(student, landlord);
    await until(async () => (await docOf('bookings/fn-bk2-pending')).get('status') === 'Cancelled', 'cancelled');
    assert.deepEqual(await state('fn-bk2-pending'), ['Cancelled', 'system']);
    assert.deepEqual(await state('fn-bk2-accepted'), ['Accepted', student]);
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await noticesAbout(landlord, 'fn-bk2-pending')).length, 1, 'only the original request');
  });

  it("the app's own rejection after a block is not announced; cancelling an accepted one is", async () => {
    const student = 'fn-bk-s3';
    await pair(student, 'fn-bk3');
    const before = (await noticesAbout(student, 'fn-bk3-pending')).length;
    // One write, so that the app's step is what changes the request, whichever runs first.
    const batch = db.batch();
    batch.set(db.doc(`users/${landlord}/blocked/${student}`), { name: 'Blocked', createdAt: Date.now() });
    batch.update(db.doc('bookings/fn-bk3-pending'), { status: 'Rejected', updatedBy: landlord });
    await batch.commit();
    await db.doc('bookings/fn-bk3-accepted').update({ status: 'Cancelled', updatedBy: landlord });
    await until(async () => (await noticesAbout(student, 'fn-bk3-accepted')).some((n) => n.code === 'booking_status'),
      'cancellation announced');
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await noticesAbout(student, 'fn-bk3-pending')).length, before);
    assert.deepEqual(await state('fn-bk3-pending'), ['Rejected', landlord]);
  });

  it('a request processed after a block is not announced to the blocked person', async () => {
    await person(landlord, 'landlord', 'Block Landlord');
    await db.doc('properties/fn-bk-p').set(listingFixture(landlord, { title: 'Block Flat' }));
    for (const [student, id, landlordBlocks] of [['fn-bk-s4', 'fn-bk4', true], ['fn-bk-s5', 'fn-bk5', false]]) {
      await person(student, 'student', 'Block Student');
      const [blocker, blocked] = landlordBlocks ? [landlord, student] : [student, landlord];
      await block(blocker, blocked);
      // As if the request had been written just before the block.
      await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: student, landlordId: landlord, propertyId: 'fn-bk-p' }));
      await until(async () => (await noticesAbout(blocker, id)).length === 1, `${id}: the blocker is told`);
      await new Promise((r) => setTimeout(r, 3000));
      assert.equal((await noticesAbout(blocked, id)).length, 0, id);
    }
  });
});

describe('booking lifecycle and capacity (P1-2)', () => {
  const landlord = 'fn-cap2-ll';
  const person = (uid, role = 'student', name = 'Cap Student') =>
    db.doc(`users/${uid}`).set({ name, role, pushEnabled: true, favorites: [] });
  const newListing = async (id, over = {}) => {
    await person(landlord, 'landlord', 'Cap Landlord');
    await db.doc(`properties/${id}`).set(listingFixture(landlord, { title: `Flat ${id}`, ...over }));
  };
  const noticesAbout = async (uid, id, code) =>
    (await db.collection(`users/${uid}/notifications`).get()).docs
      .map((d) => d.data())
      .filter((n) => n.bookingId === id && (!code || n.code === code));
  const state = async (id) => {
    const b = await docOf(`bookings/${id}`);
    return [b.get('status'), b.get('updatedBy')];
  };
  const beds = async (id) => {
    const p = await docOf(`properties/${id}`);
    return [p.get('availableBeds'), p.get('availability')];
  };
  const eventually = (read, expected, label) =>
    until(async () => JSON.stringify(await read()) === JSON.stringify(expected), label);
  const settle = (ms = 3000) => new Promise((r) => setTimeout(r, ms));

  /** A pending request, once its creation has been handled. */
  async function request(id, studentId, propertyId, over = {}) {
    await person(studentId);
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId, propertyId, landlordId: landlord, ...over }));
    await until(async () => (await noticesAbout(landlord, id)).length === 1, `${id} announced`);
  }
  const moveIn = { kind: 'booking', timeSlot: 'Move-in', durationMonths: 9 };
  const answer = (id, status, by = landlord) => db.doc(`bookings/${id}`).update({ status, updatedBy: by });

  it("two accepts racing for the last bed: one is accepted, the other rejected as full", async () => {
    const p = 'fn-cap2-bed';
    await newListing(p, { availableBeds: 1, availability: 'Few spaces left' });
    const ids = ['fn-cap2-bed-a', 'fn-cap2-bed-b'];
    const students = ['fn-cap2-s1', 'fn-cap2-s2'];
    for (const [i, id] of ids.entries()) await request(id, students[i], p, moveIn);

    const batch = db.batch();
    for (const id of ids) batch.update(db.doc(`bookings/${id}`), { status: 'Accepted', updatedBy: landlord });
    await batch.commit();

    const statuses = async () => (await Promise.all(ids.map(state))).map(([s]) => s).sort();
    await eventually(statuses, ['Accepted', 'Rejected'], 'one rejected');
    await settle();
    assert.deepEqual(await statuses(), ['Accepted', 'Rejected']);
    assert.deepEqual(await beds(p), [0, 'Fully Booked']);

    const lost = (await state(ids[0]))[0] === 'Rejected' ? 0 : 1;
    const won = 1 - lost;
    assert.deepEqual(await state(ids[lost]), ['Rejected', 'system']);
    assert.equal((await docOf(`bookings/${ids[won]}`)).get('bedTaken'), true);
    assert.equal((await docOf(`bookings/${ids[lost]}`)).get('bedTaken'), undefined);
    const [why] = await noticesAbout(students[lost], ids[lost], 'booking_invalid');
    assert.deepEqual(why.args, { property: `Flat ${p}`, reason: 'full' });
    assert.equal((await noticesAbout(students[lost], ids[lost], 'booking_status')).length, 0);
    assert.equal((await noticesAbout(students[won], ids[won], 'booking_status')).length, 1);

    // Cancelled by its student: the bed comes back once and the listing is open again.
    await answer(ids[won], 'Cancelled', students[won]);
    await eventually(() => beds(p), [1, 'Few spaces left'], 'bed returned');
    await settle();
    assert.deepEqual(await beds(p), [1, 'Few spaces left']);
    assert.equal((await docOf(`bookings/${ids[won]}`)).get('bedTaken'), false);
  });

  it('two accepts racing for one visit slot: one is accepted, the other rejected', async () => {
    const p = 'fn-cap2-slot';
    await newListing(p);
    const ids = ['fn-cap2-slot-a', 'fn-cap2-slot-b'];
    const students = ['fn-cap2-s3', 'fn-cap2-s4'];
    for (const [i, id] of ids.entries()) await request(id, students[i], p, { timeSlot: '03:00 PM' });

    const batch = db.batch();
    for (const id of ids) batch.update(db.doc(`bookings/${id}`), { status: 'Accepted', updatedBy: landlord });
    await batch.commit();

    const statuses = async () => (await Promise.all(ids.map(state))).map(([s]) => s).sort();
    await eventually(statuses, ['Accepted', 'Rejected'], 'one rejected');
    await settle();
    assert.deepEqual(await statuses(), ['Accepted', 'Rejected']);
    const lost = (await state(ids[0]))[0] === 'Rejected' ? 0 : 1;
    assert.deepEqual(await state(ids[lost]), ['Rejected', 'system']);
    const [why] = await noticesAbout(students[lost], ids[lost], 'booking_invalid');
    assert.equal(why.args.reason, 'slot');
    assert.equal((await noticesAbout(students[lost], ids[lost], 'booking_status')).length, 0);
    assert.deepEqual(await beds(p), [2, 'Available']);
  });

  // The server's own steps, run against the emulator's transactions directly: the bookings are
  // written already accepted, so no trigger judges them.
  it('the same accept handled twice at once, and two at once for one bed, take one bed', async () => {
    const { decideAcceptance, releaseBed } = requireFromFunctions('./lib/capacity');
    const p = 'fn-cap2-direct';
    await newListing(p, { availableBeds: 2 });
    const put = (id, studentId) =>
      db.doc(`bookings/${id}`).set(
        bookingFixture({ studentId, propertyId: p, landlordId: landlord, ...moveIn, status: 'Accepted' }),
      );
    const run = (id, studentId, eventId) =>
      decideAcceptance(db, { eventId, ref: db.doc(`bookings/${id}`), studentId });
    await put('fn-cap2-d1', 'fn-cap2-s5');
    const twice = await Promise.all([1, 2].map(() => run('fn-cap2-d1', 'fn-cap2-s5', 'fn-ev-1')));
    assert.deepEqual(twice, [{ result: 'accepted' }, { result: 'accepted' }]);
    assert.deepEqual(await beds(p), [1, 'Few spaces left']);

    await put('fn-cap2-d2', 'fn-cap2-s6');
    await put('fn-cap2-d3', 'fn-cap2-s7');
    const race = await Promise.all([
      run('fn-cap2-d2', 'fn-cap2-s6', 'fn-ev-2'),
      run('fn-cap2-d3', 'fn-cap2-s7', 'fn-ev-3'),
    ]);
    assert.deepEqual(race.map((o) => o.result).sort(), ['accepted', 'rejected']);
    assert.deepEqual(await beds(p), [0, 'Fully Booked']);

    await db.doc('bookings/fn-cap2-d1').update({ status: 'Cancelled', updatedBy: 'system' });
    const ref = db.doc('bookings/fn-cap2-d1');
    await Promise.all([releaseBed(db, ref), releaseBed(db, ref)]);
    await settle();
    assert.deepEqual(await beds(p), [1, 'Few spaces left']);
  });

  it('a reschedule frees the bed and is judged like a new request', async () => {
    const p = 'fn-cap2-move';
    const student = 'fn-cap2-s8';
    const id = 'fn-cap2-move-b';
    await newListing(p, { availableBeds: 1, availability: 'Few spaces left' });
    await request(id, student, p, moveIn);
    await answer(id, 'Accepted');
    await eventually(() => beds(p), [0, 'Fully Booked'], 'bed taken');

    // Its own bed does not count against it.
    await db.doc(`bookings/${id}`).update({ status: 'Pending', date: '2099-03-01', updatedBy: student });
    await eventually(() => beds(p), [1, 'Few spaces left'], 'bed returned');
    await until(async () => (await noticesAbout(landlord, id, 'booking_status')).length === 1, 'landlord told');
    await settle();
    assert.deepEqual(await state(id), ['Pending', student]);
    assert.equal((await noticesAbout(student, id, 'booking_invalid')).length, 0);

    // A day that has passed.
    await db.doc(`bookings/${id}`).update({ date: '2001-01-01', updatedBy: student });
    await eventually(() => state(id), ['Cancelled', 'system'], 'cancelled');
    const why = await until(async () => (await noticesAbout(student, id, 'booking_invalid'))[0], 'student told');
    assert.equal(why.args.reason, 'past');
    const told = await until(async () => {
      const notes = await noticesAbout(landlord, id, 'booking_status');
      return notes.find((n) => n.args.status === 'Cancelled');
    }, 'landlord told of the cancellation');
    // With the date the landlord knew the request by.
    assert.equal(told.args.date, '2099-03-01');
    assert.deepEqual(await beds(p), [1, 'Few spaces left']);
  });

  it('a visit slot earlier today is past, on a new request and on a reschedule', async () => {
    const { cairoToday } = requireFromFunctions('./lib/booking');
    const p = 'fn-cap2-today';
    await newListing(p);
    // Midnight has always come by now; one minute before the next one has not.
    const today = cairoToday();
    await person('fn-cap2-s9');
    await db.doc('bookings/fn-cap2-early').set(bookingFixture({
      studentId: 'fn-cap2-s9', propertyId: p, landlordId: landlord, date: today, timeSlot: '12:00 AM',
    }));
    await eventually(() => state('fn-cap2-early'), ['Cancelled', 'system'], 'early slot cancelled');
    const why = await until(
      async () => (await noticesAbout('fn-cap2-s9', 'fn-cap2-early', 'booking_invalid'))[0], 'told');
    assert.equal(why.args.reason, 'past');

    await request('fn-cap2-later', 'fn-cap2-s10', p, { date: today, timeSlot: '11:59 PM' });
    assert.deepEqual(await state('fn-cap2-later'), ['Pending', 'fn-cap2-s10']);
    await db.doc('bookings/fn-cap2-later').update({ timeSlot: '12:00 AM', updatedBy: 'fn-cap2-s10' });
    await eventually(() => state('fn-cap2-later'), ['Cancelled', 'system'], 'reschedule cancelled');
  });

  it('a removed listing cancels its pending and accepted bookings and tells each student why', async () => {
    const p = 'fn-cap2-gone';
    await newListing(p, { availableBeds: 2 });
    await request('fn-cap2-gone-v', 'fn-cap2-s11', p);
    await request('fn-cap2-gone-m', 'fn-cap2-s11', p, moveIn);
    await request('fn-cap2-gone-r', 'fn-cap2-s12', p);
    await answer('fn-cap2-gone-m', 'Accepted');
    await answer('fn-cap2-gone-r', 'Rejected');
    await eventually(() => beds(p), [1, 'Few spaces left'], 'bed taken');

    await db.doc(`properties/${p}`).delete();

    for (const id of ['fn-cap2-gone-v', 'fn-cap2-gone-m']) {
      await eventually(() => state(id), ['Cancelled', 'system'], `${id} cancelled`);
      const why = await until(
        async () => (await noticesAbout('fn-cap2-s11', id, 'booking_invalid'))[0], `${id} told`);
      assert.deepEqual(why.args, { property: `Flat ${p}`, reason: 'removed' });
      assert.equal(why.body, `Flat ${p}: the listing was removed.`);
    }
    await until(async () => (await docOf('bookings/fn-cap2-gone-m')).get('bedTaken') === false, 'mark cleared');
    await settle();
    assert.deepEqual(await state('fn-cap2-gone-r'), ['Rejected', landlord]);
    assert.equal((await noticesAbout('fn-cap2-s12', 'fn-cap2-gone-r', 'booking_invalid')).length, 0);
    assert.equal((await docOf(`properties/${p}`)).exists, false);
  });

  it('deleting an accepted move-in gives its bed back', async () => {
    const p = 'fn-cap2-del';
    const id = 'fn-cap2-del-b';
    await newListing(p, { availableBeds: 1, availability: 'Few spaces left' });
    await request(id, 'fn-cap2-s13', p, moveIn);
    await answer(id, 'Accepted');
    await until(async () => (await docOf(`bookings/${id}`)).get('bedTaken') === true, 'bed taken');
    await db.doc(`bookings/${id}`).delete();
    await eventually(() => beds(p), [1, 'Few spaces left'], 'bed returned');
  });
});

describe('stays and featured listings (P1-3)', () => {
  const landlord = 'fn-stay-ll';
  const person = (uid, role = 'student') =>
    db.doc(`users/${uid}`).set({ name: 'Stay Person', role, pushEnabled: true, favorites: [] });
  const newListing = async (id, over = {}) => {
    await person(landlord, 'landlord');
    await db.doc(`properties/${id}`).set(listingFixture(landlord, { title: `Flat ${id}`, ...over }));
  };
  const answer = (id, status, by = landlord) => db.doc(`bookings/${id}`).update({ status, updatedBy: by });
  const moveIn = { kind: 'booking', timeSlot: 'Move-in', durationMonths: 9 };
  const settle = (ms = 3000) => new Promise((r) => setTimeout(r, ms));
  const fromDay = async (propertyId, studentId) => (await docOf(`stays/${propertyId}__${studentId}`)).get('fromDay');
  const stayFrom = (propertyId, studentId, day) =>
    until(async () => (await fromDay(propertyId, studentId)) === day, `stay of ${studentId} from ${day}`);
  const noStay = (propertyId, studentId) => until(absent(`stays/${propertyId}__${studentId}`), 'stay removed');

  /** A pending request, once its creation has been handled. */
  async function request(id, studentId, propertyId, over = {}) {
    await person(studentId);
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId, propertyId, landlordId: landlord, ...over }));
    await until(
      async () => (await db.collection(`users/${landlord}/notifications`).where('bookingId', '==', id).get()).size > 0,
      `${id} announced`);
  }

  it('an accepted visit gives a stay from its date; cancelled before then, the stay goes', async () => {
    const [p, student, id] = ['fn-stay-p1', 'fn-stay-s1', 'fn-stay-b1'];
    await newListing(p);
    await request(id, student, p);
    assert.equal((await docOf(`stays/${p}__${student}`)).exists, false);
    await answer(id, 'Accepted');
    await stayFrom(p, student, 20990101);
    assert.deepEqual((await docOf(`stays/${p}__${student}`)).data(),
      { propertyId: p, studentId: student, landlordId: landlord, fromDay: 20990101 });
    await answer(id, 'Cancelled', student);
    await noStay(p, student);
  });

  it('a stay whose day has come survives the cancellation', async () => {
    const { cairoToday } = requireFromFunctions('./lib/booking');
    const [p, student, id] = ['fn-stay-p2', 'fn-stay-s2', 'fn-stay-b2'];
    await newListing(p);
    const today = cairoToday();
    await request(id, student, p, { date: today, timeSlot: '11:59 PM' });
    await answer(id, 'Accepted');
    const day = Number(today.replaceAll('-', ''));
    await stayFrom(p, student, day);
    await answer(id, 'Cancelled');
    await settle();
    assert.equal(await fromDay(p, student), day);
  });

  it('the stay starts with the earliest accepted booking and follows what is left, to nothing', async () => {
    const [p, student] = ['fn-stay-p3', 'fn-stay-s3'];
    await newListing(p);
    await request('fn-stay-b3m', student, p, { ...moveIn, date: '2099-03-01' });
    await request('fn-stay-b3v', student, p);
    await answer('fn-stay-b3m', 'Accepted');
    await stayFrom(p, student, 20990301);
    await answer('fn-stay-b3v', 'Accepted');
    await stayFrom(p, student, 20990101);
    // A reschedule takes the visit out of Accepted.
    await db.doc('bookings/fn-stay-b3v').update({ status: 'Pending', date: '2099-02-01', updatedBy: student });
    await stayFrom(p, student, 20990301);
    // An administrator removes the last accepted booking.
    await db.doc('bookings/fn-stay-b3m').delete();
    await noStay(p, student);
  });

  it('an accept the system turns down gives no stay', async () => {
    const [p, student, id] = ['fn-stay-p4', 'fn-stay-s4', 'fn-stay-b4'];
    await newListing(p, { availableBeds: 0 });
    await request(id, student, p, moveIn);
    await answer(id, 'Accepted');
    await until(async () => (await docOf(`bookings/${id}`)).get('status') === 'Rejected', 'rejected as full');
    await settle();
    assert.equal((await docOf(`stays/${p}__${student}`)).exists, false);
  });

  it('a removed listing takes its stays, those already begun included', async () => {
    const p = 'fn-stay-p5';
    await newListing(p);
    await db.doc(`stays/${p}__fn-stay-s5`).set(
      { propertyId: p, studentId: 'fn-stay-s5', landlordId: landlord, fromDay: 20200101 });
    await db.doc(`properties/${p}`).delete();
    await noStay(p, 'fn-stay-s5');
  });

  it('a deleted account takes the stays that name it, as student or as landlord', async () => {
    const uid = 'fn-stay-gone';
    await getAuth(app).createUser({ uid, email: 'fn-stay-gone@example.test', password: 'gone-password-1' });
    await person(uid);
    const stays = [
      { propertyId: 'fn-stay-a', studentId: uid, landlordId: landlord, fromDay: 20200101 },
      { propertyId: 'fn-stay-b', studentId: 'fn-stay-s6', landlordId: uid, fromDay: 20200101 },
      { propertyId: 'fn-stay-c', studentId: 'fn-stay-s6', landlordId: landlord, fromDay: 20200101 },
    ];
    for (const s of stays) await db.doc(`stays/${s.propertyId}__${s.studentId}`).set(s);
    await getAuth(app).deleteUser(uid);
    await noStay('fn-stay-a', uid);
    await noStay('fn-stay-b', 'fn-stay-s6');
    assert.equal(await fromDay('fn-stay-c', 'fn-stay-s6'), 20200101);
  });

  it('a featured listing loses the mark when its title or place changes, and not otherwise', async () => {
    const p = 'fn-stay-featured';
    const ref = db.doc(`properties/${p}`);
    await newListing(p, { featured: true, lat: 30.03, lng: 31.21 });
    const mark = async () => (await docOf(`properties/${p}`)).get('featured');

    await ref.update({ description: 'Brighter.', monthlyRent: 6500, views: 3 });
    await settle();
    assert.equal(await mark(), true);

    for (const change of [{ title: 'Another Flat' }, { address: '2 Test St' }, { university: 'Ain Shams University' }, { lat: 30.07 }]) {
      await ref.update(change);
      await until(async () => (await mark()) === false, `unfeatured after ${Object.keys(change)}`);
      // An administrator featuring it again is left alone.
      await ref.update({ featured: true });
      await settle(1500);
      assert.equal(await mark(), true);
    }
  });

  it('an inspected listing loses the mark when its title or place changes, and not otherwise', async () => {
    const p = 'fn-stay-inspected';
    const ref = db.doc(`properties/${p}`);
    await newListing(p, { lat: 30.03, lng: 31.21 });
    const mark = async () => (await docOf(`properties/${p}`)).get('inspection');
    const inspect = () => ref.update({ inspection: { date: '2026-11-20', note: 'Visited.', at: Date.now() } });

    await inspect();
    await ref.update({ description: 'Brighter.', monthlyRent: 6500, views: 3, featured: true });
    await settle();
    assert.equal((await mark()).note, 'Visited.');

    for (const change of [{ title: 'Another Flat' }, { address: '2 Test St' }, { university: 'Ain Shams University' }, { lng: 31.3 }]) {
      await ref.update(change);
      await until(async () => (await mark()) === undefined, `mark removed after ${Object.keys(change)}`);
      // An administrator inspecting it again is left alone.
      await inspect();
      await settle(1500);
      assert.equal((await mark()).note, 'Visited.');
    }
  });
});

describe('review reports (S1)', () => {
  const author = 'fn-rv-author';
  const reportOf = (reviewId, reporter, over = {}) => ({
    reviewId, propertyId: reviewId.split('__')[0], authorId: author, reporterId: reporter, text: 'Rude words.',
    reason: 'Spam or scam', status: 'open', createdAt: Date.now(), ...over,
  });
  const review = (pid, uid = author) => ({
    propertyId: pid, userId: uid, userName: 'Rv', userAvatarUrl: null, rating: 1,
    categories: { security: 1, cleanliness: 1, electricity: 1, water: 1, landlord: 1, value: 1 },
    comment: 'Rude words.', createdAt: Date.now(), verifiedStudent: false,
  });
  const file = (reviewId, reporter, over) =>
    db.doc(`reviewReports/${reviewId}__${reporter}`).set(reportOf(reviewId, reporter, over));

  it('a reporter over the report limit has the extra review report removed, and is not blocked', async () => {
    const reporter = 'fn-rv-limit';
    await db.doc(`rateLimits/${reporter}`).set({ counters: { report_day: { start: Date.now(), count: 10 } } });
    await file('fn-p1__fn-rv-limit-author', reporter);
    await until(absent(`reviewReports/fn-p1__fn-rv-limit-author__${reporter}`), 'extra report removed');
    assert.equal((await docOf(`rateLimits/${reporter}`)).get('blockedUntil'), undefined);
  });

  it('a removed review takes its reports, resolved ones too, and leaves those on other reviews', async () => {
    const pid = 'fn-rv-p1';
    await db.doc(`properties/${pid}`).set(listingFixture('fn-ll1'));
    const gone = `${pid}__${author}`;
    const stays = `${pid}__fn-rv-other`;
    await db.doc(`reviews/${gone}`).set(review(pid));
    await db.doc(`reviews/${stays}`).set(review(pid, 'fn-rv-other'));
    await file(gone, 'fn-rv-r1');
    await file(gone, 'fn-rv-r2', { status: 'resolved' });
    await file(stays, 'fn-rv-r1', { authorId: 'fn-rv-other' });

    await db.doc(`reviews/${gone}`).delete();

    await until(absent(`reviewReports/${gone}__fn-rv-r1`), 'open report removed');
    await until(absent(`reviewReports/${gone}__fn-rv-r2`), 'resolved report removed');
    assert.equal((await docOf(`reviewReports/${stays}__fn-rv-r1`)).exists, true);
  });

  it('a removed listing takes the reports on its reviews, with or without the review', async () => {
    const pid = 'fn-rv-p2';
    await db.doc(`properties/${pid}`).set(listingFixture('fn-ll1'));
    const stored = `${pid}__${author}`;
    const orphan = `${pid}__fn-rv-missing`;
    await db.doc(`reviews/${stored}`).set(review(pid));
    await file(stored, 'fn-rv-r1');
    await file(orphan, 'fn-rv-r1');

    await db.doc(`properties/${pid}`).delete();

    await until(absent(`reviews/${stored}`), 'review removed');
    await until(absent(`reviewReports/${stored}__fn-rv-r1`), 'report removed');
    await until(absent(`reviewReports/${orphan}__fn-rv-r1`), 'report without a review removed');
  });

  it('account deletion keeps the reports by and about the person, as it keeps message reports', async () => {
    const uid = 'fn-rv-gone';
    await getAuth(app).createUser({ uid, email: 'fn-rv-gone@example.test', password: 'gone-password-1' });
    await db.doc(`users/${uid}`).set({ name: 'Gone', role: 'student', pushEnabled: true, favorites: [] });
    const own = `fn-p1__${uid}`;
    const others = `fn-p1__${author}`;
    await db.doc(`reviews/${own}`).set(review('fn-p1', uid));
    await db.doc(`reviews/${others}`).set(review('fn-p1'));
    await file(own, 'fn-rv-r1', { authorId: uid });
    await file(others, uid);
    await db.doc(`messageReports/fn-rv-m1__${uid}`).set({
      messageId: 'fn-rv-m1', reporterId: uid, senderId: 'fn-s2', text: 'spam', reason: 'Spam or scam',
      status: 'open', createdAt: Date.now(),
    });

    await getAuth(app).deleteUser(uid);

    await until(absent(`users/${uid}`), 'profile removed');
    await until(async () => (await docOf(`reviews/${own}`)).get('userName') === '', 'review anonymised');
    await new Promise((r) => setTimeout(r, 3000));
    for (const path of [`reviewReports/${own}__fn-rv-r1`, `reviewReports/${others}__${uid}`]) {
      assert.equal((await docOf(path)).get('text'), 'Rude words.', path);
    }
    assert.equal((await docOf(`reviewReports/${others}__${uid}`)).get('reporterId'), uid);
    assert.equal((await docOf(`messageReports/fn-rv-m1__${uid}`)).get('reporterId'), uid);
  });
});

describe('report limits do not block (item 8)', () => {
  it('a reporter over the report limit has the extra report removed, and is not blocked from other writes', async () => {
    const reporter = 'fn-rep2';
    await db.doc(`rateLimits/${reporter}`).set({ counters: { report_day: { start: Date.now(), count: 10 } } });
    await db.doc(`messageReports/fn-rep2-m1__${reporter}`).set({
      messageId: 'fn-rep2-m1', reporterId: reporter, senderId: 'fn-s2', text: 'spam', reason: 'Spam',
      status: 'open', createdAt: Date.now(),
    });
    await until(absent(`messageReports/fn-rep2-m1__${reporter}`), 'extra report removed');
    assert.equal((await docOf(`rateLimits/${reporter}`)).get('blockedUntil'), undefined);
  });
});

describe('contact privacy (P1-4)', () => {
  const landlord = 'fn-pc-ll';
  const person = (uid, name, role = 'student') =>
    db.doc(`users/${uid}`).set({ name, role, pushEnabled: true, favorites: [] });
  const newListing = async (id) => {
    await person(landlord, 'Pc Landlord', 'landlord');
    await db.doc(`properties/${id}`).set(listingFixture(landlord, { title: `Flat ${id}`, landlordName: 'Pc Landlord' }));
    await db.doc(`properties/${id}/private/contact`).set({ phone: '0100000001' });
  };
  const message = (id, propertyId, senderId, receiverId) =>
    db.doc(`messages/${id}`).set({
      threadId: `${propertyId}__${senderId}__${receiverId}`, propertyId, propertyTitle: `Flat ${propertyId}`,
      senderId, senderName: 'S', receiverId, receiverName: 'R', participants: [senderId, receiverId],
      text: 'hello', createdAt: Date.now(), read: false,
    });
  const contactOf = (studentId, landlordId = landlord) => `contacts/${landlordId}__${studentId}`;
  const contact = (studentId) =>
    until(async () => (await docOf(contactOf(studentId))).data(), `contact of ${studentId}`);
  const settle = () => new Promise((r) => setTimeout(r, 3000));

  it("a student's message to the owner makes the contact, with both profile names", async () => {
    await newListing('fn-pc-p1');
    await person('fn-pc-s1', 'Pc Student');
    await message('fn-pc-m1', 'fn-pc-p1', 'fn-pc-s1', landlord);

    const made = await contact('fn-pc-s1');
    assert.equal(made.landlordId, landlord);
    assert.equal(made.studentId, 'fn-pc-s1');
    assert.equal(made.landlordName, 'Pc Landlord');
    assert.equal(made.studentName, 'Pc Student');
  });

  it("the owner's own message makes none, in either direction", async () => {
    await newListing('fn-pc-p2');
    await person('fn-pc-s2', 'Never Wrote');
    await message('fn-pc-m2', 'fn-pc-p2', landlord, 'fn-pc-s2');
    await settle();
    assert.equal((await docOf(contactOf('fn-pc-s2'))).exists, false);
    assert.equal((await docOf(`contacts/fn-pc-s2__${landlord}`)).exists, false);
  });

  it('a booking request makes the contact', async () => {
    await newListing('fn-pc-p3');
    await person('fn-pc-s3', 'Pc Booker');
    await db.doc('bookings/fn-pc-b3').set(
      bookingFixture({ studentId: 'fn-pc-s3', propertyId: 'fn-pc-p3', landlordId: landlord }));
    assert.equal((await contact('fn-pc-s3')).studentName, 'Pc Booker');
  });

  it('a message over the rate limit makes no contact', async () => {
    await newListing('fn-pc-p4');
    await person('fn-pc-s4', 'Pc Flood');
    const now = Date.now();
    await db.doc('rateLimits/fn-pc-s4').set({ blockedUntil: new Date(now + 3600000) });
    await message('fn-pc-m4', 'fn-pc-p4', 'fn-pc-s4', landlord);
    await until(absent('messages/fn-pc-m4'), 'message removed');
    assert.equal((await docOf(contactOf('fn-pc-s4'))).exists, false);
  });

  it('a rename reaches the contact and the listing', async () => {
    await newListing('fn-pc-p5');
    await person('fn-pc-s5', 'Before');
    await message('fn-pc-m5', 'fn-pc-p5', 'fn-pc-s5', landlord);
    await contact('fn-pc-s5');

    await db.doc('users/fn-pc-s5').update({ name: 'After' });
    await until(async () => (await docOf(contactOf('fn-pc-s5'))).get('studentName') === 'After', 'student renamed');

    await db.doc(`users/${landlord}`).update({ name: 'Pc Renamed' });
    await until(async () => (await docOf(contactOf('fn-pc-s5'))).get('landlordName') === 'Pc Renamed', 'contact');
    await until(async () => (await docOf('properties/fn-pc-p5')).get('landlordName') === 'Pc Renamed', 'listing');
  });

  it('a removed listing takes its phone number, and the contact stays', async () => {
    await newListing('fn-pc-p6');
    await person('fn-pc-s6', 'Pc Six');
    await message('fn-pc-m6', 'fn-pc-p6', 'fn-pc-s6', landlord);
    await contact('fn-pc-s6');

    await db.doc('properties/fn-pc-p6').delete();

    await until(absent('properties/fn-pc-p6/private/contact'), 'number removed');
    assert.equal((await docOf(contactOf('fn-pc-s6'))).exists, true);
  });

  it('a deleted account takes the contacts that name it, and a landlord their numbers', async () => {
    const [owner, student, other, pid] = ['fn-pc-del-ll', 'fn-pc-del-s', 'fn-pc-del-s2', 'fn-pc-del-p'];
    await getAuth(app).createUser({ uid: owner, email: 'fn-pc-del-ll@example.test', password: 'gone-password-1' });
    await getAuth(app).createUser({ uid: student, email: 'fn-pc-del-s@example.test', password: 'gone-password-1' });
    await person(owner, 'Del Landlord', 'landlord');
    await person(student, 'Del Student');
    await person(other, 'Stays Here');
    await newListing('fn-pc-p7');
    await db.doc(`properties/${pid}`).set(listingFixture(owner, { title: `Flat ${pid}` }));
    await db.doc(`properties/${pid}/private/contact`).set({ phone: '0100000009' });
    // The student has written to two landlords; the other student to the one being deleted.
    await message('fn-pc-d1', pid, student, owner);
    await message('fn-pc-d2', 'fn-pc-p7', student, landlord);
    await message('fn-pc-d3', pid, other, owner);
    for (const path of [contactOf(student, owner), contactOf(student), contactOf(other, owner)]) {
      await until(async () => (await docOf(path)).exists, path);
    }

    await getAuth(app).deleteUser(student);
    await until(absent(contactOf(student)), "student's contact removed");
    await until(absent(contactOf(student, owner)), "student's other contact removed");
    assert.equal((await docOf(contactOf(other, owner))).exists, true);

    await getAuth(app).deleteUser(owner);
    await until(absent(contactOf(other, owner)), "landlord's contact removed");
    await until(absent(`properties/${pid}`), 'listing removed');
    await until(absent(`properties/${pid}/private/contact`), 'number removed');
  });
});

describe('student cards (P2-5)', () => {
  const cardPath = (uid) => `studentCards/${uid}`;
  const card = (uid, check = () => true) =>
    until(async () => {
      const data = (await docOf(cardPath(uid))).data();
      return data && check(data) ? data : null;
    }, `card of ${uid}`);
  const settle = () => new Promise((r) => setTimeout(r, 3000));
  const student = (name, over = {}) => ({
    name, email: 'private@cu.edu.eg', phone: '0100000000', role: 'student', university: 'Cairo University, Giza',
    budget: 3500, avatarUrl: null, pushEnabled: true, favorites: ['p1'], ...over,
  });

  it('a student profile gets a card of five fields, dated from the Auth account', async () => {
    const uid = 'fn-card-s1';
    const account = await getAuth(app).createUser({ uid, email: 'fn-card-s1@example.test', password: 'card-password-1' });
    await db.doc(`users/${uid}`).set(student('Card Student'));
    assert.deepEqual(await card(uid), {
      name: 'Card Student',
      avatarUrl: null,
      university: 'Cairo University, Giza',
      memberSince: Date.parse(account.metadata.creationTime),
      verified: false,
    });
  });

  it('the card follows a change of name, university and picture', async () => {
    const uid = 'fn-card-s2';
    await db.doc(`users/${uid}`).set(student('Before'));
    const first = await card(uid);
    await db.doc(`users/${uid}`).update({
      name: 'After', university: 'Ain Shams University', avatarUrl: 'https://pictures.test/a.jpg', budget: 9000,
    });
    const next = await card(uid, (c) => c.name === 'After');
    assert.deepEqual(next, {
      ...first, name: 'After', university: 'Ain Shams University', avatarUrl: 'https://pictures.test/a.jpg',
    });
  });

  it('the card is verified while the verification record is approved', async () => {
    const uid = 'fn-card-s3';
    await db.doc(`users/${uid}`).set(student('Verify Me'));
    await card(uid);
    await db.doc(`verifications/${uid}`).set({ role: 'student', status: 'pending' });
    await db.doc(`verifications/${uid}`).update({ status: 'approved' });
    await card(uid, (c) => c.verified === true);
    await db.doc(`verifications/${uid}`).update({ status: 'revoked' });
    await card(uid, (c) => c.verified === false);
    await db.doc(`verifications/${uid}`).update({ status: 'approved' });
    await card(uid, (c) => c.verified === true);
    await db.doc(`verifications/${uid}`).delete();
    await card(uid, (c) => c.verified === false);
  });

  it('a landlord gets no card, whatever their verification says', async () => {
    const uid = 'fn-card-ll';
    await db.doc(`users/${uid}`).set(student('Card Landlord', { role: 'landlord' }));
    await db.doc(`verifications/${uid}`).set({ role: 'landlord', status: 'approved' });
    await settle();
    assert.equal((await docOf(cardPath(uid))).exists, false);
  });

  it('a removed profile takes its card', async () => {
    const uid = 'fn-card-s4';
    await db.doc(`users/${uid}`).set(student('Leaving'));
    await card(uid);
    await db.doc(`users/${uid}`).delete();
    await until(absent(cardPath(uid)), 'card removed');
  });

  it('a deleted account takes its card, and no later write brings it back', async () => {
    const uid = 'fn-card-s5';
    await getAuth(app).createUser({ uid, email: 'fn-card-s5@example.test', password: 'card-password-5' });
    await db.doc(`users/${uid}`).set(student('Erased'));
    await db.doc(`verifications/${uid}`).set({ role: 'student', status: 'approved' });
    await card(uid, (c) => c.verified === true);

    await getAuth(app).deleteUser(uid);

    await until(absent(cardPath(uid)), 'card removed');
    await until(absent(`verifications/${uid}`), 'erasure done');
    // A profile written all the same (the rules refuse a client) gets none.
    await db.doc(`users/${uid}`).set(student('Back'));
    await settle();
    assert.equal((await docOf(cardPath(uid))).exists, false);
  });
});

describe("daily figures (P3-2)", () => {
  const { cairoToday } = requireFromFunctions("./lib/booking");
  const today = () => cairoToday().replaceAll("-", "");
  const settle = () => new Promise((r) => setTimeout(r, 3000));
  // The listing's figures added up over its days (a run may cross midnight in Cairo).
  const totals = async (pid) => {
    const sum = { views: 0, saves: 0, requests: 0, accepted: 0 };
    for (const d of (await db.collection(`properties/${pid}/dailyStats`).get()).docs) {
      for (const key of Object.keys(sum)) sum[key] += d.get(key);
    }
    return sum;
  };
  const reaches = (pid, key, value) =>
    until(async () => (await totals(pid))[key] === value, `${key} of ${pid} to be ${value}`);
  const person = (uid, role) => db.doc(`users/${uid}`).set({ name: uid, role, pushEnabled: true, favorites: [] });
  const status = async (id) => (await docOf(`bookings/${id}`)).get("status");

  it("views and saves are counted under the Cairo date; a save removed and made again counts once", async () => {
    const pid = "fn-day-1";
    await db.doc(`properties/${pid}`).set(listingFixture("fn-ll1"));
    const before = today();
    await db.doc(`properties/${pid}/viewedBy/fn-day-s1`).set({});
    await db.doc(`properties/${pid}/favoritedBy/fn-day-s1`).set({});
    await reaches(pid, "views", 1);
    await reaches(pid, "saves", 1);
    const [first] = (await db.collection(`properties/${pid}/dailyStats`).get()).docs;
    assert.ok([before, today()].includes(first.id), first.id);
    assert.deepEqual(Object.keys(first.data()).sort(), ["accepted", "landlordId", "requests", "saves", "views"]);
    assert.equal(first.get("landlordId"), "fn-ll1");

    await db.doc(`properties/${pid}/favoritedBy/fn-day-s1`).delete();
    await db.doc(`properties/${pid}/favoritedBy/fn-day-s1`).set({});
    await db.doc(`properties/${pid}/favoritedBy/fn-day-s2`).set({});
    await reaches(pid, "saves", 2);
    await settle();
    assert.deepEqual(await totals(pid), { views: 1, saves: 2, requests: 0, accepted: 0 });
  });

  it("a valid request and its first accept are counted; an invalid request is not", async () => {
    const pid = "fn-day-2";
    const uid = "fn-day-s3";
    await person(uid, "student");
    await db.doc(`properties/${pid}`).set(listingFixture("fn-ll1"));
    const request = (id, over = {}) =>
      db.doc(`bookings/${id}`).set(bookingFixture({ studentId: uid, propertyId: pid, ...over }));
    await request("fn-day-past", { date: "2001-01-01" });
    await until(async () => (await status("fn-day-past")) === "Cancelled", "past request cancelled");
    await request("fn-day-b");
    await reaches(pid, "requests", 1);

    const accept = () => db.doc("bookings/fn-day-b").update({ status: "Accepted", updatedBy: "fn-ll1" });
    await accept();
    await reaches(pid, "accepted", 1);
    // Rescheduled by the student and accepted again.
    await db.doc("bookings/fn-day-b").update({ status: "Pending", timeSlot: "11:00", updatedBy: uid });
    await settle();
    await accept();
    await settle();
    assert.equal(await status("fn-day-b"), "Accepted");
    assert.deepEqual(await totals(pid), { views: 0, saves: 0, requests: 1, accepted: 1 });
    // The listing's own count of requests, which every student reads.
    assert.equal((await docOf(`properties/${pid}`)).get("requestsCount"), 1);
  });

  it("a removed listing takes its figures, and a late event writes none", async () => {
    const pid = "fn-day-3";
    await db.doc(`properties/${pid}`).set(listingFixture("fn-ll1"));
    await db.doc(`properties/${pid}/viewedBy/fn-day-s1`).set({});
    await reaches(pid, "views", 1);

    await db.doc(`properties/${pid}`).delete();

    await until(async () => (await countOf(`properties/${pid}/dailyStats`)) === 0, "figures removed");
    await db.doc(`properties/${pid}/viewedBy/fn-day-s2`).set({});
    await settle();
    assert.equal(await countOf(`properties/${pid}/dailyStats`), 0);
  });

  it("a deleted landlord account takes the figures of its listings", async () => {
    const uid = "fn-day-ll";
    const pid = "fn-day-4";
    await getAuth(app).createUser({ uid, email: "fn-day-ll@example.test", password: "day-password-1" });
    await person(uid, "landlord");
    await db.doc(`properties/${pid}`).set(listingFixture(uid));
    await db.doc(`properties/${pid}/viewedBy/fn-day-s1`).set({});
    await reaches(pid, "views", 1);
    // A day from before, as the collection would hold after a while.
    await db.doc(`properties/${pid}/dailyStats/20260101`).set({ landlordId: uid, views: 1, saves: 0, requests: 0, accepted: 0 });

    await getAuth(app).deleteUser(uid);

    await until(absent(`properties/${pid}`), "listing removed");
    await until(async () => (await countOf(`properties/${pid}/dailyStats`)) === 0, "figures removed");
  });
});

describe('listings hidden from students (S2)', () => {
  const hiddenOf = async (id) => (await db.doc(`properties/${id}`).get()).get('hidden');
  const shows = (id, value) => until(async () => (await hiddenOf(id)) === value, `${id} hidden ${value}`);
  const noteFor = (uid, bookingId) =>
    until(async () => (await notesWithCode(uid, 'booking_invalid')).find((n) => n.bookingId === bookingId), uid);
  const statusOf = (id) =>
    until(async () => {
      const snap = await db.doc(`bookings/${id}`).get();
      return snap.get('updatedBy') === 'system' ? snap.get('status') : null;
    }, `${id} closed by the system`);

  const landlord = async (uid, ...listings) => {
    await db.doc(`users/${uid}`).set({ name: 'Hana', role: 'landlord', pushEnabled: true, favorites: [] });
    for (const id of listings) await db.doc(`properties/${id}`).set(listingFixture(uid));
  };
  const suspend = (uid) => db.doc(`suspensions/${uid}`).set({ reason: 'x', adminId: 'a', createdAt: Date.now() });
  const verdict = (uid, status) => db.doc(`verifications/${uid}`).set({ role: 'landlord', status });

  it('a suspension hides every listing and lifting it shows them again', async () => {
    await landlord('fn-h1', 'fn-h1a', 'fn-h1b');
    await suspend('fn-h1');
    await shows('fn-h1a', true);
    await shows('fn-h1b', true);
    await db.doc('suspensions/fn-h1').delete();
    await shows('fn-h1a', false);
    await shows('fn-h1b', false);
  });

  it('a withdrawn approval hides them; with both causes they return only when neither holds', async () => {
    await landlord('fn-h2', 'fn-h2a');
    await verdict('fn-h2', 'revoked');
    await shows('fn-h2a', true);
    await suspend('fn-h2');
    await verdict('fn-h2', 'approved');
    // Given the functions time to act: the suspension still holds.
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal(await hiddenOf('fn-h2a'), true);
    await verdict('fn-h2', 'revoked');
    await db.doc('suspensions/fn-h2').delete();
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal(await hiddenOf('fn-h2a'), true);
    await verdict('fn-h2', 'approved');
    await shows('fn-h2a', false);
  });

  it('a new listing of a revoked landlord is hidden; one of a never-verified landlord is not', async () => {
    await landlord('fn-h3');
    await verdict('fn-h3', 'revoked');
    await db.doc('properties/fn-h3new').set(listingFixture('fn-h3'));
    await shows('fn-h3new', true);
    await landlord('fn-h4', 'fn-h4new');
    await until(async () => (await notesWithCode('fn-h4', 'listing_published')).length > 0, 'published');
    assert.equal(await hiddenOf('fn-h4new'), undefined);
  });

  it('a listing over the rate limit is still removed, and the rest of a revoked landlord stay hidden', async () => {
    await landlord('fn-h7');
    await verdict('fn-h7', 'revoked');
    await Promise.all(Array.from({ length: 21 }, (_, i) => db.doc(`properties/fn-h7-${i}`).set(listingFixture('fn-h7'))));
    const stored = async () => (await db.collection('properties').where('landlordId', '==', 'fn-h7').get()).docs;
    await until(async () => {
      const docs = await stored();
      return docs.length === 20 && docs.every((d) => d.get('hidden') === true);
    }, 'twenty hidden listings', 60000);
    // Nothing brings the removed one back.
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await stored()).length, 20);
  });

  it('accepting a request for a hidden listing is undone, and both are told', async () => {
    await landlord('fn-h5', 'fn-h5a');
    await db.doc('users/fn-h5s').set({ name: 'Huda', role: 'student', pushEnabled: true, favorites: [] });
    const id = 'fn-h5-accept';
    await db.doc(`bookings/${id}`).set(bookingFixture({
      studentId: 'fn-h5s', landlordId: 'fn-h5', propertyId: 'fn-h5a', kind: 'booking', timeSlot: 'Move-in',
    }));
    await until(async () => (await notesWithCode('fn-h5s', 'booking_sent')).length > 0, 'sent');
    await verdict('fn-h5', 'revoked');
    await shows('fn-h5a', true);
    await db.doc(`bookings/${id}`).update({ status: 'Accepted', updatedBy: 'fn-h5' });
    assert.equal(await statusOf(id), 'Rejected');
    for (const uid of ['fn-h5s', 'fn-h5']) {
      const note = await noteFor(uid, id);
      assert.deepEqual(note.args, { property: 'Test Flat', reason: 'unavailable' });
      assert.equal(note.body, 'Test Flat: the listing is not available right now.');
    }
    const listing = await db.doc('properties/fn-h5a').get();
    assert.equal(listing.get('availableBeds'), 2);
    assert.equal((await db.doc('stays/fn-h5a__fn-h5s').get()).exists, false);
  });

  it('rescheduling a request for a hidden listing cancels it, and both are told', async () => {
    await landlord('fn-h6', 'fn-h6a');
    await db.doc('users/fn-h6s').set({ name: 'Hadi', role: 'student', pushEnabled: true, favorites: [] });
    const id = 'fn-h6-move';
    await db.doc(`bookings/${id}`).set(bookingFixture({ studentId: 'fn-h6s', landlordId: 'fn-h6', propertyId: 'fn-h6a' }));
    await until(async () => (await notesWithCode('fn-h6s', 'visit_scheduled')).length > 0, 'sent');
    await suspend('fn-h6');
    await shows('fn-h6a', true);
    await db.doc(`bookings/${id}`).update({ date: '2099-02-02', updatedBy: 'fn-h6s' });
    assert.equal(await statusOf(id), 'Cancelled');
    assert.equal((await noteFor('fn-h6s', id)).args.reason, 'unavailable');
    const told = await until(
      async () => (await notesWithCode('fn-h6', 'booking_status')).find((n) => n.bookingId === id), 'landlord');
    assert.equal(told.args.status, 'Cancelled');
  });
});

// The daily job (lib/verification.js) is run from here against the emulators, with the clock it is
// given; the triggers its writes fire run in the Functions emulator.
describe('approvals expire and documents are deleted (S3)', () => {
  const { dailyUpkeep, expireApprovals, removeDocuments, removeOldDocuments } =
    requireFromFunctions('./lib/verification');
  const DAY = 24 * 60 * 60 * 1000;
  const pause = (ms = 50) => new Promise((r) => setTimeout(r, ms));
  const folder = (uid) => `verification_docs/${uid}/`;
  const upload = async (uid, ...names) => {
    for (const name of names) {
      await bucket.file(folder(uid) + name).save(Buffer.from('x'), { contentType: 'image/png', resumable: false });
    }
  };
  const stored = async (uid) =>
    (await bucket.getFiles({ prefix: folder(uid) }))[0].map((f) => f.name.slice(folder(uid).length)).sort();
  const recordOf = async (uid) => (await db.doc(`verifications/${uid}`).get()).data();
  const record = (uid, names, over = {}) => ({
    role: 'student', status: 'approved', fullName: 'Vera', documents: names.map((n) => folder(uid) + n),
    note: '', submittedAt: Date.now(), reviewedAt: Date.now(), reviewedBy: 'a', ...over,
  });
  const pending = (uid, names) => record(uid, names, { status: 'pending', reviewedAt: 0, reviewedBy: '' });

  /** An account whose files were uploaded and then decided on, a moment apart. */
  const decidedAccount = async (uid, names, over = {}) => {
    await db.doc(`users/${uid}`).set({ name: 'Vera', role: over.role ?? 'student', pushEnabled: true, favorites: [] });
    await upload(uid, ...names);
    await pause();
    const data = record(uid, names, over);
    await db.doc(`verifications/${uid}`).set(data);
    await pause();
    return data;
  };
  // 31 days from now.
  const later = () => Date.now() + 31 * DAY;

  /** The bucket, with `act` run once, just before the first file is deleted. */
  const interrupting = (act) => {
    let first = true;
    return {
      getFiles: (query) => bucket.getFiles(query),
      file: (name, options) => ({
        delete: async (how) => {
          if (first) {
            first = false;
            await act();
          }
          return bucket.file(name, options).delete(how);
        },
      }),
    };
  };

  it('a lapsed approval expires once, tells the account, and hides a landlord\'s listings until approved again', async () => {
    const uid = 'fn-x1';
    await db.doc('properties/fn-x1a').set(listingFixture(uid));
    const before = await decidedAccount(uid, [], { role: 'landlord', expiresAt: Date.now() - 1000 });
    const first = await expireApprovals(db, Date.now());
    assert.equal(first.expired, 1);
    assert.deepEqual(await recordOf(uid), { ...before, status: 'expired', reviewedBy: 'system' });
    assert.equal((await expireApprovals(db, Date.now())).expired, 0);
    const notes = await notesWithCode(uid, 'verification_expired');
    assert.equal(notes.length, 1);
    assert.equal(notes[0].title, 'Verification expired');
    await until(async () => (await db.doc('properties/fn-x1a').get()).get('hidden') === true, 'hidden');
    await db.doc(`verifications/${uid}`).set({
      ...before, expiresAt: Date.now() + 90 * DAY, reviewedAt: Date.now(),
    });
    await until(async () => (await db.doc('properties/fn-x1a').get()).get('hidden') === false, 'shown');
  });

  it('a newer approval made while the job runs is not overwritten', async () => {
    const uid = 'fn-x2';
    await decidedAccount(uid, [], { expiresAt: Date.now() - 1000 });
    const newer = record(uid, [], { expiresAt: Date.now() + 90 * DAY });
    // Stored after the job found the old approval, before it read the record again.
    const racing = Object.create(db);
    racing.collection = (name) => db.collection(name);
    racing.doc = (p) => db.doc(p);
    racing.runTransaction = async (body) => {
      await db.doc(`verifications/${uid}`).set(newer);
      return db.runTransaction(body);
    };
    assert.equal((await expireApprovals(racing, Date.now())).expired, 0);
    assert.deepEqual(await recordOf(uid), newer);
    assert.equal((await notesWithCode(uid, 'verification_expired')).length, 0);
  });

  it('after 30 days the files from before the decision go, and later uploads stay', async () => {
    const uid = 'fn-x3';
    const before = await decidedAccount(uid, ['a.png', 'b.png'], { status: 'resubmit', note: 'Blurred' });
    await upload(uid, 'since.png');
    await upload(`${uid}-other`, 'a.png');
    const early = await dailyUpkeep(db, bucket, before.reviewedAt + 30 * DAY - 1);
    assert.deepEqual([early.expired, early.accounts, early.files], [0, 0, 0]);
    assert.deepEqual(await stored(uid), ['a.png', 'b.png', 'since.png']);
    // The decision's retention takes only what was there before it.
    await removeOldDocuments(db, bucket, later());
    assert.deepEqual(await stored(uid), ['since.png']);
    assert.deepEqual(await stored(`${uid}-other`), ['a.png']);
    assert.deepEqual(await recordOf(uid), { ...before, documents: [] });
    // What nobody sent goes 30 days after its upload, with or without a record.
    await dailyUpkeep(db, bucket, later());
    assert.deepEqual(await stored(uid), []);
    assert.deepEqual(await stored(`${uid}-other`), []);
  });

  it('identity files over the upload rate are deleted by the upload trigger', async () => {
    const uid = 'fn-x8';
    await db.doc(`rateLimits/${uid}`).set({ counters: { document_hour: { start: Date.now(), count: 19 } } });
    await upload(uid, 'last-allowed.png');
    await until(async () => (await db.doc(`rateLimits/${uid}`).get()).get('counters').document_hour.count === 20,
      'counted');
    await upload(uid, 'one-too-many.png');
    await until(async () => (await stored(uid)).length === 1, 'the excess removed');
    assert.deepEqual(await stored(uid), ['last-allowed.png']);
    assert.equal((await db.doc(`rateLimits/${uid}`).get()).get('blockedUntil'), undefined);
  });

  it('a pending submission keeps the files it names, however old, and no decision removes any', async () => {
    const uid = 'fn-x4';
    await decidedAccount(uid, ['old.png'], { status: 'rejected', note: 'No' });
    await upload(uid, 'new.png');
    await db.doc(`verifications/${uid}`).set(pending(uid, ['new.png']));
    await removeOldDocuments(db, bucket, later());
    assert.equal(await removeDocuments(db, bucket, uid, later()), 0);
    assert.deepEqual(await stored(uid), ['new.png', 'old.png']);
    // The file the new submission left out is nobody's any more.
    await dailyUpkeep(db, bucket, later());
    assert.deepEqual(await stored(uid), ['new.png']);
    assert.equal((await recordOf(uid)).documents.length, 1);
  });

  it('a submission stored after the job found the record stops the removal', async () => {
    const uid = 'fn-x5';
    await decidedAccount(uid, ['old.png'], { status: 'resubmit', note: 'No' });
    const next = pending(uid, ['old.png', 'new.png']);
    const racing = Object.create(db);
    racing.collection = (name) => db.collection(name);
    racing.doc = (p) => db.doc(p);
    racing.runTransaction = async (body) => {
      await upload(uid, 'new.png');
      await db.doc(`verifications/${uid}`).set(next);
      return db.runTransaction(body);
    };
    assert.equal(await removeDocuments(racing, bucket, uid, later()), 0);
    assert.deepEqual(await stored(uid), ['new.png', 'old.png']);
    assert.deepEqual(await recordOf(uid), next);
  });

  it('a submission arriving while files are deleted waits, keeps its files and is not overwritten', async () => {
    const uid = 'fn-x6';
    await decidedAccount(uid, ['a.png', 'b.png'], { status: 'rejected', note: 'No' });
    const next = pending(uid, ['new-1.png', 'new-2.png']);
    let sent;
    let sentBeforeDeletions = false;
    const during = interrupting(async () => {
      await upload(uid, 'new-1.png', 'new-2.png');
      let done = false;
      sent = db.doc(`verifications/${uid}`).set(next).then(() => (done = true));
      // Time to be stored, were the record not held by the job's transaction.
      await pause(1500);
      sentBeforeDeletions = done;
    });
    assert.equal(await removeDocuments(db, during, uid, later()), 2);
    await sent;
    assert.equal(sentBeforeDeletions, false, 'the record was held while its files were deleted');
    assert.deepEqual(await stored(uid), ['new-1.png', 'new-2.png']);
    assert.deepEqual(await recordOf(uid), next);
    await dailyUpkeep(db, bucket, later() + 100 * DAY);
    assert.deepEqual(await stored(uid), ['new-1.png', 'new-2.png']);
  });

  // What keeps a file stored again under the same name: a deletion that names the generation seen.
  // The Storage emulator deletes whatever is there regardless, so only the request is checked here;
  // functions/test/verification.test.js covers the effect.
  it('each file is deleted by the generation it had when listed', async () => {
    const uid = 'fn-x7';
    await decidedAccount(uid, ['a.png', 'b.png']);
    const [files] = await bucket.getFiles({ prefix: folder(uid) });
    const asked = [];
    const watching = {
      getFiles: (query) => bucket.getFiles(query),
      file: (name, options) => {
        asked.push([name, options?.generation]);
        return bucket.file(name, options);
      },
    };
    assert.equal(await removeDocuments(db, watching, uid, later()), 2);
    assert.deepEqual(asked.sort(), files.map((f) => [f.name, f.metadata.generation]).sort());
    assert.ok(asked.every(([, generation]) => generation));
  });
});

describe('reused phone numbers and documents (S4)', () => {
  const { removeDocuments } = requireFromFunctions('./lib/verification');
  const { backfillIdentity, phoneKey } = requireFromFunctions('./lib/identity');
  const DAY = 24 * 60 * 60 * 1000;
  const folder = (uid) => `verification_docs/${uid}/`;
  const upload = (uid, name, content) =>
    bucket.file(folder(uid) + name).save(Buffer.from(content), { contentType: 'image/png', resumable: false });
  const submission = (uid, names) => ({
    role: 'student', status: 'pending', fullName: 'Ida', documents: names.map((n) => folder(uid) + n),
    note: '', submittedAt: Date.now(), reviewedAt: 0, reviewedBy: '',
  });
  /** A profile and a submission of `files` ({ name: content }), uploaded first, as the apps do. */
  const submit = async (uid, phone, files = {}) => {
    await db.doc(`users/${uid}`).set({ name: 'Ida', role: 'student', phone, pushEnabled: true, favorites: [] });
    for (const [name, content] of Object.entries(files)) await upload(uid, name, content);
    await db.doc(`verifications/${uid}`).set(submission(uid, Object.keys(files)));
  };
  const flagsOf = async (uid) => (await db.doc(`verificationFlags/${uid}`).get()).data();
  const keysOf = async (uid) =>
    (await db.collection('identityKeys').where('accounts', 'array-contains', uid).get()).docs.map((d) => d.id).sort();
  const both = (samePhone = [], sameDocument = []) => ({ samePhone, sameDocument });
  const written = (flags) => (flags ? JSON.stringify(both(flags.samePhone, flags.sameDocument)) : 'none');
  /** Waits until the warnings of `uid` are `expected`; undefined for none. */
  const flagged = (uid, expected) =>
    until(async () => written(await flagsOf(uid)) === written(expected), `${written(expected)} for ${uid}`);

  it('submissions sharing a number and a file are flagged on both sides', async () => {
    await submit('fn-i1', '010 5555 0001', { 'id.png': 'the same picture' });
    await until(async () => (await keysOf('fn-i1')).length === 2, 'keys of fn-i1');
    assert.equal(await flagsOf('fn-i1'), undefined);
    await submit('fn-i2', '+20 10 5555 0001', { 'enrolment.png': 'the same picture', 'other.png': 'only fn-i2' });
    await flagged('fn-i1', both(['fn-i2'], ['fn-i2']));
    await flagged('fn-i2', both(['fn-i1'], ['fn-i1']));
    await submit('fn-i3', '01055550003', { 'id.png': 'only fn-i3' });
    await until(async () => (await keysOf('fn-i3')).length === 2, 'keys of fn-i3');
    assert.equal(await flagsOf('fn-i3'), undefined);
    for (const key of await keysOf('fn-i1')) {
      assert.match(key, /^(phone_[0-9a-f]{64}|document_[0-9a-f]{32})$/);
      assert.deepEqual(Object.keys((await db.doc(`identityKeys/${key}`).get()).data()), ['accounts']);
    }
  });

  it('a changed phone number moves the key and the warnings of both sides', async () => {
    await submit('fn-i4', '01055550004');
    await submit('fn-i5', '01055550004');
    await flagged('fn-i4', both(['fn-i5']));
    await flagged('fn-i5', both(['fn-i4']));
    await db.doc('users/fn-i5').update({ phone: '01055550005' });
    await flagged('fn-i4', undefined);
    await flagged('fn-i5', undefined);
    assert.deepEqual(await keysOf('fn-i5'), [phoneKey('01055550005')]);
    await db.doc('users/fn-i4').update({ phone: '0020 10 5555 0005' });
    await flagged('fn-i4', both(['fn-i5']));
    await flagged('fn-i5', both(['fn-i4']));
    assert.equal((await db.doc(`identityKeys/${phoneKey('01055550004')}`).get()).exists, false);
  });

  it('an account without a verification record gets no key, whatever its phone', async () => {
    await db.doc('users/fn-i6').set({ name: 'No', role: 'student', phone: '01055550006', favorites: [] });
    await submit('fn-i7', '01055550006');
    await until(async () => (await keysOf('fn-i7')).length === 1, 'key of fn-i7');
    await db.doc('users/fn-i6').update({ phone: '010-5555-0006' });
    // Given the function time to act.
    await new Promise((r) => setTimeout(r, 3000));
    assert.deepEqual(await keysOf('fn-i6'), []);
    assert.equal(await flagsOf('fn-i7'), undefined);
  });

  it('a file uploaded after its record was sent is still noticed', async () => {
    await submit('fn-i8', '', { 'id.png': 'sent late' });
    await until(async () => (await keysOf('fn-i8')).length === 1, 'key of fn-i8');
    await db.doc('users/fn-i9').set({ name: 'Late', role: 'student', phone: '', favorites: [] });
    await db.doc('verifications/fn-i9').set(submission('fn-i9', ['late.png']));
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal(await flagsOf('fn-i8'), undefined);
    await upload('fn-i9', 'late.png', 'sent late');
    await flagged('fn-i8', both([], ['fn-i9']));
    await flagged('fn-i9', both([], ['fn-i8']));
  });

  it('a file sent again after the first was deleted by the daily job is still noticed', async () => {
    await submit('fn-i10', '', { 'id.png': 'kept as a key' });
    await until(async () => (await keysOf('fn-i10')).length === 1, 'key of fn-i10');
    await db.doc('verifications/fn-i10').update({ status: 'rejected', note: 'No', reviewedAt: Date.now() });
    assert.equal(await removeDocuments(db, bucket, 'fn-i10', Date.now() + 31 * DAY), 1);
    assert.equal((await bucket.file(`${folder('fn-i10')}id.png`).exists())[0], false);
    await submit('fn-i11', '', { 'copy.png': 'kept as a key' });
    await flagged('fn-i11', both([], ['fn-i10']));
    await flagged('fn-i10', both([], ['fn-i11']));
  });

  it('a deleted account leaves every key and warning', async () => {
    const uid = 'fn-i12';
    await getAuth(app).createUser({ uid, email: 'fn-i12@example.test', password: 'gone-password-1' });
    await submit(uid, '01055550012', { 'id.png': 'shared by the deleted one', 'own.png': 'only its own' });
    await submit('fn-i13', '01055550012', { 'id.png': 'shared by the deleted one' });
    await flagged(uid, both(['fn-i13'], ['fn-i13']));
    await flagged('fn-i13', both([uid], [uid]));
    const keys = await keysOf(uid);
    assert.equal(keys.length, 3);
    await getAuth(app).deleteUser(uid);
    await until(async () => (await keysOf(uid)).length === 0, 'keys left');
    await flagged('fn-i13', undefined);
    await flagged(uid, undefined);
    // The key only it held is gone; the others stay with the other account.
    await until(absent(`verifications/${uid}`), 'erasure done');
    const left = await Promise.all(keys.map(async (k) => (await db.doc(`identityKeys/${k}`).get()).data()));
    assert.deepEqual(left.filter(Boolean), [{ accounts: ['fn-i13'] }, { accounts: ['fn-i13'] }]);
  });

  it('the backfill records what is missing for stored records, after a report that writes nothing', async () => {
    await submit('fn-i14', '01055550014', { 'id.png': 'from before' });
    await submit('fn-i15', '01055550014', { 'id.png': 'from before' });
    await flagged('fn-i14', both(['fn-i15'], ['fn-i15']));
    await flagged('fn-i15', both(['fn-i14'], ['fn-i14']));
    // As if the records had been stored before fingerprints were kept. The functions for the writes
    // above (profiles and uploads too) are given time to end first: one that came late would give the
    // keys back.
    await new Promise((r) => setTimeout(r, 8000));
    const keys = await keysOf('fn-i14');
    await Promise.all([
      ...keys.map((k) => db.doc(`identityKeys/${k}`).delete()),
      db.doc('verificationFlags/fn-i14').delete(),
      db.doc('verificationFlags/fn-i15').delete(),
    ]);

    // The script itself, which only reports without --apply.
    const script = resolve(here, '..', 'functions', 'scripts', 'backfill-visibility.js');
    const output = execFileSync(
      process.execPath,
      [script, '--project', 'demo-unistay', '--bucket', bucket.name],
      { encoding: 'utf8' },
    );
    assert.match(output, /Fingerprints, would record: \{\s*records: \d+,\s*added: [1-9]\d*,\s*flagged: [1-9]\d*\s*\}/);
    assert.match(output, /Dry run: nothing written\./);
    assert.deepEqual(await keysOf('fn-i14'), []);

    // Both accounts lost both keys: four are given back, at least.
    const report = await backfillIdentity(db, bucket);
    assert.ok(report.added >= 4, JSON.stringify(report));
    assert.deepEqual(await keysOf('fn-i14'), keys);
    assert.deepEqual(await flagsOf('fn-i14'), both(['fn-i15'], ['fn-i15']));
    assert.deepEqual(await flagsOf('fn-i15'), both(['fn-i14'], ['fn-i14']));
    assert.equal((await backfillIdentity(db, bucket)).added, 0);
  });
});

// ---- A new conversation about a hidden listing; account deletion by deleting the login alone ----

describe('new conversations about a hidden listing', () => {
  const chat = (id, student, text) => db.doc(`messages/${id}`).set({
    threadId: `fn-hm__fn-hm-l__${student}`, propertyId: 'fn-hm', propertyTitle: 'Hidden Rooms', senderId: student,
    senderName: 'Hala', receiverId: 'fn-hm-l', receiverName: 'Owner', participants: [student, 'fn-hm-l'], text,
    createdAt: Date.now(), read: false,
  });

  before(async () => {
    await db.doc('users/fn-hm-l').set({ name: 'Owner', role: 'landlord', pushEnabled: true, favorites: [] });
    for (const uid of ['fn-hm-new', 'fn-hm-old']) {
      await db.doc(`users/${uid}`).set({ name: 'Hala', role: 'student', pushEnabled: true, favorites: [] });
    }
    // The owner is suspended, so the functions keep the listing hidden.
    await db.doc('suspensions/fn-hm-l').set({ reason: 'r', adminId: 'a', createdAt: Date.now() });
    await db.doc('contacts/fn-hm-l__fn-hm-old').set({
      landlordId: 'fn-hm-l', studentId: 'fn-hm-old', landlordName: 'Owner', studentName: 'Hala', createdAt: Date.now(),
    });
    await db.doc('properties/fn-hm').set(listingFixture('fn-hm-l', { title: 'Hidden Rooms' }));
    await until(async () => (await db.doc('properties/fn-hm').get()).get('hidden') === true, 'listing hidden');
  });

  it('the message of a student without earlier contact is removed, and the student is told', async () => {
    await chat('fn-hm-1', 'fn-hm-new', 'is it free?');
    await until(absent('messages/fn-hm-1'), 'message removed');
    const [note] = await until(async () => {
      const notes = await notesWithCode('fn-hm-new', 'message_refused');
      return notes.length ? notes : null;
    }, 'sender told');
    assert.deepEqual(note.args, { property: 'Hidden Rooms' });
    assert.equal(note.type, 'message');
    assert.equal((await docOf('contacts/fn-hm-l__fn-hm-new')).exists, false);

    // A second try is refused the same way.
    await chat('fn-hm-2', 'fn-hm-new', 'hello?');
    await until(absent('messages/fn-hm-2'), 'second message removed');
    assert.equal((await docOf('contacts/fn-hm-l__fn-hm-new')).exists, false);
    // Nothing of it stays in either side's conversation list.
    await until(absent('conversations/fn-hm__fn-hm-l__fn-hm-new'), 'no conversation record');
  });

  it('an existing conversation continues', async () => {
    await chat('fn-hm-3', 'fn-hm-old', 'still coming tomorrow');
    await new Promise((r) => setTimeout(r, 5000));
    assert.equal((await docOf('messages/fn-hm-3')).exists, true);
    assert.deepEqual(await notesWithCode('fn-hm-old', 'message_refused'), []);
    assert.equal((await docOf('conversations/fn-hm__fn-hm-l__fn-hm-old')).get('lastText'), 'still coming tomorrow');
  });
});

describe('account deletion by deleting the login alone', () => {
  // The client SDK, as an app uses it: nothing but the login is deleted from this side.
  const requireHere = createRequire(import.meta.url);
  const { initializeApp: clientApp, deleteApp: closeApp } = requireHere('firebase/app');
  const client = requireHere('firebase/auth');
  const host = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';

  it('the server removes and cancels everything, tells the other party, and the address can sign up again', async () => {
    const web = clientApp({ apiKey: 'fake', projectId: 'demo-unistay' }, 'deleting-client');
    const auth = client.getAuth(web);
    client.connectAuthEmulator(auth, `http://${host}`, { disableWarnings: true });
    const email = 'fn-login@example.test';
    const { user } = await client.createUserWithEmailAndPassword(auth, email, 'login-password-1');
    const uid = user.uid;
    try {
      await db.doc('users/fn-login-l').set({ name: 'Peer', role: 'landlord', pushEnabled: true, favorites: [] });
      await db.doc('properties/fn-login-saved').set(listingFixture('fn-login-l', { title: 'Saved Flat', favoritesCount: 1 }));
      await db.doc(`properties/fn-login-saved/favoritedBy/${uid}`).set({});
      // A profile without a role record: the server writes it, so that the role stays fixed.
      await db.doc(`users/${uid}`).set({ name: 'Leaver', role: 'student', pushEnabled: true, favorites: ['fn-login-saved'] });
      await db.doc(`users/${uid}/devices/token-1`).set({ token: 'token-1', updatedAt: 1, authTime: 1 });
      await db.doc(`users/${uid}/blocked/someone`).set({ name: 'Someone', createdAt: 1 });
      await db.doc(`users/${uid}/notifications/old`).set({ title: 't', body: 'b', read: false, createdAt: 1 });
      await db.doc('bookings/fn-login-b').set(bookingFixture({
        propertyId: 'fn-login-saved', propertyTitle: 'Saved Flat', landlordId: 'fn-login-l', studentId: uid,
        studentName: 'Leaver',
      }));
      // The booking's own notices are written first, so that none arrives after the deletion.
      await until(async () => (await notesWithCode('fn-login-l', 'new_visit_request')).length === 1, 'request noticed');

      await client.deleteUser(auth.currentUser);
      assert.equal(auth.currentUser, null);

      await until(absent(`users/${uid}`), 'profile removed');
      const [told] = await until(async () => {
        const notes = await notesWithCode('fn-login-l', 'booking_status');
        return notes.length ? notes : null;
      }, 'other party told');
      assert.deepEqual(told.args, { property: 'Saved Flat', status: 'Cancelled', date: FUTURE, time: '10:00' });
      assert.equal(told.bookingId, 'fn-login-b');
      await until(async () => (await docOf('bookings/fn-login-b')).get('status') === 'Cancelled', 'booking cancelled');
      for (const sub of ['devices', 'blocked', 'notifications']) {
        await until(async () => (await countOf(`users/${uid}/${sub}`)) === 0, `${sub} removed`);
      }
      await until(absent(`properties/fn-login-saved/favoritedBy/${uid}`), 'favorite marker removed');
      assert.equal((await docOf('properties/fn-login-saved')).get('favoritesCount'), 0);
      assert.equal((await docOf(`roles/${uid}`)).get('role'), 'student');
      // The notice that named the person is gone; the one about the cancellation stays.
      await new Promise((r) => setTimeout(r, 3000));
      assert.deepEqual(await notesWithCode('fn-login-l', 'new_visit_request'), []);
      assert.equal((await notesWithCode('fn-login-l', 'booking_status')).length, 1);

      // Signing up again with the same address, in the same run.
      const again = await client.createUserWithEmailAndPassword(auth, email, 'login-password-2');
      assert.notEqual(again.user.uid, uid);
    } finally {
      await closeApp(web);
    }
  });
});

// ---- Conversation records ----

describe('conversation records', () => {
  const landlord = 'fn-cv-l';
  const person = (uid, name, role = 'student') =>
    db.doc(`users/${uid}`).set({ name, role, pushEnabled: true, favorites: [] });
  const threadOf = (student, pid = 'fn-cv') => `${pid}__${landlord}__${student}`;
  const recordOf = (student, pid) => db.doc(`conversations/${threadOf(student, pid)}`);
  /** The record once `check` accepts it. */
  const record = (student, check, label, pid) =>
    until(async () => {
      const data = (await recordOf(student, pid).get()).data();
      return data && check(data) ? data : null;
    }, label);
  /** A message between the landlord and `student`, as the rules would store it. */
  const send = (id, student, from, text, createdAt, pid = 'fn-cv') => {
    const to = from === landlord ? student : landlord;
    return db.doc(`messages/${id}`).set({
      threadId: threadOf(student, pid), propertyId: pid, propertyTitle: `Flat ${pid}`, senderId: from,
      senderName: 'Sent Name', receiverId: to, receiverName: 'Received Name', participants: [from, to], text,
      createdAt, read: false,
    });
  };
  const newListing = (pid) => db.doc(`properties/${pid}`).set(listingFixture(landlord, { title: `Flat ${pid}` }));
  const at = Date.now() - 60000;

  before(async () => {
    await person(landlord, 'Cv Landlord', 'landlord');
    await newListing('fn-cv');
  });

  it('follows its messages: sent, marked read and removed', async () => {
    const student = 'fn-cv-s1';
    await person(student, 'Cv Student');
    await send('fn-cv-m1', student, student, 'first', at);
    const made = await record(student, (r) => r.lastText === 'first', 'record');
    assert.deepEqual(made, {
      participants: [landlord, student].sort(),
      names: { [landlord]: 'Cv Landlord', [student]: 'Cv Student' },
      propertyId: 'fn-cv',
      propertyTitle: 'Flat fn-cv',
      listingRemoved: false,
      lastText: 'first',
      lastSenderId: student,
      updatedAt: at,
      unread: { [landlord]: 1, [student]: 0 },
    });

    await send('fn-cv-m2', student, student, 'second', at + 1000);
    await send('fn-cv-m3', student, landlord, 'answer', at + 2000);
    await record(student,
      (r) => r.lastText === 'answer' && r.unread[landlord] === 2 && r.unread[student] === 1, 'three messages');

    // The landlord reads, as the app marks a conversation read.
    const batch = db.batch();
    for (const id of ['fn-cv-m1', 'fn-cv-m2']) batch.update(db.doc(`messages/${id}`), { read: true });
    await batch.commit();
    await record(student, (r) => r.unread[landlord] === 0 && r.unread[student] === 1, 'marked read');

    // An administrator removes the newest message, then the others.
    await db.doc('messages/fn-cv-m3').delete();
    const earlier = await record(student, (r) => r.lastText === 'second', 'earlier preview');
    assert.deepEqual([earlier.lastSenderId, earlier.updatedAt], [student, at + 1000]);
    assert.deepEqual(earlier.unread, { [landlord]: 0, [student]: 0 });
    await db.doc('messages/fn-cv-m1').delete();
    await db.doc('messages/fn-cv-m2').delete();
    await until(async () => !(await recordOf(student).get()).exists, 'record removed');
  });

  it("lists a participant's records newest first", async () => {
    const students = ['fn-cv-q1', 'fn-cv-q2'];
    for (const [i, student] of students.entries()) {
      await person(student, `Query ${i}`);
      await send(`fn-cv-q-m${i}`, student, student, `from ${i}`, at + 10000 + i * 1000);
      await record(student, (r) => r.lastText === `from ${i}`, `record ${i}`);
    }
    const found = await db.collection('conversations')
      .where('participants', 'array-contains', landlord).orderBy('updatedAt', 'desc').limit(2).get();
    assert.deepEqual(found.docs.map((d) => d.id), [threadOf('fn-cv-q2'), threadOf('fn-cv-q1')]);
  });

  it('follows a rename', async () => {
    const student = 'fn-cv-s2';
    await person(student, 'Old Name');
    await send('fn-cv-r1', student, student, 'hello', at);
    await record(student, (r) => r.names[student] === 'Old Name', 'record');
    await db.doc(`users/${student}`).update({ name: 'New Name' });
    const renamed = await record(student, (r) => r.names[student] === 'New Name', 'renamed');
    assert.equal(renamed.names[landlord], 'Cv Landlord');
  });

  it('marks a removed listing, and stays', async () => {
    const student = 'fn-cv-s3';
    await person(student, 'Cv Three');
    await newListing('fn-cv-gone');
    await send('fn-cv-g1', student, student, 'hello', at, 'fn-cv-gone');
    await record(student, (r) => r.listingRemoved === false, 'record', 'fn-cv-gone');
    await db.doc('properties/fn-cv-gone').delete();
    const marked = await record(student, (r) => r.listingRemoved === true, 'marked', 'fn-cv-gone');
    assert.equal(marked.propertyTitle, 'Flat fn-cv-gone');
    assert.equal(marked.lastText, 'hello');
  });

  it('blanks the name of a deleted account, and keeps the conversation', async () => {
    const student = 'fn-cv-s4';
    await getAuth(app).createUser({ uid: student, email: 'fn-cv-s4@example.test', password: 'gone-password-1' });
    await person(student, 'Leaving Soon');
    await send('fn-cv-d1', student, student, 'bye', at);
    await record(student, (r) => r.names[student] === 'Leaving Soon', 'record');
    await getAuth(app).deleteUser(student);
    const left = await record(student, (r) => r.names[student] === '', 'name blanked');
    assert.equal(left.names[landlord], 'Cv Landlord');
    assert.equal(left.lastText, 'bye');
    await until(async () => (await docOf('messages/fn-cv-d1')).get('senderName') === '', 'message anonymised');
    // The runs for the anonymised message do not bring the name back.
    await new Promise((r) => setTimeout(r, 3000));
    assert.equal((await recordOf(student).get()).get('names')[student], '');
  });

  it('the backfill writes the missing records of stored messages, after a report that writes nothing', async () => {
    const student = 'fn-cv-s5';
    await person(student, 'Cv Five');
    await send('fn-cv-b1', student, student, 'from before', at);
    await record(student, (r) => r.lastText === 'from before', 'record');
    // As if the message had been stored before records were kept. The functions are given time to end.
    await new Promise((r) => setTimeout(r, 4000));
    await recordOf(student).delete();

    const script = resolve(here, '..', 'functions', 'scripts', 'backfill-conversations.js');
    const run = (...args) =>
      execFileSync(process.execPath, [script, '--project', 'demo-unistay', ...args], { encoding: 'utf8' });
    const report = run();
    assert.match(report, /Dry run: nothing written\./);
    assert.match(report, /created: [1-9]/);
    assert.equal((await recordOf(student).get()).exists, false);

    assert.match(run('--apply'), /Applied\./);
    const written = (await recordOf(student).get()).data();
    assert.equal(written.lastText, 'from before');
    assert.deepEqual(written.unread, { [landlord]: 1, [student]: 0 });
  });
});

// ---- The assistant's walking times ----

describe('the assistant reads walking times', () => {
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
  const msa = 'MSA University, October';

  it('finds a listing of another university by its position, and says which campus the distance is from', async () => {
    const email = 'fn-walk@example.test';
    await getAuth(app).createUser({ uid: 'fn-walk', email, password: 'walk-password-1' });
    await db.doc('properties/fn-walk-near').set(listingFixture('fn-walk-l', {
      university: '6th of October University', distanceKm: 2.3, lat: 29.9593, lng: 30.9582,
    }));
    const signIn = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: 'walk-password-1', returnSecureToken: true }),
    });
    const { idToken } = await signIn.json();
    const response = await fetch('http://127.0.0.1:15101/demo-unistay/us-central1/assistantChat', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${idToken}` },
      body: JSON.stringify({ data: { message: '10 minutes walk from MSA', language: 'en' } }),
    });
    const { result } = await response.json();
    const found = result.listings.find((l) => l.id === 'fn-walk-near');
    assert.deepEqual([found?.distanceKm, found?.distanceFrom], [0.3, msa]);
  });
});

// ---- Trust and tools (F5) ----

describe('trust and tools (F5)', () => {
  const owner = 'fn-t-owner';
  const student = 'fn-t-student';

  before(async () => {
    await db.doc(`users/${owner}`).set({ name: 'Owner', role: 'landlord', pushEnabled: true, favorites: [] });
    await db.doc(`roles/${owner}`).set({ role: 'landlord' });
    await db.doc(`users/${student}`).set({ name: 'Taha', role: 'student', pushEnabled: true, favorites: [] });
    await db.doc(`roles/${student}`).set({ role: 'student' });
    await db.doc('properties/fn-t1').set(listingFixture(owner));
  });

  const badge = async (value) => until(
    async () => (await db.doc('properties/fn-t1').get()).get('landlordVerified') === value, `badge ${value}`);

  it('the verified badge follows the approval and its end', async () => {
    const record = (status) => ({
      role: 'landlord', status, fullName: 'Owner', documents: [], note: 'n', submittedAt: Date.now(),
      reviewedAt: Date.now(), reviewedBy: 'fn-admin',
    });
    await db.doc(`verifications/${owner}`).set(record('approved'));
    await badge(true);
    // A listing made after the approval carries it too.
    await db.doc('properties/fn-t2').set(listingFixture(owner));
    await until(async () => (await db.doc('properties/fn-t2').get()).get('landlordVerified') === true, 'new badge');
    await db.doc(`verifications/${owner}`).set(record('expired'));
    await badge(false);
    await db.doc(`verifications/${owner}`).set(record('approved'));
    await badge(true);
    await db.doc(`suspensions/${owner}`).set({ reason: 'r', adminId: 'a', createdAt: Date.now() });
    await badge(false);
    await db.doc(`suspensions/${owner}`).delete();
    await badge(true);
  });

  it('answers to messages and requests make the reply time, shown from five on', async () => {
    const thread = `fn-t1__${owner}__${student}`;
    const message = (id, from, to) => db.doc(`messages/${id}`).set({
      threadId: thread, propertyId: 'fn-t1', propertyTitle: 'Test Flat', senderId: from, senderName: 'A',
      receiverId: to, receiverName: 'B', participants: [from, to], text: 'Hello', createdAt: Date.now(), read: false,
    });
    const samples = async () =>
      Object.keys((await db.doc(`replyTimes/${owner}/samples/recent`).get()).get('list') ?? {}).length;
    await message('fn-t-m1', student, owner);
    await message('fn-t-m2', owner, student);
    await until(async () => (await samples()) === 1, 'the answer to a message');
    assert.equal((await db.doc(`replyTimes/${owner}`).get()).exists, false);
    for (let i = 1; i <= 4; i++) {
      const ref = db.doc(`bookings/fn-t-b${i}`);
      await ref.set(bookingFixture({
        propertyId: 'fn-t1', landlordId: owner, studentId: student, timeSlot: `1${i}:00`,
      }));
      await ref.update({ status: 'Rejected', updatedBy: owner });
    }
    await until(async () => (await db.doc(`replyTimes/${owner}`).get()).get('count') === 5, 'the figure');
    assert.ok((await db.doc(`replyTimes/${owner}`).get()).get('minutes') >= 1);
  });

  it('a deleted account takes its reply times, and the notes copied into reports on its requests', async () => {
    const leaving = 'fn-t-leaving';
    await getAuth(app).createUser({ uid: leaving, email: `${leaving}@example.test`, password: 'gone-password-1' });
    await db.doc(`users/${leaving}`).set({ name: 'Lina', role: 'student', pushEnabled: true, favorites: [] });
    await db.doc(`bookingReports/fn-t-b9__${owner}`).set({
      bookingId: 'fn-t-b9', propertyId: 'fn-t1', propertyTitle: 'Test Flat', studentId: leaving, landlordId: owner,
      reporterId: owner, text: 'My notes', reason: 'Spam or scam', status: 'open', createdAt: Date.now(),
    });
    await db.doc(`replyTimes/${leaving}`).set({ minutes: 5, count: 5 });
    await db.doc(`replyTimes/${leaving}/samples/x`).set({ minutes: 5, at: Date.now() });
    await db.doc(`listingRequesters/fn-t1__${leaving}`).set({ propertyId: 'fn-t1', studentId: leaving });
    await getAuth(app).deleteUser(leaving);
    await until(absent(`replyTimes/${leaving}`), 'figure gone');
    await until(absent(`replyTimes/${leaving}/samples/x`), 'waits gone');
    await until(absent(`listingRequesters/fn-t1__${leaving}`), 'counted request gone');
    await until(absent(`users/${leaving}`), 'profile gone');
    // The report keeps the copy of the notes: it is the evidence.
    const report = await db.doc(`bookingReports/fn-t-b9__${owner}`).get();
    assert.deepEqual([report.get('text'), report.get('reason')], ['My notes', 'Spam or scam']);
  });
});


// ---- The email verification code (F11) ----

describe('email verification codes', () => {
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';

  /** A new unverified account; resolves to its ID token. */
  async function account(uid) {
    const email = `${uid}@example.test`;
    await getAuth(app).createUser({ uid, email, password: 'code-password-1' });
    const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: 'code-password-1', returnSecureToken: true }),
    });
    return (await response.json()).idToken;
  }

  /** Calls a callable as an app does; resolves to its result, or { error: status }. */
  async function call(name, token, data) {
    const response = await fetch(`http://127.0.0.1:15101/demo-unistay/us-central1/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: JSON.stringify({ data }),
    });
    const body = await response.json();
    return body.error ? { error: body.error.status } : body.result;
  }

  const send = (token, data = { fresh: true }) => call('sendEmailCode', token, data);
  const confirm = (token, code) => call('confirmEmailCode', token, { code });
  const other = (code, by = 1) => String((Number(code) + by) % 1000000).padStart(6, '0');
  const verified = async (uid) => (await getAuth(app).getUser(uid)).emailVerified;
  const recordOf = (uid) => db.doc(`emailCodes/${uid}`);

  it('refuses a caller who is not signed in', async () => {
    assert.deepEqual(await send(null), { error: 'UNAUTHENTICATED' });
    assert.deepEqual(await confirm(null, '123456'), { error: 'UNAUTHENTICATED' });
  });

  it('verifies the account with the code, once, keeping it signed in', async () => {
    const uid = 'fn-code-ok';
    const token = await account(uid);
    const sent = await send(token, { language: 'ar', email: 'someone-else@example.test' });
    assert.equal(sent.status, 'sent');
    assert.match(sent.testCode, /^\d{6}$/);
    const record = (await recordOf(uid).get()).data();
    assert.equal(record.email, `${uid}@example.test`);
    assert.ok(!JSON.stringify(record).includes(`"${sent.testCode}"`));
    assert.equal(await verified(uid), false);

    const before = (await getAuth(app).getUser(uid)).tokensValidAfterTime;
    assert.deepEqual(await confirm(token, sent.testCode), { status: 'verified' });
    assert.equal(await verified(uid), true);
    assert.equal((await recordOf(uid).get()).exists, false);
    // Marking it signs nobody out.
    assert.equal((await getAuth(app).getUser(uid)).tokensValidAfterTime, before);
    assert.deepEqual(await confirm(token, sent.testCode), { status: 'verified' });
    assert.deepEqual(await send(token), { status: 'verified' });
  });

  it('sends one code when many are asked for at once', async () => {
    const uid = 'fn-code-many';
    const token = await account(uid);
    const answers = await Promise.all(Array.from({ length: 8 }, () => send(token)));
    // A call that lost the race for the documents may fail altogether; none sends a second code.
    assert.equal(answers.filter((a) => a.status === 'sent').length, 1, JSON.stringify(answers));
    assert.equal((await db.doc(`emailCodeLimits/uid_${uid}`).get()).get('sends').length, 1);
  });

  it('counts guesses made at once, and kills the code after five wrong ones', async () => {
    const uid = 'fn-code-guess';
    const token = await account(uid);
    const { testCode } = await send(token);
    const answers = await Promise.all(Array.from({ length: 12 }, (_, i) => confirm(token, other(testCode, i + 1))));
    const wrong = answers.filter((a) => a.status === 'wrong');
    assert.ok(wrong.length <= 4, JSON.stringify(answers));
    assert.equal(new Set(wrong.map((a) => a.triesLeft)).size, wrong.length, 'each try is counted once');
    // Whatever the race refused is made up one by one.
    for (let i = 0; i < 6; i += 1) await confirm(token, other(testCode, 20 + i));
    assert.deepEqual(await confirm(token, testCode), { status: 'tooMany' });
    assert.equal((await recordOf(uid).get()).get('tries'), 5);
    assert.equal((await recordOf(uid).get()).get('hash'), undefined);
    assert.equal(await verified(uid), false);
  });

  it('refuses a code that has ended, or was sent to an address the account no longer has', async () => {
    const late = await account('fn-code-late');
    const first = await send(late);
    await recordOf('fn-code-late').update({ expiresAt: Date.now() - 1 });
    assert.deepEqual(await confirm(late, first.testCode), { status: 'expired' });

    const moved = await account('fn-code-moved');
    const second = await send(moved);
    await getAuth(app).updateUser('fn-code-moved', { email: 'fn-code-taken@example.test' });
    assert.deepEqual(await confirm(moved, second.testCode), { status: 'expired' });
    assert.equal(await verified('fn-code-moved'), false);
  });

  it('refuses another account\'s code, and anything that is not six digits', async () => {
    const mine = await account('fn-code-mine');
    const theirs = await account('fn-code-theirs');
    const { testCode } = await send(mine);
    assert.deepEqual(await confirm(theirs, testCode), { status: 'expired' });
    for (const code of ['12345', 123456, '12345a', null]) {
      assert.deepEqual(await confirm(mine, code), { error: 'INVALID_ARGUMENT' });
    }
    assert.equal((await recordOf('fn-code-mine').get()).get('tries'), 0);
    assert.equal(await verified('fn-code-theirs'), false);
  });

  it('a deleted account takes its code and its own send limit', async () => {
    const uid = 'fn-code-gone';
    const token = await account(uid);
    await send(token);
    await getAuth(app).deleteUser(uid);
    await until(async () => !(await recordOf(uid).get()).exists, 'code removed');
    await until(async () => !(await db.doc(`emailCodeLimits/uid_${uid}`).get()).exists, 'limit removed');
    // The old token buys nothing.
    assert.deepEqual(await send(token), { error: 'UNAUTHENTICATED' });
  });
});

describe('the shared fridge', () => {
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
  const day = new Date(Date.now() - 10 * 86400000).toISOString().slice(0, 10);

  /** A student who has moved in at fn-fridge; resolves to their ID token. */
  async function resident(uid, name) {
    const email = `${uid}@example.test`;
    await getAuth(app).createUser({ uid, email, password: 'fridge-password-1' });
    await db.doc(`users/${uid}`).set({ name, role: 'student', pushEnabled: true, favorites: [] });
    await db.doc(`bookings/${uid}-stay`).set(bookingFixture({
      propertyId: 'fn-fridge', landlordId: 'fn-fridge-l', studentId: uid, studentName: name, status: 'Accepted',
      kind: 'booking', bedTaken: true, date: day, durationMonths: 9,
    }));
    const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: 'fridge-password-1', returnSecureToken: true }),
    });
    return (await response.json()).idToken;
  }

  async function call(name, token, data) {
    const response = await fetch(`http://127.0.0.1:15101/demo-unistay/us-central1/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
      body: JSON.stringify({ data }),
    });
    const body = await response.json();
    return body.error ? { error: body.error.status } : body.result;
  }

  it('is shared between roommates, and a deleted account takes its items', async () => {
    const first = await resident('fn-fridge-a', 'Sara Adel');
    const second = await resident('fn-fridge-b', 'Omar Hany');
    await call('updateFridge', first, { action: 'add', name: 'Milk', shared: true });
    await call('updateFridge', second, { action: 'add', name: 'Jam', shared: false });
    const { home } = await call('myHome', first, {});
    assert.deepEqual(home.fridge.map((i) => [i.name, i.mine]), [['Jam', false], ['Milk', true]]);
    assert.deepEqual(await call('updateFridge', first, { action: 'remove', id: home.fridge[0].id }),
      { error: 'PERMISSION_DENIED' });

    // The alarm: raised by one, told to the other, closed by a confession.
    const { alarm } = await call('fridgeAlarm', first, { action: 'raise', item: 'Milk' });
    assert.equal(alarm.open, true);
    await until(async () => (await notesWithCode('fn-fridge-b', 'fridge_alarm')).length === 1, 'roommate told');
    const done = await call('fridgeAlarm', second, { action: 'confess', caseId: alarm.id });
    assert.deepEqual([done.alarm.outcome, done.alarm.culpritId], ['confessed', 'fn-fridge-b']);

    // The task board: pinned by one, done by the other, confirmed by the first.
    const pinned = await call('choreBoard', first, { action: 'add', name: 'Dishes', effort: 2 });
    const { id } = pinned.chores.tasks[0];
    await call('choreBoard', second, { action: 'take', id });
    await call('choreBoard', second, { action: 'done', id });
    await until(async () => (await notesWithCode('fn-fridge-a', 'chore_check')).length === 1, 'check asked');
    const checked = await call('choreBoard', first, { action: 'vote', id, ok: true });
    assert.deepEqual(checked.chores.scores[0], { id: 'fn-fridge-b', points: 10 });
    await until(async () => (await notesWithCode('fn-fridge-b', 'chore_done')).length === 1, 'doer told');

    await getAuth(app).deleteUser('fn-fridge-a');
    await until(async () => (await docOf('fridges/fn-fridge')).get('items').length === 1, 'items removed');
    assert.deepEqual((await docOf('fridges/fn-fridge')).get('ownerIds'), ['fn-fridge-b']);
    await until(async () => !(await docOf('fridgeCases/fn-fridge')).exists, 'case removed');
    await until(async () => !(await docOf('choreBoards/fn-fridge')).get('ids').includes('fn-fridge-a'), 'board cleared');
    await until(async () => (await notesWithCode('fn-fridge-b', 'fridge_alarm')).length === 0, 'notice removed');
  });
});
