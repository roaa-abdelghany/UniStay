// Contact privacy: a listing's phone number is not handed to whoever browses, a landlord writes only
// to a student who made contact (contacts, written by the functions), and what a message or booking
// says about the listing and the people must be what is stored.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  collectionGroup,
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
  HOUR,
  authFor,
  bookingDoc,
  contactDoc,
  listing,
  makeEnv,
  messageDoc,
  newListing,
  profile,
  putContact,
  putStay,
  seedBaseline,
  stayDay,
  stayDoc,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).firestore() : env.unauthenticatedContext().firestore());
const unverified = (uid) => env.authenticatedContext(uid, { ...authFor(uid), email_verified: false }).firestore();
const arrange = (fn) => withDb(env, fn);

const PHONE = '0100000001';
const phoneOf = (d, pid = 'p1') => doc(d, 'properties', pid, 'private', 'contact');

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
// The baseline: ll1 owns p1 and ll2 owns p2; s1 and s2 have stayed at p1; s3 has stayed nowhere.
beforeEach(async () => {
  await env.clearFirestore();
  await seedBaseline(env);
  await arrange(async (d) => {
    await setDoc(doc(d, 'users', 's3'), profile('s3', 'student'));
    await setDoc(phoneOf(d, 'p1'), { phone: PHONE });
    await setDoc(phoneOf(d, 'p2'), { phone: '0100000002' });
  });
});

describe('the phone number cannot be harvested', () => {
  it('a student without a stay reads no number, by id, by listing the collection or across listings', async () => {
    const d = db('s3');
    await assertFails(getDoc(phoneOf(d, 'p1')));
    await assertFails(getDoc(phoneOf(d, 'p2')));
    await assertFails(getDocs(collection(d, 'properties', 'p1', 'private')));
    await assertFails(getDocs(collectionGroup(d, 'private')));
    // Nor whether a listing has one.
    await arrange((a) => deleteDoc(phoneOf(a, 'p2')));
    await assertFails(getDoc(phoneOf(d, 'p2')));
  });

  it('nobody signed out, and no other landlord, reads it', async () => {
    await assertFails(getDoc(phoneOf(db(), 'p1')));
    await assertFails(getDoc(phoneOf(db('ll2'), 'p1')));
  });

  it('a request that is not accepted opens nothing', async () => {
    await assertSucceeds(setDoc(doc(db('s3'), 'bookings', 'bk'),
      bookingDoc({ studentId: 's3', studentName: 'User s3', updatedBy: 's3' })));
    await assertFails(getDoc(phoneOf(db('s3'))));
  });

  it('a stay opens its own listing only, and only to its student', async () => {
    await assertSucceeds(getDoc(phoneOf(db('s1'), 'p1')));
    await assertFails(getDoc(phoneOf(db('s1'), 'p2')));
    await assertFails(getDoc(phoneOf(db('s3'), 'p1')));
  });

  it('an accepted visit still ahead is enough; a stay taken away closes it again', async () => {
    await putStay(env, 's3', 'p1', stayDay(10));
    await assertSucceeds(getDoc(phoneOf(db('s3'))));
    await arrange((d) => deleteDoc(doc(d, 'stays', 'p1__s3')));
    await assertFails(getDoc(phoneOf(db('s3'))));
  });

  it('a student cannot make the stay that would open it', async () => {
    const d = db('s3');
    await assertFails(setDoc(doc(d, 'stays', 'p1__s3'), stayDoc('s3')));
    const batch = writeBatch(d);
    batch.set(doc(d, 'stays', 'p1__s3'), stayDoc('s3'));
    batch.set(phoneOf(d), { phone: '0' });
    await assertFails(batch.commit());
    await assertFails(getDoc(phoneOf(d)));
  });

  it('the owner and an admin read it, whether or not one is stored', async () => {
    for (const uid of ['ll1', 'admin1']) await assertSucceeds(getDoc(phoneOf(db(uid))));
    await arrange((d) => deleteDoc(phoneOf(d)));
    for (const uid of ['ll1', 'admin1', 's1']) await assertSucceeds(getDoc(phoneOf(db(uid))));
  });

  it('a listing document cannot carry a number: not new, and not on an edit', async () => {
    await assertFails(newListing(db('ll1'), 'p3', listing('ll1', { landlordPhone: PHONE })));
    await assertFails(updateDoc(doc(db('ll1'), 'properties', 'p1'), { landlordPhone: PHONE }));
    await assertSucceeds(newListing(db('ll1'), 'p3', listing('ll1')));
  });

  it('an older listing with a number can still be edited, and the number only emptied', async () => {
    await arrange((d) => updateDoc(doc(d, 'properties', 'p1'), { landlordPhone: PHONE }));
    const mine = doc(db('ll1'), 'properties', 'p1');
    await assertSucceeds(updateDoc(mine, { monthlyRent: 6100 }));
    await assertFails(updateDoc(mine, { landlordPhone: '0199999999' }));
    await assertSucceeds(updateDoc(mine, { landlordPhone: '' }));
    await assertFails(updateDoc(mine, { landlordPhone: PHONE }));
  });
});

