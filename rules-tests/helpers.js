// Shared fixtures for the security-rules tests. Not a test file (no *.test.js suffix).
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  arrayRemove,
  arrayUnion,
  getDoc,
  doc,
  increment,
  runTransaction,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
// The client writes DateTime.now(): timestamps must be near the emulator clock (the rules allow
// at most an hour in the future), so fixtures use the real time.
export const NOW = Date.now();

function hostPort(value, fallback) {
  const v = value || fallback;
  const i = v.lastIndexOf(':');
  return { host: v.slice(0, i), port: Number(v.slice(i + 1)) };
}

export function makeEnv() {
  const fs = hostPort(process.env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:8080');
  const st = hostPort(process.env.FIREBASE_STORAGE_EMULATOR_HOST, '127.0.0.1:9199');
  return initializeTestEnvironment({
    projectId: 'demo-unistay',
    firestore: {
      rules: readFileSync(resolve(root, 'firestore.rules'), 'utf8'),
      host: fs.host,
      port: fs.port,
    },
    storage: {
      rules: readFileSync(resolve(root, 'storage.rules'), 'utf8'),
      host: st.host,
      port: st.port,
    },
  });
}

// Student uids (s1, s2 ...) sign in with a listed university mail; everyone else with a plain one.
export function isStudentUid(uid) {
  return /^s\d+$/.test(uid);
}

// The verified token every app session has (email_verified true, a university mail for students).
export function authFor(uid) {
  return {
    email: isStudentUid(uid) ? `${uid}@cu.edu.eg` : `${uid}@example.test`,
    email_verified: true,
  };
}

// The client's sign-up: the profile and its roles record in one batch (see AuthRepository).
export function signUpBatch(db, uid, role, over = {}) {
  const batch = writeBatch(db);
  batch.set(doc(db, 'users', uid), profile(uid, role, over));
  batch.set(doc(db, 'roles', uid), { role });
  return batch.commit();
}

// The client's first view of a listing: the view marker and the counter, in one batch.
export function viewBatch(db, uid, pid) {
  const batch = writeBatch(db);
  batch.set(doc(db, 'properties', pid, 'viewedBy', uid), {});
  batch.update(doc(db, 'properties', pid), { views: increment(1) });
  return batch.commit();
}

export function profile(id, role, over = {}) {
  return {
    name: `User ${id}`,
    email: `${id}@example.test`,
    phone: '0100000000',
    role,
    university: 'Cairo University',
    budget: 6000,
    preferredGender: 'Any',
    preferredType: 'Any',
    avatarUrl: null,
    favorites: [],
    recentSearches: [],
    recentlyViewed: [],
    pushEnabled: true,
    ...over,
  };
}

// A listing that passes validListing with all counters at zero (what a landlord may create).
export function listing(landlordId, over = {}) {
  return {
    title: 'Nile View Flat',
    address: '12 Tahrir St, Dokki',
    area: 'Dokki',
    university: 'Cairo University, Giza',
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
    description: 'Bright flat near the metro.',
    rules: ['No smoking'],
    amenities: ['WiFi'],
    photos: [],
    videoUrl: null,
    // 0.8 km north of the campus: the rules check the distance against these.
    lat: 30.0349,
    lng: 31.2101,
    keywords: ['nile', 'view', 'flat'],
    landlordId,
    landlordName: 'Landlord',
    // The number itself is in private/contact: the rules refuse one here.
    landlordPhone: '',
    landlordAvatarUrl: null,
    nearbyServices: [],
    createdAt: NOW,
    ...over,
  };
}

// Baseline data: an admin, two landlords, two students, two listings. Both students have stayed at
// p1, so they may review it. Written with rules disabled.
export async function seedBaseline(env) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'admins', 'admin1'), { granted: NOW });
    const people = [['admin1', 'student'], ['ll1', 'landlord'], ['ll2', 'landlord'], ['s1', 'student'], ['s2', 'student']];
    for (const [uid, role] of people) {
      await setDoc(doc(db, 'users', uid), profile(uid, role));
      await setDoc(doc(db, 'roles', uid), { role });
    }
    // p1 and p2 predate the propertyIds registry (no registry doc), like listings created before it.
    await setDoc(doc(db, 'properties', 'p1'), listing('ll1'));
    await setDoc(doc(db, 'properties', 'p2'), listing('ll2', { title: 'Garden Studio' }));
    for (const uid of ['s1', 's2']) await setDoc(doc(db, 'stays', `p1__${uid}`), stayDoc(uid));
    await setDoc(doc(db, 'bookings', 'b1'), {
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      propertyPhoto: '',
      propertyRent: 6000,
      studentId: 's1',
      studentName: 'User s1',
      studentPhone: '0100000000',
      landlordId: 'll1',
      kind: 'visit',
      date: dayFromNow(7),
      timeSlot: '10:00 AM',
      durationMonths: 12,
      roomOption: '',
      notes: '',
      status: 'Pending',
      createdAt: NOW,
      studentVerified: true,
      updatedBy: 's1',
    });
  });
}

