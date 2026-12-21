// Hardening rules: timestamps, field limits, booking edits, notification titles, favorite markers
// and the listing registry. Each block has the abuse case the rule blocks and, where the rule
// is one a client legitimately hits, the allowed case too. The client-shaped happy paths are in
// client-writes.test.js.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, documentId, getDoc, getDocs, limit, orderBy, query, setDoc, startAfter, updateDoc,
  where, writeBatch,
} from 'firebase/firestore';
import {
  CATS,
  HOUR,
  NOW,
  addMarker,
  authFor,
  bookingDoc,
  dayFromNow,
  favoriteBatch,
  listing,
  makeEnv,
  messageDoc,
  newListing,
  notificationDoc,
  putContact,
  reportDoc,
  reviewDoc,
  seedBaseline,
  signUpBatch,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const DAY = 86400000;

// The client's review write: the review doc and the listing counter, in one batch (p1 starts at 0/0).
function reviewCommit(d, over = {}) {
  const batch = writeBatch(d);
  batch.set(doc(d, 'reviews', 'p1__s1'), reviewDoc(over));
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

describe('timestamps (item 1)', () => {
  it('notifications: clients cannot write inbox entries at any clock value (the functions stamp createdAt)', async () => {
    await assertFails(
      setDoc(doc(db('s1'), 'users', 's1', 'notifications', 'ok1'), notificationDoc({ senderId: 's1', title: 'Saved', createdAt: Date.now() + 30 * 60 * 1000 })),
    );
    await assertFails(
      setDoc(doc(db('s1'), 'users', 's1', 'notifications', 'future'), notificationDoc({ createdAt: Date.now() + 2 * HOUR })),
    );
    await assertFails(setDoc(doc(db('s1'), 'users', 's1', 'notifications', 'zero'), notificationDoc({ createdAt: 0 })));
  });

  it('bookings, reviews, messages and reports: a future createdAt is refused', async () => {
    const later = Date.now() + 2 * HOUR;
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc({ createdAt: later })));
    await assertFails(reviewCommit(db('s1'), { createdAt: later }));
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm1'), messageDoc({ createdAt: later })));
    await assertFails(setDoc(doc(db('s1'), 'reports', 'p1__s1'), reportDoc({ createdAt: later })));
  });

  it('listings: a backdated createdAt is fine (sample data), a future one is refused', async () => {
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1', { createdAt: NOW - 30 * DAY })));
    await assertFails(newListing(db('ll1'), 'p4', listing('ll1', { createdAt: Date.now() + 2 * HOUR })));
  });
});