describe('who writes the phone number', () => {
  it("the app's saves: a new listing with its number, an edit with it, and the number alone", async () => {
    const d = db('ll1');
    const created = writeBatch(d);
    created.set(doc(d, 'properties', 'p3'), listing('ll1'));
    created.set(doc(d, 'propertyIds', 'p3'), { landlordId: 'll1' });
    created.set(phoneOf(d, 'p3'), { phone: PHONE });
    await assertSucceeds(created.commit());

    const edited = writeBatch(d);
    edited.update(doc(d, 'properties', 'p3'), { monthlyRent: 6200, landlordPhone: '' });
    edited.set(phoneOf(d, 'p3'), { phone: '' });
    await assertSucceeds(edited.commit());

    await assertSucceeds(setDoc(phoneOf(d, 'p3'), { phone: '+20 100 000 0009' }));
  });

  it('nobody but the owner writes it: not a student, even with a stay, another landlord or an admin', async () => {
    for (const uid of ['s1', 'll2', 'admin1']) {
      await assertFails(setDoc(phoneOf(db(uid)), { phone: '0199999999' }));
      await assertFails(deleteDoc(phoneOf(db(uid))));
    }
    await assertFails(setDoc(phoneOf(db()), { phone: '0199999999' }));
  });

  it('another landlord cannot slip it into the batch of a listing of their own', async () => {
    const d = db('ll2');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p3'), listing('ll2'));
    batch.set(doc(d, 'propertyIds', 'p3'), { landlordId: 'll2' });
    batch.set(phoneOf(d, 'p1'), { phone: '0199999999' });
    await assertFails(batch.commit());
  });

  it('an unverified or blocked owner cannot write it', async () => {
    await assertFails(setDoc(phoneOf(unverified('ll1')), { phone: '1' }));
    await arrange((d) => setDoc(doc(d, 'suspensions', 'll1'), { reason: 'x', adminId: 'admin1', createdAt: 1 }));
    await assertFails(setDoc(phoneOf(db('ll1')), { phone: '1' }));
  });

  it('it holds a phone of at most 40 characters and nothing else, at that one place', async () => {
    const d = db('ll1');
    await assertFails(setDoc(phoneOf(d), { phone: '1'.repeat(41) }));
    await assertFails(setDoc(phoneOf(d), { phone: 100 }));
    await assertFails(setDoc(phoneOf(d), { phone: '1', email: 'x@y.test' }));
    await assertFails(setDoc(phoneOf(d), {}));
    await assertFails(setDoc(doc(d, 'properties', 'p1', 'private', 'other'), { phone: '1' }));
    await assertFails(deleteDoc(phoneOf(d)));
    // Nor for a listing that does not exist.
    await assertFails(setDoc(phoneOf(d, 'gone'), { phone: '1' }));
    await assertSucceeds(setDoc(phoneOf(d), { phone: '1'.repeat(40) }));
  });
});

// The landlord ll1's message to a student about p1.
const fromLandlord = (student = 's1', over = {}) =>
  messageDoc({
    senderId: 'll1', senderName: 'User ll1', receiverId: student, receiverName: `User ${student}`,
    participants: ['ll1', student], threadId: `p1__ll1__${student}`, text: 'Come and see it.', ...over,
  });
const landlordSends = (student = 's1', over = {}) =>
  setDoc(doc(db('ll1'), 'messages', `from-ll1-${student}`), fromLandlord(student, over));
const studentSends = (over = {}) => setDoc(doc(db('s1'), 'messages', 'from-s1'), messageDoc(over));

