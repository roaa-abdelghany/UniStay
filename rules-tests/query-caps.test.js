// Every query of the apps names a limit the rules accept (QueryCaps in the apps), and an account
// that is no administrator cannot ask for more, or without one. Also: a profile holds only the
// fields the apps write, each of bounded size.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  documentId,
  getCountFromServer,
  getDocs,
  limit,
  orderBy,
  query,
  startAt,
  updateDoc,
  where,
} from 'firebase/firestore';
import { authFor, makeEnv, seedBaseline, signUpBatch } from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();

before(async () => {
  env = await makeEnv();
});
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
});
after(async () => {
  await env.cleanup();
});

const newest = orderBy('createdAt', 'desc');

// Each query as the apps send it: [name, account, path, constraints, cap].
const queries = [
  ['the search feed', 's1', ['properties'], [orderBy('featured', 'desc'), newest], 500],
  ["a landlord's listings", 'll1', ['properties'], [where('landlordId', '==', 'll1')], 500],
  ['whole lists of listings', 'll1', ['properties'], [where('landlordId', '==', 'll1'), orderBy(documentId())], 500],
  ['listings by id', 's1', ['properties'], [where(documentId(), 'in', ['p1', 'p2'])], 500],
  ['listings around a campus', 's1', ['properties'], [where('lat', '>=', 29), orderBy('lat')], 500],
  ['listings to compare with', 's1', ['properties'],
    [where('type', '==', 'Apartment'), where('area', '==', 'Dokki')], 500],
  ["a student's requests", 's1', ['bookings'], [where('studentId', '==', 's1'), newest], 2000],
  ["a landlord's requests", 'll1', ['bookings'], [where('landlordId', '==', 'll1'), newest], 2000],
  ["a landlord's accepted requests ahead", 'll1', ['bookings'],
    [where('landlordId', '==', 'll1'), where('status', '==', 'Accepted'), where('date', '>=', '2030-01-01'), orderBy('date')], 2000],
  ['requests pending between two', 's1', ['bookings'],
    [where('studentId', '==', 's1'), where('landlordId', '==', 'll1'), where('status', '==', 'Pending')], 2000],
  ["a listing's reviews", 's1', ['reviews'], [where('propertyId', '==', 'p1'), newest], 2000],
  ["one's conversations", 's1', ['conversations'],
    [where('participants', 'array-contains', 's1'), orderBy('updatedAt', 'desc')], 2000],
  ["a conversation's messages", 's1', ['messages'],
    [where('participants', 'array-contains', 's1'), where('threadId', '==', 'p1__s1__ll1'), newest], 2000],
  ['unread messages', 's1', ['messages'], [where('receiverId', '==', 's1'), where('read', '==', false)], 2000],
  ['the inbox', 's1', ['users', 's1', 'notifications'], [newest], 1000],
  ['unread notices', 's1', ['users', 's1', 'notifications'], [where('read', '==', false)], 1000],
  ['a stay', 's1', ['stays'], [where('studentId', '==', 's1'), where('propertyId', '==', 'p1')], 100],
  ['a contact', 'll1', ['contacts'], [where('landlordId', '==', 'll1'), where('studentId', '==', 's1')], 100],
  ['daily figures', 'll1', ['properties', 'p1', 'dailyStats'],
    [where('landlordId', '==', 'll1'), orderBy(documentId()), startAt('20260101')], 400],
];

describe('list queries are capped', () => {
  for (const [name, uid, path, constraints, cap] of queries) {
    it(`${name}: allowed up to ${cap}, refused beyond it or without a limit`, async () => {
      const ask = (...extra) => getDocs(query(collection(db(uid), ...path), ...constraints, ...extra));
      await assertSucceeds(ask(limit(1)));
      await assertSucceeds(ask(limit(cap)));
      await assertFails(ask(limit(cap + 1)));
      await assertFails(ask());
    });
  }

  it('the star counts of a listing are counted within the cap only', async () => {
    const stars = [where('propertyId', '==', 'p1'), where('rating', '==', 5)];
    const count = (...extra) => getCountFromServer(query(collection(db('s1'), 'reviews'), ...stars, ...extra));
    await assertSucceeds(count(limit(2000)));
    await assertFails(count(limit(2001)));
  });

  it('an administrator is not held to the caps', async () => {
    for (const name of ['properties', 'bookings', 'reviews']) {
      await assertSucceeds(getDocs(collection(db('admin1'), name)));
      await assertSucceeds(getDocs(query(collection(db('admin1'), name), limit(5000))));
      await assertSucceeds(getCountFromServer(collection(db('admin1'), name)));
    }
    await assertSucceeds(getDocs(query(collection(db('admin1'), 'users'), where(documentId(), 'in', ['s1', 'll1']))));
  });
});

describe('profile fields', () => {
  const mine = () => doc(db('s1'), 'users', 's1');
  const long = (n) => 'x'.repeat(n);

  it('what the apps save is accepted, at its largest', async () => {
    await assertSucceeds(updateDoc(mine(), {
      email: long(320),
      university: long(200),
      budget: 25000,
      preferredGender: 'Female',
      preferredType: 'Private Room',
      pushEnabled: false,
      favorites: Array.from({ length: 500 }, (_, i) => `listing-id-number-${i}`),
      recentSearches: Array(6).fill(long(60)),
      recentlyViewed: Array(10).fill(long(128)),
      language: 'ar',
    }));
  });

  const bad = {
    'an unknown field': { note: 'x' },
    'a long email': { email: long(321) },
    'a long university': { university: long(201) },
    'a budget that is no whole number': { budget: 'plenty' },
    'a huge budget': { budget: 1000001 },
    'a long preference': { preferredType: long(41) },
    'push that is no switch': { pushEnabled: 'yes' },
    'too many favorites': { favorites: Array(501).fill('p') },
    'huge favorites': { favorites: [long(20001)] },
    'favorites holding something large': { favorites: [{ note: long(20001) }] },
    'too many searches': { recentSearches: Array(21).fill('a') },
    'huge searches': { recentSearches: [long(2001)] },
    'huge viewed listings': { recentlyViewed: [long(6501)] },
  };
  for (const [name, change] of Object.entries(bad)) {
    it(`refuses ${name}`, async () => {
      await assertFails(updateDoc(mine(), change));
    });
  }

  it('an older profile with another field still saves the rest', async () => {
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), 'users', 's1'), { legacy: long(10) }));
    await assertSucceeds(updateDoc(mine(), { language: 'ar' }));
    await assertFails(updateDoc(mine(), { legacy: long(11) }));
  });

  it('sign-up refuses an unknown field', async () => {
    await assertFails(signUpBatch(db('new1'), 'new1', 'student', { note: 'x' }));
    await assertSucceeds(signUpBatch(db('new2'), 'new2', 'student', { budget: 4000 }));
  });
});