describe('field allow-lists and sizes (item 3)', () => {
  it('messages: unknown keys, forged sender name, oversized names and title, and a slash in propertyId are refused', async () => {
    const send = (over) => setDoc(doc(db('s1'), 'messages', 'm1'), messageDoc(over));
    await assertFails(send({ isAdmin: true }));
    await assertFails(send({ senderName: 'Admin' }));
    await assertFails(send({ receiverName: 'x'.repeat(101) }));
    await assertFails(send({ propertyTitle: 'x'.repeat(201) }));
    await assertFails(send({ propertyId: 'p1/x', threadId: 'p1/x__s1__ll1' }));
    // The longest name is accepted when it is the receiver's.
    await withDb(env, (d) => updateDoc(doc(d, 'users', 'll1'), { name: 'x'.repeat(100) }));
    await assertSucceeds(send({ receiverName: 'x'.repeat(100) }));
  });

  it('messages: a chat must involve the listing owner on one side (no student-to-student chat about someone else\'s flat)', async () => {
    await assertFails(
      setDoc(doc(db('s1'), 'messages', 'm2'), messageDoc({
        receiverId: 's2', receiverName: 'User s2', participants: ['s1', 's2'], threadId: 'p1__s1__s2',
      })),
    );
    // The landlord of p1 writing about p2, which ll2 owns.
    await assertFails(
      setDoc(doc(db('ll1'), 'messages', 'm3'), messageDoc({
        senderId: 'll1', senderName: 'User ll1', receiverId: 's1', receiverName: 'User s1',
        participants: ['ll1', 's1'], propertyId: 'p2', propertyTitle: 'Garden Studio', threadId: 'p2__ll1__s1',
      })),
    );
  });

  it('bookings: each field has a size or type limit, and unknown keys are refused', async () => {
    const book = (over) => setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc(over));
    await assertFails(book({ propertyTitle: 'x'.repeat(201) }));
    await assertFails(book({ propertyPhoto: 'x'.repeat(2001) }));
    await assertFails(book({ studentName: 'x'.repeat(101) }));
    await assertFails(book({ studentPhone: 'x'.repeat(41) }));
    await assertFails(book({ timeSlot: 'x'.repeat(21) }));
    await assertFails(book({ roomOption: 'x'.repeat(41) }));
    await assertFails(book({ propertyRent: -1 }));
    await assertFails(book({ durationMonths: 0 }));
    await assertFails(book({ durationMonths: 25 }));
    await assertFails(book({ durationMonths: '12' }));
    await assertFails(book({ id: 'b2' }));
    await assertSucceeds(book({ durationMonths: 12, timeSlot: 'Move-in', kind: 'booking' }));
  });

  it('reviews: userName must be the author\'s profile name, avatar limited, categories exactly six scores 1..5', async () => {
    await assertFails(reviewCommit(db('s1'), { userName: 'Admin' }));
    await assertFails(reviewCommit(db('s1'), { userAvatarUrl: 'x'.repeat(2001) }));
    await assertFails(reviewCommit(db('s1'), { categories: { ...CATS, security: 0 } }));
    await assertFails(reviewCommit(db('s1'), { categories: { ...CATS, value: 6 } }));
    const { value, ...missing } = CATS;
    await assertFails(reviewCommit(db('s1'), { categories: missing }));
    await assertFails(reviewCommit(db('s1'), { categories: { ...CATS, comfort: 5 } }));
    await assertFails(reviewCommit(db('s1'), { extra: true }));
    // The allowed shape last, because it uses up the one review this student may write.
    await assertSucceeds(reviewCommit(db('s1'), { userAvatarUrl: 'https://x.test/a.jpg' }));
  });

  it('reports: must describe the listing they target (title and landlord come from it)', async () => {
    const file = (over) => setDoc(doc(db('s1'), 'reports', 'p1__s1'), reportDoc(over));
    await assertFails(file({ propertyTitle: 'Some other flat' }));
    await assertFails(file({ landlordId: 'll2' }));
    await assertFails(file({ extra: true }));
    await assertSucceeds(file({}));
  });
});

describe('booking edits (item 4)', () => {
  it('student: a reschedule must use a yyyy-mm-dd date and a time slot of at most 20 characters', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Pending', date: '05/12/2026', updatedBy: 's1' }));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Pending', timeSlot: 'x'.repeat(21), updatedBy: 's1' }));
  });

  it('landlord: may accept or reject but may not move the date or time slot', async () => {
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', date: dayFromNow(12), updatedBy: 'll1' }));
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', timeSlot: '01:00 PM', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
  });
});

describe('booking dates after create', () => {
  const update = (uid, data) => updateDoc(doc(db(uid), 'bookings', 'b1'), { ...data, updatedBy: uid });
  // Arranges booking b1 as it would look once its date has passed.
  const seed = (data) =>
    env.withSecurityRulesDisabled((ctx) => updateDoc(doc(ctx.firestore(), 'bookings', 'b1'), data));
  // The rules count "today" two hours ahead of UTC: the Cairo day in winter (UTC+2).
  const ruleDay = (offset) => new Date(Date.now() + 2 * HOUR + offset * DAY).toISOString().slice(0, 10);

  it('an upcoming request cannot be moved into the past; today is still allowed', async () => {
    await assertFails(update('s1', { status: 'Pending', date: ruleDay(-1) }));
    await assertFails(update('s1', { status: 'Pending', date: '2001-01-01' }));
    await assertSucceeds(update('s1', { status: 'Pending', date: ruleDay(0) }));
  });

  for (const status of ['Pending', 'Accepted']) {
    it(`a past ${status} request cannot be revived by moving it to a future date`, async () => {
      await seed({ date: '2001-01-01', status });
      await assertFails(update('s1', { status: 'Pending', date: dayFromNow(5) }));
    });
  }

  it('a landlord cannot accept a past request, but can reject it', async () => {
    await seed({ date: ruleDay(-1) });
    await assertFails(update('ll1', { status: 'Accepted' }));
    await assertSucceeds(update('ll1', { status: 'Rejected' }));
  });

  for (const uid of ['s1', 'll1']) {
    it(`either party can cancel a past request (${uid})`, async () => {
      await seed({ date: '2001-01-01', status: 'Accepted' });
      await assertSucceeds(update(uid, { status: 'Cancelled' }));
    });
  }
});