describe('a landlord writes only to a student who made contact', () => {
  it('no message to a student who never did, whatever else links them', async () => {
    // s1 has a stay at p1 and a pending request there: only the contact counts.
    await assertFails(landlordSends('s1'));
    await assertFails(landlordSends('s3'));
  });

  it("another landlord's contact, another student's and the pair the wrong way round do not count", async () => {
    await putContact(env, 'll2', 's1');
    await putContact(env, 'll1', 's2');
    await putContact(env, 's1', 'll1');
    await assertFails(landlordSends('s1'));
    await assertSucceeds(landlordSends('s2'));
  });

  it('with the contact the landlord may write, about any listing of theirs', async () => {
    await arrange((d) => setDoc(doc(d, 'properties', 'p3'), listing('ll1', { title: 'Second Flat' })));
    await putContact(env, 'll1', 's1');
    await assertSucceeds(landlordSends('s1'));
    await assertSucceeds(setDoc(doc(db('ll1'), 'messages', 'second'),
      fromLandlord('s1', { propertyId: 'p3', propertyTitle: 'Second Flat', threadId: 'p3__ll1__s1' })));
    // Not about someone else's.
    await assertFails(setDoc(doc(db('ll1'), 'messages', 'third'),
      fromLandlord('s1', { propertyId: 'p2', propertyTitle: 'Garden Studio', threadId: 'p2__ll1__s1' })));
  });

  it('a student writes first without one', async () => {
    await assertSucceeds(studentSends());
  });

  it('a block still stops a landlord who has the contact', async () => {
    await putContact(env, 'll1', 's1');
    await arrange((d) => setDoc(doc(d, 'users', 's1', 'blocked', 'll1'), { name: 'User ll1', createdAt: 1 }));
    await assertFails(landlordSends('s1'));
  });
});

describe('only the server writes a contact', () => {
  it('no client creates, changes or removes one: not the landlord, the student or an admin', async () => {
    await putContact(env, 'll1', 's2');
    for (const uid of ['ll1', 's1', 's2', 'admin1']) {
      const d = db(uid);
      await assertFails(setDoc(doc(d, 'contacts', 'll1__s1'), contactDoc('ll1', 's1')));
      await assertFails(updateDoc(doc(d, 'contacts', 'll1__s2'), { studentName: 'Someone' }));
      await assertFails(deleteDoc(doc(d, 'contacts', 'll1__s2')));
    }
  });

  it('a contact written in the same batch as the message does not open the way', async () => {
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'contacts', 'll1__s1'), contactDoc('ll1', 's1'));
    batch.set(doc(d, 'messages', 'forced'), fromLandlord('s1'));
    await assertFails(batch.commit());
  });

  it('the two people and admins read it; nobody else', async () => {
    await putContact(env, 'll1', 's1');
    const one = (uid) => getDoc(doc(db(uid), 'contacts', 'll1__s1'));
    for (const uid of ['ll1', 's1', 'admin1']) await assertSucceeds(one(uid));
    for (const uid of ['ll2', 's2', null]) await assertFails(one(uid));
    await assertFails(getDocs(query(collection(db('s1'), 'contacts'), limit(1))));
  });

  // The app asks with this query, which also answers when there is no contact.
  it('each of the two asks for their own, found or not, and not for another pair', async () => {
    await putContact(env, 'll1', 's1');
    const ask = (as, landlordId, studentId) =>
      getDocs(query(collection(db(as), 'contacts'),
        where('landlordId', '==', landlordId), where('studentId', '==', studentId), limit(1)));
    await assertSucceeds(ask('ll1', 'll1', 's1'));
    await assertSucceeds(ask('s1', 'll1', 's1'));
    await assertSucceeds(ask('ll1', 'll1', 's3'));
    await assertSucceeds(ask('s1', 'll2', 's1'));
    await assertFails(ask('s2', 'll1', 's1'));
    await assertFails(ask('ll2', 'll1', 's1'));
  });
});