// Runs fn with the rules-disabled Firestore instance (for arranging extra fixtures).
export async function withDb(env, fn) {
  return env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}

// The client's favorite toggle (core setFavorite): one batch with the user doc, the caller's
// marker under properties/{pid}/favoritedBy/{uid}, and the counter.
export function favoriteBatch(db, uid, pid, favorite) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'users', uid), { favorites: favorite ? arrayUnion(pid) : arrayRemove(pid) });
  const marker = doc(db, 'properties', pid, 'favoritedBy', uid);
  if (favorite) batch.set(marker, {});
  else batch.delete(marker);
  batch.update(doc(db, 'properties', pid), { favoritesCount: increment(favorite ? 1 : -1) });
  return batch.commit();
}

// Six category scores, as the client's ReviewCategories writes them.
export const CATS = { security: 4, cleanliness: 4, electricity: 4, water: 4, landlord: 4, value: 4 };
export const HOUR = 3600000;
export const DAY_MS = 86400000;
// A yyyy-mm-dd date some days from today. The rules refuse active bookings with past dates.
export const dayFromNow = (days) => new Date(NOW + days * DAY_MS).toISOString().slice(0, 10);

// A day as stays hold it (yyyymmdd), `days` from today as the rules count it (two hours ahead of UTC).
export const stayDay = (days = 0) =>
  Number(new Date(Date.now() + 2 * HOUR + days * DAY_MS).toISOString().slice(0, 10).replaceAll('-', ''));

// A stay as the functions write it. By default it began a week ago, so its student may review.
export const stayDoc = (studentId, propertyId = 'p1', fromDay = stayDay(-7)) =>
  ({ propertyId, studentId, landlordId: 'll1', fromDay });

export const putStay = (env, studentId, propertyId = 'p1', fromDay = stayDay(-7)) =>
  withDb(env, (db) => setDoc(doc(db, 'stays', `${propertyId}__${studentId}`), stayDoc(studentId, propertyId, fromDay)));

// A contact as the functions write it: the student has sent the landlord a message or a booking.
export const contactDoc = (landlordId, studentId) => ({
  landlordId, studentId, landlordName: `User ${landlordId}`, studentName: `User ${studentId}`, createdAt: NOW,
});

export const putContact = (env, landlordId, studentId) =>
  withDb(env, (db) => setDoc(doc(db, 'contacts', `${landlordId}__${studentId}`), contactDoc(landlordId, studentId)));

// Client-shaped documents: exactly the keys each domain model's toMap writes.
export function notificationDoc(over = {}) {
  return {
    title: 'New Booking Request',
    body: 'Sam asked for a visit.',
    type: 'booking',
    read: false,
    createdAt: Date.now(),
    senderId: 's1',
    ...over,
  };
}