describe('listing distance', () => {
  const campuses = {
    'Cairo University, Giza': [30.0277, 31.2101],
    '6th of October University': [29.977, 30.948],
    'MSA University, October': [29.9567, 30.9582],
    'Ain Shams University': [30.077, 31.285],
  };
  // What the app stores (geo.dart and Property.distanceFor).
  const appKm = (university, lat, lng) => {
    const [cLat, cLng] = campuses[university];
    const rad = (deg) => (deg * Math.PI) / 180;
    const a =
      Math.sin(rad(lat - cLat) / 2) ** 2 +
      Math.cos(rad(cLat)) * Math.cos(rad(lat)) * Math.sin(rad(lng - cLng) / 2) ** 2;
    return Math.round(2 * 6371 * Math.asin(Math.min(1, Math.sqrt(a))) * 10) / 10;
  };
  const at = (university, lat, lng, over = {}) =>
    listing('ll1', { university, lat, lng, distanceKm: appKm(university, lat, lng), ...over });
  const p1 = () => doc(db('ll1'), 'properties', 'p1');

  it('what the app computes is accepted for near and far pins at every campus', async () => {
    let n = 0;
    for (const [university, [lat, lng]] of Object.entries(campuses)) {
      for (const [north, east] of [[0, 0], [0.004, -0.003], [0.05, 0.08], [-0.9, 1.2], [20, -25]]) {
        n += 1;
        await assertSucceeds(newListing(db('ll1'), `d${n}`, at(university, lat + north, lng + east)));
      }
    }
    // Whole-number coordinates are stored as integers.
    await assertSucceeds(newListing(db('ll1'), 'int', at('Cairo University, Giza', 30, 31)));
  });

  it('a distance that does not follow from the pin is refused, on create and on edit', async () => {
    const good = at('Cairo University, Giza', 30.1277, 31.2101); // about 11 km away
    const { lat, lng, ...noPin } = good;
    for (const bad of [
      { ...good, distanceKm: 0 },
      { ...good, distanceKm: -1 },
      { ...good, distanceKm: NaN },
      { ...good, distanceKm: '11.1' },
      { ...good, distanceKm: good.distanceKm + 1 },
      { ...good, distanceKm: 20101 },
      noPin,
    ]) {
      await assertFails(newListing(db('ll1'), 'p3', bad));
    }
    await assertFails(updateDoc(p1(), { distanceKm: 0 }));
    await assertFails(updateDoc(p1(), { lat: 30.5 }));
    await assertFails(updateDoc(p1(), { university: 'Ain Shams University' }));
    await assertSucceeds(
      updateDoc(p1(), { lat: 30.1277, distanceKm: appKm('Cairo University, Giza', 30.1277, 31.2101) }),
    );
  });

  it('a university outside the first four campuses needs only a sane distance (the rules cannot hold every campus)', async () => {
    const other = (distanceKm, university = 'Alexandria University') =>
      listing('ll1', { university, lat: 31.2, lng: 29.9, distanceKm });
    await assertSucceeds(newListing(db('ll1'), 'alex', other(1.4)));
    await assertSucceeds(newListing(db('ll1'), 'typed', other(2, 'A university the landlord typed')));
    await assertFails(newListing(db('ll1'), 'neg', other(-1)));
    await assertFails(newListing(db('ll1'), 'huge', other(30000)));
    await assertFails(newListing(db('ll1'), 'text', other('1.4')));
    await assertFails(newListing(db('ll1'), 'long', other(1, 'x'.repeat(201))));
  });

  it('an older listing with a wrong distance or no pin can still be edited otherwise', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const { lat, lng, ...noPin } = listing('ll1', { university: 'Cairo University', distanceKm: 0.1 });
      await setDoc(doc(ctx.firestore(), 'properties', 'p1'), noPin);
    });
    await assertSucceeds(updateDoc(p1(), { availability: 'Fully Booked' }));
    await assertSucceeds(updateDoc(p1(), { landlordPhone: '', title: 'Renamed' }));
    await assertFails(updateDoc(p1(), { university: 'Cairo University, Giza' }));
    await assertFails(updateDoc(p1(), { distanceKm: 0 }));
  });
});