describe('a message names the listing and the receiver as they are', () => {
  beforeEach(() => putContact(env, 'll1', 's1'));

  it('a forged propertyTitle is refused from either side', async () => {
    for (const propertyTitle of ['Send the deposit to this number', 'Garden Studio', '']) {
      await assertFails(studentSends({ propertyTitle }));
      await assertFails(landlordSends('s1', { propertyTitle }));
    }
    await assertSucceeds(studentSends());
    await assertSucceeds(landlordSends('s1'));
  });

  it('a forged receiverName is refused from either side', async () => {
    for (const receiverName of ['UniStay Support', 'User s2', '']) {
      await assertFails(studentSends({ receiverName }));
      await assertFails(landlordSends('s1', { receiverName }));
    }
  });

  it('after a rename only the new title and name are accepted', async () => {
    await arrange(async (d) => {
      await updateDoc(doc(d, 'properties', 'p1'), { title: 'Renamed Flat' });
      await updateDoc(doc(d, 'users', 's1'), { name: 'Samir' });
    });
    await assertFails(landlordSends('s1'));
    await assertFails(landlordSends('s1', { propertyTitle: 'Renamed Flat' }));
    await assertFails(landlordSends('s1', { receiverName: 'Samir' }));
    await assertSucceeds(landlordSends('s1', { propertyTitle: 'Renamed Flat', receiverName: 'Samir' }));
  });

  it('nothing is sent to an account without a profile', async () => {
    await arrange((d) => deleteDoc(doc(d, 'users', 's1')));
    await assertFails(landlordSends('s1'));
  });
});

describe('a booking repeats the listing and the profile as they are', () => {
  const FIRST = 'https://images.example.test/first.jpg';
  const SECOND = 'https://images.example.test/second.jpg';
  const book = (over = {}) => setDoc(doc(db('s2'), 'bookings', 'bk'), bookingDoc(over));
  const withPhotos = () =>
    arrange((d) => updateDoc(doc(d, 'properties', 'p1'), { photos: [FIRST, SECOND] }));

  it('a forged photo is refused: only the first of the listing, or none when it has none', async () => {
    await assertFails(book({ propertyPhoto: 'https://tracker.example.test/pixel.png' }));
    await withPhotos();
    for (const propertyPhoto of ['https://tracker.example.test/pixel.png', SECOND, '']) {
      await assertFails(book({ propertyPhoto }));
    }
    await assertSucceeds(book({ propertyPhoto: FIRST }));
  });

  it('a listing without photos takes an empty one', async () => {
    await assertSucceeds(book({ propertyPhoto: '' }));
  });

  it('a forged rent is refused', async () => {
    for (const propertyRent of [1, 5999, 6001, 0]) await assertFails(book({ propertyRent }));
    await assertSucceeds(book({ propertyRent: 6000 }));
  });

  it('a forged title is refused', async () => {
    await assertFails(book({ propertyTitle: 'Garden Studio' }));
  });

  it("a forged phone is refused: another number, or another person's", async () => {
    await arrange((d) => updateDoc(doc(d, 'users', 's1'), { phone: '0111111111' }));
    for (const studentPhone of ['0199999999', '0111111111', '0100000000 call me']) {
      await assertFails(book({ studentPhone }));
    }
    await assertSucceeds(book({ studentPhone: '0100000000' }));
  });

  it('the phone may be left empty', async () => {
    await assertSucceeds(book({ studentPhone: '' }));
  });

  it('a profile without a phone books with an empty one only', async () => {
    await arrange(async (d) => {
      const { phone, ...noPhone } = profile('s2', 'student');
      await setDoc(doc(d, 'users', 's2'), noPhone);
    });
    await assertFails(book({ studentPhone: '0100000000' }));
    await assertSucceeds(book({ studentPhone: '' }));
  });

  // Every lookup at once: an active rate limit record, a photo to compare and a phone.
  it('a full booking, a full message and a full number save stay within the lookup limit', async () => {
    await withPhotos();
    await putContact(env, 'll1', 's1');
    await arrange(async (d) => {
      for (const uid of ['s1', 's2', 'll1']) {
        await setDoc(doc(d, 'rateLimits', uid), { blockedUntil: new Date(Date.now() - HOUR) });
      }
    });
    await assertSucceeds(book({ propertyPhoto: FIRST }));
    await assertSucceeds(studentSends());
    await assertSucceeds(landlordSends('s1'));
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'properties', 'p3'), listing('ll1'));
    batch.set(doc(d, 'propertyIds', 'p3'), { landlordId: 'll1' });
    batch.set(phoneOf(d, 'p3'), { phone: PHONE });
    await assertSucceeds(batch.commit());
  });
});