export function bookingDoc(over = {}) {
  return {
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    // The listing's first photo; the baseline listings have none.
    propertyPhoto: '',
    propertyRent: 6000,
    studentId: 's2',
    studentName: 'User s2',
    studentPhone: '0100000000',
    landlordId: 'll1',
    kind: 'visit',
    date: dayFromNow(8),
    timeSlot: '11:00 AM',
    durationMonths: null,
    roomOption: 'Apartment',
    notes: 'Please call first.',
    status: 'Pending',
    createdAt: Date.now(),
    studentVerified: true,
    updatedBy: 's2',
    ...over,
  };
}

// The id of the caller's review marker, as the app computes it (reviewer_key.dart).
export const reviewerKey = (email) => createHash('sha256').update(email.toLowerCase()).digest('hex');
export const markerRef = (db, pid, email) => doc(db, 'properties', pid, 'reviewers', reviewerKey(email));

// Adds the marker the client writes with a review to a batch or transaction.
export function addMarker(writer, db, uid, pid = 'p1', email = authFor(uid).email) {
  writer.set(markerRef(db, pid, email), { uid });
}

export function reviewDoc(over = {}) {
  return {
    propertyId: 'p1',
    userId: 's1',
    userName: 'User s1',
    userAvatarUrl: null,
    rating: 4,
    categories: CATS,
    comment: 'Nice place.',
    createdAt: Date.now(),
    verifiedStudent: true,
    ...over,
  };
}

export function messageDoc(over = {}) {
  return {
    threadId: 'p1__s1__ll1',
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    senderId: 's1',
    senderName: 'User s1',
    receiverId: 'll1',
    receiverName: 'User ll1',
    participants: ['s1', 'll1'],
    text: 'Is it still available?',
    createdAt: Date.now(),
    read: false,
    ...over,
  };
}

export function reportDoc(over = {}) {
  return {
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    landlordId: 'll1',
    reporterId: 's1',
    reason: 'Photos do not match the flat',
    status: 'open',
    createdAt: Date.now(),
    ...over,
  };
}

// The client's new-listing save (core save / seed): one batch with the listing and its registry doc.
export function newListing(db, pid, data) {
  const batch = writeBatch(db);
  batch.set(doc(db, 'properties', pid), data);
  batch.set(doc(db, 'propertyIds', pid), { landlordId: data.landlordId });
  return batch.commit();
}

// The client's review add: a transaction that bumps the listing and writes the review at the
// deterministic id, with the running average computed on the client (unrounded).
export function addReviewTx(db, uid, pid, stars, comment = 'Good place.') {
  return runTransaction(db, async (tx) => {
    const ref = doc(db, 'properties', pid);
    const snap = await tx.get(ref);
    const p = snap.data();
    const n = p.reviewCount;
    tx.update(ref, { rating: (p.rating * n + stars) / (n + 1), reviewCount: n + 1 });
    tx.set(doc(db, 'reviews', `${pid}__${uid}`), {
      propertyId: pid,
      userId: uid,
      userName: `User ${uid}`,
      userAvatarUrl: null,
      rating: stars,
      categories: { security: stars, cleanliness: stars, electricity: stars, water: stars, landlord: stars, value: stars },
      comment,
      createdAt: NOW,
      verifiedStudent: isStudentUid(uid),
    });
    addMarker(tx, db, uid, pid);
  });
}

// The app's listing delete (firestore_repositories.dart, delete): the listing, and its registry doc
// when the listing predates the registry, in one batch. The owner's or an admin's session.
export async function deleteListing(db, pid) {
  const registry = doc(db, 'propertyIds', pid);
  const landlordId = (await getDoc(doc(db, 'properties', pid))).get('landlordId');
  const batch = writeBatch(db);
  batch.delete(doc(db, 'properties', pid));
  if (!(await getDoc(registry)).exists()) batch.set(registry, { landlordId });
  return batch.commit();
}