describe('blocking and admin removal', () => {
  const blockDoc = (over = {}) => ({ name: 'User s1', createdAt: Date.now(), ...over });
  const block = (by, other) => setDoc(doc(db(by), 'users', by, 'blocked', other), blockDoc());
  const send = (id, over) => setDoc(doc(db(over?.senderId ?? 's1'), 'messages', id), messageDoc(over));

  it('only the owner reads and writes their block list', async () => {
    await assertSucceeds(block('ll1', 's1'));
    await assertSucceeds(block('ll1', 's1')); // blocking again replaces the entry
    await assertSucceeds(getDocs(collection(db('ll1'), 'users', 'll1', 'blocked')));
    await assertFails(getDocs(collection(db('s1'), 'users', 'll1', 'blocked')));
    await assertFails(getDoc(doc(db('s1'), 'users', 'll1', 'blocked', 's1')));
    await assertFails(deleteDoc(doc(db('s1'), 'users', 'll1', 'blocked', 's1')));
    await assertFails(setDoc(doc(db('s1'), 'users', 'll1', 'blocked', 's2'), blockDoc()));
    await assertFails(block('ll1', 'll1'));
    await assertFails(setDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's2'), blockDoc({ extra: 1 })));
    await assertFails(setDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's2'), blockDoc({ name: 'x'.repeat(101) })));
    await assertSucceeds(deleteDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's1')));
  });

  it('a blocked sender cannot message the person until unblocked', async () => {
    await block('ll1', 's1');
    await assertFails(send('m1'));
    // Others still can.
    await assertSucceeds(send('m2', {
      senderId: 's2', senderName: 'User s2', participants: ['s2', 'll1'], threadId: 'p1__ll1__s2',
    }));
    await deleteDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's1'));
    await assertSucceeds(send('m1'));
  });

  // The landlord's message to a student, about the landlord's listing.
  const reply = (id, over = {}) => send(id, {
    senderId: 'll1', senderName: 'User ll1', receiverId: 's1', receiverName: 'User s1',
    participants: ['ll1', 's1'], threadId: 'p1__ll1__s1', ...over,
  });

  it('whoever blocked someone cannot message them either, until unblocking', async () => {
    // Both students have made contact, so only the block stands in the landlord's way.
    for (const student of ['s1', 's2']) await putContact(env, 'll1', student);
    // A landlord who blocked the student.
    await block('ll1', 's1');
    await assertFails(reply('m1'));
    // Others can still be messaged.
    await assertSucceeds(reply('m2', {
      receiverId: 's2', receiverName: 'User s2', participants: ['ll1', 's2'], threadId: 'p1__ll1__s2',
    }));
    await deleteDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's1'));
    await assertSucceeds(reply('m1'));
    // A student who blocked the landlord.
    await block('s1', 'll1');
    await assertFails(send('m3'));
    await assertSucceeds(send('m4', { receiverId: 'll2', receiverName: 'User ll2', participants: ['s1', 'll2'],
      propertyId: 'p2', propertyTitle: 'Garden Studio', threadId: 'p2__s1__ll2' }));
    await deleteDoc(doc(db('s1'), 'users', 's1', 'blocked', 'll1'));
    await assertSucceeds(send('m3'));
  });

  it('a student who blocked the landlord cannot request a booking from them, until unblocking', async () => {
    await block('s2', 'll1');
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc()));
    // Another landlord's listing can still be requested.
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'b3'),
      bookingDoc({ propertyId: 'p2', propertyTitle: 'Garden Studio', landlordId: 'll2' })));
    await deleteDoc(doc(db('s2'), 'users', 's2', 'blocked', 'll1'));
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc()));
  });

  it("a block does not stop other people's requests to that landlord", async () => {
    await block('s1', 'll1');
    await assertSucceeds(setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc()));
  });

  it('a blocked student cannot request or move a booking, and can still cancel', async () => {
    await block('ll1', 's2');
    await block('ll1', 's1');
    await assertFails(setDoc(doc(db('s2'), 'bookings', 'b2'), bookingDoc()));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { date: dayFromNow(9), updatedBy: 's1' }));
    // Nor can the landlord who blocked the student accept it (rejecting a pending one stays allowed).
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('only an admin deletes a message', async () => {
    await send('m1');
    await assertFails(deleteDoc(doc(db('s1'), 'messages', 'm1')));
    await assertFails(deleteDoc(doc(db('ll1'), 'messages', 'm1')));
    await assertSucceeds(deleteDoc(doc(db('admin1'), 'messages', 'm1')));
  });

  it("the apps' paged queries are allowed, and only for the caller's own records", async () => {
    await send('m1');
    const messages = (uid) => collection(db(uid), 'messages');
    const newest = [orderBy('createdAt', 'desc'), limit(50)];
    const mine = (uid) => where('participants', 'array-contains', uid);
    await assertSucceeds(getDocs(query(messages('ll1'), mine('ll1'), ...newest)));
    await assertSucceeds(getDocs(query(messages('ll1'), mine('ll1'), where('threadId', '==', 'p1__s1__ll1'), ...newest)));
    await assertSucceeds(getDocs(query(messages('ll1'), where('receiverId', '==', 'll1'), where('read', '==', false), limit(100))));
    await assertFails(getDocs(query(messages('s2'), mine('ll1'), ...newest)));
    await assertFails(getDocs(query(messages('s2'), where('receiverId', '==', 'll1'), where('read', '==', false), limit(100))));
    const bookings = collection(db('ll1'), 'bookings');
    const owned = where('landlordId', '==', 'll1');
    await assertSucceeds(getDocs(query(bookings, owned, ...newest)));
    await assertSucceeds(getDocs(query(bookings, owned, where('status', '==', 'Pending'), ...newest)));
    await assertFails(getDocs(query(collection(db('ll2'), 'bookings'), owned, ...newest)));
  });

  it("analytics' whole-list queries are allowed, and only for the caller's own records", async () => {
    const whole = [orderBy(documentId()), limit(500)];
    const owned = where('landlordId', '==', 'll1');
    const bookings = (uid) => collection(db(uid), 'bookings');
    await assertSucceeds(getDocs(query(bookings('ll1'), owned, ...whole)));
    await assertSucceeds(getDocs(query(bookings('ll1'), owned, where('propertyId', '==', 'p1'), ...whole)));
    // A further page.
    await assertSucceeds(getDocs(query(bookings('ll1'), owned, ...whole, startAfter('b1'))));
    await assertFails(getDocs(query(bookings('ll2'), owned, ...whole)));
    // Without the landlord filter the rules cannot tell that every result is the caller's.
    await assertFails(getDocs(query(bookings('ll1'), where('propertyId', '==', 'p1'), ...whole)));
    await assertSucceeds(getDocs(query(collection(db('ll1'), 'properties'), owned, ...whole)));
    const reviews = collection(db('ll1'), 'reviews');
    await assertSucceeds(getDocs(query(reviews, where('propertyId', 'in', ['p1', 'p2']), ...whole)));
  });
});

describe('listing size', () => {
  const create = (over) => newListing(db('ll1'), 'p3', listing('ll1', over));
  const edit = (data) => updateDoc(doc(db('ll1'), 'properties', 'p1'), data);
  const long = (n) => 'x'.repeat(n);
  const service = { name: 'Metro', type: 'transport', distance: '200 m' };

  it('a listing at the limits is accepted', async () => {
    // An expired block record adds the most work to the other create checks.
    await env.withSecurityRulesDisabled((c) =>
      setDoc(doc(c.firestore(), 'rateLimits', 'll1'), { blockedUntil: new Date(Date.now() - 1000) }));
    await assertSucceeds(create({
      area: long(200),
      additionalCosts: long(500),
      photos: Array(12).fill(long(2000)),
      amenities: Array(30).fill(long(50)),
      rules: Array(30).fill(long(100)),
      keywords: Array(200).fill(long(200)),
      nearbyServices: Array(3).fill({ ...service, name: long(180) }),
      landlordAvatarUrl: long(2000),
    }));
    // The most expensive edit: every checked part at once, on the largest listing.
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p3'), {
      title: 'Renamed',
      university: 'Cairo University, Giza',
      lat: 30.0277,
      lng: 31.2101,
      distanceKm: 0,
      nearbyServices: Array(3).fill(service),
    }));
    await assertSucceeds(edit({ title: 'Renamed', nearbyServices: [service] }));
  });

  const bad = {
    'an unknown field': { extra: long(10) },
    'long additional costs': { additionalCosts: long(501) },
    'a long area': { area: long(201) },
    'a long video link': { videoUrl: `https://x.test/${long(2000)}` },
    'a long avatar link': { landlordAvatarUrl: long(2001) },
    'a text distance': { distanceKm: long(10) },
    'long photo links': { photos: Array(12).fill(long(2001)) },
    'a photo that is not text': { photos: [{ blob: long(100) }] },
    'long amenities': { amenities: [long(1501)] },
    'long rules': { rules: [long(3001)] },
    'a rule that is a map': { rules: [{ blob: long(10) }] },
    'long keywords': { keywords: [long(40001)] },
    'a keyword that is a map': { keywords: [{ a: long(10) }] },
    'four nearby places': { nearbyServices: Array(4).fill(service) },
    'a long landlord name': { landlordName: long(400) },
    'a phone that is a map': { landlordPhone: { blob: long(10) } },
    'a nearby place with another field': { nearbyServices: [service, { ...service, blob: long(10) }] },
    'a nearby place with a long name': { nearbyServices: [{ ...service, name: long(201) }] },
    'a nearby place that is text': { nearbyServices: [long(10)] },
  };
  for (const [what, over] of Object.entries(bad)) {
    it(`${what} is refused on create and edit`, async () => {
      await assertFails(create(over));
      await assertFails(edit(over));
    });
  }

  it('profile phone and avatar have limits, checked only when they change', async () => {
    const me = doc(db('s1'), 'users', 's1');
    await assertFails(updateDoc(me, { phone: long(41) }));
    await assertFails(updateDoc(me, { avatarUrl: long(2001) }));
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), 'users', 's1'), { phone: long(60) }));
    await assertSucceeds(updateDoc(me, { name: 'Still saves' }));
  });
});

describe('review dates', () => {
  it('a review dated more than an hour in the past is refused', async () => {
    await assertFails(reviewCommit(db('s1'), { createdAt: 1 }));
    await assertFails(reviewCommit(db('s1'), { createdAt: Date.now() - 2 * HOUR }));
    await assertSucceeds(reviewCommit(db('s1'), { createdAt: Date.now() - HOUR / 2 }));
  });
});

describe('listing room count', () => {
  const rooms = (value) => updateDoc(doc(db('ll1'), 'properties', 'p1'), { rooms: value });

  it('create and owner edits need a whole number from 1 to 50', async () => {
    for (const bad of [0, -1, 51, 1.5, '2', null]) {
      await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { rooms: bad })));
      await assertFails(rooms(bad));
    }
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1', { rooms: 50 })));
    await assertSucceeds(rooms(1));
  });

  it('a listing saved without a room count can still be edited', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const { rooms: _, ...legacy } = listing('ll1');
      await setDoc(doc(ctx.firestore(), 'properties', 'p1'), legacy);
    });
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { availability: 'Fully Booked' }));
  });
});

describe('listing free-from day', () => {
  const from = (value) => updateDoc(doc(db('ll1'), 'properties', 'p1'), { availableFrom: value });

  it('create and owner edits take a yyyy-mm-dd day or null', async () => {
    for (const bad of ['soon', '2027-13-01', '2027-00-10', '2027-1-5', '27-09-15', '2027-09-32', 20270915, true, '']) {
      await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { availableFrom: bad })));
      await assertFails(from(bad));
    }
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1', { availableFrom: '2027-09-15' })));
    await assertSucceeds(newListing(db('ll1'), 'p4', listing('ll1', { availableFrom: null })));
    await assertSucceeds(from('2027-02-01'));
    await assertSucceeds(from(null));
  });

  it('a listing saved without the field can still be edited', async () => {
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { availability: 'Fully Booked' }));
  });

  it('another landlord cannot set it', async () => {
    await assertFails(updateDoc(doc(db('ll2'), 'properties', 'p1'), { availableFrom: '2027-02-01' }));
  });
});

describe('client inbox writes are refused (the functions own the inbox)', () => {
  it('a booking party cannot send another user any notification, free text or a booking notice', async () => {
    await assertFails(
      setDoc(doc(db('s1'), 'users', 'll1', 'notifications', 'n1'), notificationDoc({
        senderId: 's1', bookingId: 'b1', title: 'Pay me now',
      })),
    );
    await assertFails(
      setDoc(doc(db('s1'), 'users', 'll1', 'notifications', 'n2'), notificationDoc({
        senderId: 's1', bookingId: 'b1', title: 'New Visit Request',
      })),
    );
  });
});

describe('favorite markers (item 6)', () => {
  it('a marker cannot be created on its own, or without the counter step and the user favorites change', async () => {
    await assertFails(setDoc(doc(db('s1'), 'properties', 'p1', 'favoritedBy', 's1'), {}));
    // Counter bumped and marker written, but the user doc does not gain the favorite: spam.
    const d = db('s1');
    const spam = writeBatch(d);
    spam.set(doc(d, 'properties', 'p1', 'favoritedBy', 's1'), {});
    spam.update(doc(d, 'properties', 'p1'), { favoritesCount: 1 });
    await assertFails(spam.commit());
  });

  it('an old-style favorite (user doc + counter, no marker) is refused by the rules; the client then saves the user doc alone', async () => {
    const d = db('s1');
    const old = writeBatch(d);
    old.update(doc(d, 'users', 's1'), { favorites: ['p1'] });
    old.update(doc(d, 'properties', 'p1'), { favoritesCount: 1 });
    await assertFails(old.commit());
    await assertSucceeds(updateDoc(doc(d, 'users', 's1'), { favorites: ['p1'] }));
  });

  it('a marker holds no data, can be created once, and cannot be updated', async () => {
    const d = db('s1');
    const withData = writeBatch(d);
    withData.update(doc(d, 'users', 's1'), { favorites: ['p1'] });
    withData.set(doc(d, 'properties', 'p1', 'favoritedBy', 's1'), { x: 1 });
    withData.update(doc(d, 'properties', 'p1'), { favoritesCount: 1 });
    await assertFails(withData.commit());

    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', true));
    await assertFails(updateDoc(doc(db('s1'), 'properties', 'p1', 'favoritedBy', 's1'), { x: 1 }));
    await assertFails(favoriteBatch(db('s1'), 's1', 'p1', true));
  });

  it('a marker is readable only by its student, and only that student can remove it', async () => {
    await assertSucceeds(favoriteBatch(db('s1'), 's1', 'p1', true));
    await assertSucceeds(getDoc(doc(db('s1'), 'properties', 'p1', 'favoritedBy', 's1')));
    await assertFails(getDoc(doc(db('s2'), 'properties', 'p1', 'favoritedBy', 's1')));
    await assertFails(deleteDoc(doc(db('s2'), 'properties', 'p1', 'favoritedBy', 's1')));
    await assertFails(getDoc(doc(db('ll1'), 'properties', 'p1', 'favoritedBy', 's1')));
  });

  it('a student cannot write another student\'s marker', async () => {
    await assertFails(setDoc(doc(db('s2'), 'properties', 'p1', 'favoritedBy', 's1'), {}));
  });
});

describe('listing registry (item 7)', () => {
  it('a listing cannot be created without its registry doc in the same batch', async () => {
    await assertFails(setDoc(doc(db('ll1'), 'properties', 'p3'), listing('ll1')));
  });

  it('the registry must name the listing\'s real owner', async () => {
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p3'), listing('ll1'));
    batch.set(doc(d, 'propertyIds', 'p3'), { landlordId: 'll2' });
    await assertFails(batch.commit());
    await assertFails(setDoc(doc(db('ll2'), 'propertyIds', 'p1'), { landlordId: 'll2' }));
  });

  it('the registry is get-only, one doc per id, and never updated or deleted', async () => {
    await assertSucceeds(setDoc(doc(db('ll1'), 'propertyIds', 'p1'), { landlordId: 'll1' }));
    await assertFails(setDoc(doc(db('ll1'), 'propertyIds', 'p1'), { landlordId: 'll1' }));
    await assertFails(updateDoc(doc(db('ll1'), 'propertyIds', 'p1'), { landlordId: 'll2' }));
    await assertFails(deleteDoc(doc(db('ll1'), 'propertyIds', 'p1')));
    await assertFails(deleteDoc(doc(db('admin1'), 'propertyIds', 'p1')));
    await assertSucceeds(getDoc(doc(db('s1'), 'propertyIds', 'p1')));
    await assertFails(getDoc(doc(db(), 'propertyIds', 'p1')));
  });

  it('the registry only accepts a landlordId field', async () => {
    await assertFails(setDoc(doc(db('ll1'), 'propertyIds', 'p1'), { landlordId: 'll1', extra: true }));
  });

  it('an admin may register a legacy listing only under its real owner', async () => {
    await assertSucceeds(setDoc(doc(db('admin1'), 'propertyIds', 'p2'), { landlordId: 'll2' }));
    await assertFails(setDoc(doc(db('admin1'), 'propertyIds', 'p1'), { landlordId: 'll2' }));
  });

  it('a deleted listing id can never be taken back, by its owner or by anyone else', async () => {
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
    await assertSucceeds(deleteDoc(doc(db('ll1'), 'properties', 'p3')));
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1')));
    await assertFails(newListing(db('ll2'), 'p3', listing('ll2')));
  });

  it('after a legacy listing is deleted with its registry, nobody else can register the id', async () => {
    const d = db('ll1');
    const del = writeBatch(d);
    del.delete(doc(d, 'properties', 'p1'));
    del.set(doc(d, 'propertyIds', 'p1'), { landlordId: 'll1' });
    await assertSucceeds(del.commit());
    await assertFails(newListing(db('ll2'), 'p1', listing('ll2')));
    await assertFails(setDoc(doc(db('ll2'), 'propertyIds', 'p1'), { landlordId: 'll2' }));
  });
});

describe('security review: rule limits', () => {
  it('a message id is at most 128 characters', async () => {
    await assertSucceeds(setDoc(doc(db('s1'), 'messages', 'm'.repeat(128)), messageDoc()));
    await assertFails(setDoc(doc(db('s1'), 'messages', 'm'.repeat(129)), messageDoc()));
  });

  it('a profile name of only spaces is refused, at sign-up and on rename', async () => {
    await assertFails(signUpBatch(db('s7'), 's7', 'student', { name: '   ' }));
    await assertSucceeds(signUpBatch(db('s7'), 's7', 'student', { name: 'Sami' }));
    await assertFails(updateDoc(doc(db('s1'), 'users', 's1'), { name: ' \t ' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'users', 's1'), { name: 'Samir' }));
  });

  it('a message report must be made within the hour; an old one is refused', async () => {
    await withDb(env, (d) => setDoc(doc(d, 'messages', 'rm1'), messageDoc({
      senderId: 'll1', senderName: 'User ll1', receiverId: 's1', receiverName: 'User s1',
      participants: ['ll1', 's1'], threadId: 'p1__ll1__s1',
    })));
    const report = (createdAt) => ({
      messageId: 'rm1', reporterId: 's1', senderId: 'll1', text: 'Is it still available?',
      reason: 'Spam', status: 'open', createdAt,
    });
    await assertFails(setDoc(doc(db('s1'), 'messageReports', 'rm1__s1'), report(Date.now() - 2 * HOUR)));
    await assertSucceeds(setDoc(doc(db('s1'), 'messageReports', 'rm1__s1'), report(Date.now())));
  });

  it('a cancellation or rejection keeps the date and time slot the request was made for', async () => {
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', date: dayFromNow(9), updatedBy: 's1' }));
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', timeSlot: '01:00 PM', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', updatedBy: 'll1' }));
  });

  it('a student who blocked the landlord can only cancel: the landlord cannot answer', async () => {
    await setDoc(doc(db('s1'), 'users', 's1', 'blocked', 'll1'), { name: 'Landlord', createdAt: Date.now() });
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', updatedBy: 'll1' }));
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { timeSlot: '01:00 PM', updatedBy: 's1' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });

  it('a landlord who blocked the student may reject the pending request, but not accept or move it', async () => {
    await setDoc(doc(db('ll1'), 'users', 'll1', 'blocked', 's1'), { name: 'User s1', createdAt: Date.now() });
    await assertFails(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertFails(updateDoc(doc(db('s1'), 'bookings', 'b1'), { timeSlot: '01:00 PM', updatedBy: 's1' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Rejected', updatedBy: 'll1' }));
  });
});

describe('the API\'s notice outbox', () => {
  it('is closed to every app, signed in or not', async () => {
    for (const d of [db('s1'), db('l1'), db(null)]) {
      await assertFails(setDoc(doc(d, 'apiNotices', 'x1'), { uid: 's1', code: 'order_paid', args: {} }));
      await assertFails(getDoc(doc(d, 'apiNotices', 'x1')));
    }
  });
});
