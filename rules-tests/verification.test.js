// Verification: what an account may submit (Firestore and Storage), who reads the documents, the
// enforcement switch, and each action it gates.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getCountFromServer, getDoc, getDocs, limit, orderBy, query, setDoc, Timestamp, updateDoc,
  where, writeBatch,
} from 'firebase/firestore';
import {
  deleteObject,
  getBytes,
  getDownloadURL,
  getMetadata,
  listAll,
  ref,
  updateMetadata,
  uploadBytes,
} from 'firebase/storage';
import {
  DAY_MS,
  addReviewTx,
  authFor,
  bookingDoc,
  listing,
  makeEnv,
  messageDoc,
  newListing,
  putContact,
  putStay,
  seedBaseline,
  withDb,
} from './helpers.js';

let env;
const db = (uid) => env.authenticatedContext(uid, authFor(uid)).firestore();
const unverified = (uid) =>
  env.authenticatedContext(uid, { ...authFor(uid), email_verified: false }).firestore();
const st = (uid) =>
  (uid ? env.authenticatedContext(uid, authFor(uid)) : env.unauthenticatedContext()).storage();
const unverifiedSt = (uid) =>
  env.authenticatedContext(uid, { ...authFor(uid), email_verified: false }).storage();

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await clearDocuments();
  await seedBaseline(env);
});

// env.clearStorage() removes only the files at the top of the bucket: a document left in a folder
// would make a later upload an overwrite, and its test pass or fail for the wrong reason.
const clearDocuments = () => env.withSecurityRulesDisabled(async (c) => {
  const clear = async (folder) => {
    const { items, prefixes } = await listAll(folder);
    await Promise.all(items.map((item) => deleteObject(item)));
    for (const inner of prefixes) await clear(inner);
  };
  await clear(ref(c.storage(), 'verification_docs'));
});

const put = (path, data) => withDb(env, (d) => setDoc(doc(d, ...path.split('/')), data));
const enforce = (enforced = true) => put('config/verification', { enforced });
const suspend = (uid) =>
  put(`suspensions/${uid}`, { reason: 'Fake listings', adminId: 'admin1', createdAt: Date.now() });
// An expired block adds the most work to a write: the record is looked up and read.
const rateLimit = (uid, ms = -60_000) =>
  put(`rateLimits/${uid}`, { blockedUntil: Timestamp.fromMillis(Date.now() + ms), counters: {} });

// A submission exactly as Verification.toMap writes it.
const submission = (uid = 's1', over = {}) => ({
  role: uid.startsWith('ll') ? 'landlord' : 'student',
  status: 'pending',
  fullName: `User ${uid}`,
  documents: [`verification_docs/${uid}/student-id-1.jpg`],
  note: '',
  submittedAt: Date.now(),
  reviewedAt: 0,
  reviewedBy: '',
  ...over,
});

// A record as an administrator's decision leaves it.
const decided = (uid, status) =>
  submission(uid, {
    status,
    note: status === 'approved' ? '' : 'Please check',
    reviewedAt: Date.now(),
    reviewedBy: 'admin1',
  });
const record = (uid, status) => put(`verifications/${uid}`, decided(uid, status));

const submit = (uid, over) => setDoc(doc(db(uid), 'verifications', uid), submission(uid, over));

describe('verification submission', () => {
  it('a student and a landlord submit one to four documents of their own', async () => {
    await assertSucceeds(submit('s1'));
    await assertSucceeds(submit('ll1', {
      documents: ['a.jpg', 'b.png', 'c.webp', 'd.gif'].map((n) => `verification_docs/ll1/${n}`),
    }));
  });

  it('an account without a record reads that there is none', async () => {
    await assertSucceeds(getDoc(doc(db('s1'), 'verifications', 's1')));
  });

  it('an account cannot approve itself, on a new record or an existing one', async () => {
    for (const over of [
      { status: 'approved' },
      { status: 'approved', reviewedBy: 's1', reviewedAt: Date.now() },
      { reviewedBy: 's1' },
      { reviewedBy: 'admin1' },
      { reviewedAt: Date.now() },
      { note: 'Approved' },
      { status: 'revoked' },
    ]) {
      await assertFails(submit('s1', over));
    }
    for (const status of ['pending', 'resubmit', 'rejected', 'revoked']) {
      await record('s1', status);
      await assertFails(updateDoc(doc(db('s1'), 'verifications', 's1'), { status: 'approved' }));
      await assertFails(submit('s1', { status: 'approved' }));
      await assertFails(setDoc(doc(db('s1'), 'verifications', 's1'), decided('s1', 'approved')));
    }
  });

  it("another user's document cannot be submitted, in any place of the list", async () => {
    const mine = (n) => `verification_docs/s1/${n}.jpg`;
    const theirs = 'verification_docs/s2/student-id-1.jpg';
    for (const documents of [
      [theirs],
      [mine(1), theirs],
      [mine(1), mine(2), theirs],
      [mine(1), mine(2), mine(3), theirs],
    ]) {
      await assertFails(submit('s1', { documents }));
    }
  });

  it('a document path is one plainly named file in the own folder', async () => {
    for (const path of [
      'verification_docs/s1/../s2/id.jpg',
      'verification_docs/s1/..',
      'verification_docs/s1/.hidden.jpg',
      'verification_docs/s1/nested/id.jpg',
      'verification_docs/s1/',
      'verification_docs/s1',
      '/verification_docs/s1/id.jpg',
      'property_photos/s1/id.jpg',
      'verification_docs/s10/id.jpg',
      'verification_docs/s1/a b.jpg',
      'https://example.test/id.jpg',
      'National ID',
      42,
      { path: 'verification_docs/s1/id.jpg' },
    ]) {
      await assertFails(submit('s1', { documents: [path] }));
    }
  });

  it('there is at least one document and at most four', async () => {
    await assertFails(submit('s1', { documents: [] }));
    await assertFails(submit('s1', {
      documents: Array.from({ length: 5 }, (_, i) => `verification_docs/s1/${i}.jpg`),
    }));
    await assertFails(submit('s1', { documents: 'verification_docs/s1/id.jpg' }));
  });

  it('the role and name are the stored ones, the date is now, and no other field fits', async () => {
    await assertFails(submit('s1', { role: 'landlord' }));
    await assertFails(submit('ll1', { role: 'student' }));
    await assertFails(submit('s1', { fullName: 'Someone Else' }));
    await assertFails(submit('s1', { submittedAt: 1 }));
    await assertFails(submit('s1', { submittedAt: Date.now() - 2 * 3600000 }));
    await assertFails(submit('s1', { submittedAt: Date.now() + 2 * 3600000 }));
    await assertFails(submit('s1', { extra: true }));
    const { note, ...missing } = submission('s1');
    await assertFails(setDoc(doc(db('s1'), 'verifications', 's1'), missing));
  });

  it('only the account itself submits, with a verified email and no suspension or block', async () => {
    await assertFails(setDoc(doc(db('s2'), 'verifications', 's1'), submission('s1')));
    await assertFails(setDoc(doc(unverified('s1'), 'verifications', 's1'), submission('s1')));
    await rateLimit('s1', 60_000);
    await assertFails(submit('s1'));
    await rateLimit('s1');
    await suspend('s1');
    await assertFails(submit('s1'));
    await withDb(env, (d) => deleteDoc(doc(d, 'suspensions', 's1')));
    await assertSucceeds(submit('s1'));
  });

  it('a record is not replaced while pending, approved or revoked', async () => {
    for (const status of ['pending', 'approved', 'revoked']) {
      await record('s1', status);
      await assertFails(submit('s1'));
      await assertFails(updateDoc(doc(db('s1'), 'verifications', 's1'), {
        documents: ['verification_docs/s1/new.jpg'],
      }));
    }
  });

  it('after a resubmission request or a rejection the account submits again, once', async () => {
    for (const status of ['resubmit', 'rejected']) {
      await record('s1', status);
      // The administrator's note does not stay on the new submission.
      await assertFails(submit('s1', { note: 'Please check' }));
      await assertSucceeds(submit('s1', { documents: ['verification_docs/s1/new.jpg'] }));
      await assertFails(submit('s1'));
    }
  });

  it('a resubmission is checked like a first one', async () => {
    await record('s1', 'resubmit');
    await assertFails(submit('s1', { documents: ['verification_docs/s2/id.jpg'] }));
    await assertFails(submit('s1', { fullName: 'Someone Else' }));
  });

  it('an expired account submits again, once, and its submission carries no end', async () => {
    await put('verifications/s1', { ...decided('s1', 'expired'), reviewedBy: 'system', expiresAt: Date.now() - 1000 });
    // Nothing of the expired record may come along, merged or written whole.
    await assertFails(submit('s1', { expiresAt: 0 }));
    await assertFails(submit('s1', { expiresAt: Date.now() + DAY_MS }));
    await assertFails(updateDoc(doc(db('s1'), 'verifications', 's1'), {
      status: 'pending', note: '', reviewedBy: '', reviewedAt: 0, submittedAt: Date.now(),
      documents: ['verification_docs/s1/new.jpg'],
    }));
    await assertFails(submit('s1', { documents: ['verification_docs/s2/id.jpg'] }));
    await assertFails(submit('s1', { status: 'approved' }));
    await assertSucceeds(submit('s1', { documents: ['verification_docs/s1/new.jpg'] }));
    await assertFails(submit('s1'));
  });

  it('a first submission carries no end either', async () => {
    for (const expiresAt of [0, Date.now() + DAY_MS]) {
      await assertFails(submit('s1', { expiresAt }));
    }
  });

  it('only the functions mark an approval expired', async () => {
    await record('s1', 'approved');
    for (const who of [db('s1'), db('admin1'), db('s2')]) {
      await assertFails(updateDoc(doc(who, 'verifications', 's1'), { status: 'expired' }));
    }
    await assertFails(setDoc(doc(db('admin1'), 'verifications', 's1'),
      { ...decided('s1', 'expired'), expiresAt: Date.now() - 1000 }));
    await assertFails(setDoc(doc(db('admin1'), 'verifications', 's1'),
      { ...decided('s1', 'expired'), reviewedBy: 'system' }));
  });

  it('an administrator gives an approval an end that is still to come, or none', async () => {
    const write = (status, over) =>
      setDoc(doc(db('admin1'), 'verifications', 's1'), { ...decided('s1', status), ...over });
    await assertSucceeds(write('approved', { expiresAt: Date.now() + 90 * DAY_MS }));
    await assertSucceeds(write('approved', { expiresAt: 0 }));
    await assertSucceeds(write('approved', {}));
    for (const expiresAt of [
      Date.now() - 60_000, 1, -1, Date.now() + 90 * DAY_MS + 0.5, `${Date.now() + DAY_MS}`,
      Timestamp.fromMillis(Date.now() + DAY_MS), null, true,
    ]) {
      await assertFails(write('approved', { expiresAt }));
    }
    // A decision that takes something away keeps or drops the end, but never a wrong type.
    for (const status of ['resubmit', 'rejected', 'revoked']) {
      await assertSucceeds(write(status, { expiresAt: Date.now() - 60_000 }));
      await assertSucceeds(write(status, { expiresAt: 0 }));
      await assertFails(write(status, { expiresAt: -1 }));
      await assertFails(write(status, { expiresAt: 'never' }));
    }
    // Only an administrator writes one.
    await record('s1', 'approved');
    await assertFails(updateDoc(doc(db('s1'), 'verifications', 's1'), { expiresAt: 0 }));
    await assertFails(updateDoc(doc(db('s1'), 'verifications', 's1'), { expiresAt: Date.now() + DAY_MS }));
  });

  it('an administrator approves an expired record again, with a new end', async () => {
    await put('verifications/s1', { ...decided('s1', 'expired'), reviewedBy: 'system', expiresAt: Date.now() - 1000 });
    const admin = doc(db('admin1'), 'verifications', 's1');
    // The end that has passed cannot stay on an approval.
    await assertFails(updateDoc(admin, { status: 'approved', reviewedBy: 'admin1' }));
    await assertSucceeds(updateDoc(admin, {
      status: 'approved', reviewedBy: 'admin1', expiresAt: Date.now() + 90 * DAY_MS,
    }));
  });

  it('a record the daily job changed still takes every later administrator decision', async () => {
    // As the job leaves one: expired by the system, with no document listed any more.
    await put('verifications/s1', {
      ...decided('s1', 'expired'), reviewedBy: 'system', documents: [], expiresAt: Date.now() - 1000,
    });
    await assertSucceeds(setDoc(doc(db('admin1'), 'verifications', 's1'),
      { ...decided('s1', 'approved'), documents: [], expiresAt: Date.now() + DAY_MS }));
    await assertSucceeds(updateDoc(doc(db('admin1'), 'verifications', 's1'), {
      status: 'revoked', note: 'No longer enrolled',
    }));
  });

  it('nobody else reads a record, and its account cannot delete it', async () => {
    await record('s1', 'pending');
    await assertSucceeds(getDoc(doc(db('s1'), 'verifications', 's1')));
    await assertSucceeds(getDoc(doc(db('admin1'), 'verifications', 's1')));
    await assertFails(getDoc(doc(db('s2'), 'verifications', 's1')));
    await assertFails(getDoc(doc(db('ll1'), 'verifications', 's1')));
    await record('s1', 'revoked');
    await assertFails(deleteDoc(doc(db('s1'), 'verifications', 's1')));
  });

  it('an administrator decides on a submission', async () => {
    await assertSucceeds(submit('s1'));
    await assertSucceeds(setDoc(doc(db('admin1'), 'verifications', 's1'), decided('s1', 'approved')));
  });
});

describe('verification documents in Storage', () => {
  const image = { contentType: 'image/jpeg' };
  const bytes = (n = 16) => new Uint8Array(n);
  const EIGHT_MB = 8 * 1024 * 1024;
  const file = (storage, path = 's1/id.jpg') => ref(storage, `verification_docs/${path}`);
  const existing = () =>
    env.withSecurityRulesDisabled((c) => uploadBytes(file(c.storage()), bytes(), image));

  it('a verified account uploads images under 8 MB into its own folder', async () => {
    for (const [name, contentType] of [
      ['a.jpg', 'image/jpeg'], ['b.png', 'image/png'], ['c.webp', 'image/webp'], ['d.gif', 'image/gif'],
    ]) {
      await assertSucceeds(uploadBytes(file(st('s1'), `s1/${name}`), bytes(), { contentType }));
    }
    await assertSucceeds(uploadBytes(file(st('ll1'), 'll1/id.jpg'), bytes(EIGHT_MB - 1), image));
  });

  it('large files and other content types are refused', async () => {
    await assertFails(uploadBytes(file(st('s1'), 's1/big.jpg'), bytes(EIGHT_MB), image));
    for (const contentType of ['image/svg+xml', 'application/pdf', 'text/html', 'application/octet-stream']) {
      await assertFails(uploadBytes(file(st('s1')), bytes(), { contentType }));
    }
  });

  it('nobody uploads into another folder, unverified, signed out, or under an odd name', async () => {
    await assertFails(uploadBytes(file(st('s2')), bytes(), image));
    await assertFails(uploadBytes(file(st('admin1')), bytes(), image));
    await assertFails(uploadBytes(file(unverifiedSt('s1')), bytes(), image));
    await assertFails(uploadBytes(file(st()), bytes(), image));
    await assertFails(uploadBytes(file(st('s1'), 's1/nested/id.jpg'), bytes(), image));
    await assertFails(uploadBytes(file(st('s1'), 's1/.hidden.jpg'), bytes(), image));
    await assertFails(uploadBytes(file(st('s1'), 's1/a b.jpg'), bytes(), image));
  });

  it('an account without a profile, or a suspended one, uploads nothing', async () => {
    await assertFails(uploadBytes(file(st('gone'), 'gone/id.jpg'), bytes(), image));
    await suspend('s1');
    await assertFails(uploadBytes(file(st('s1')), bytes(), image));
    await withDb(env, (d) => deleteDoc(doc(d, 'suspensions', 's1')));
    await assertSucceeds(uploadBytes(file(st('s1')), bytes(), image));
  });

  it('a file is never overwritten or changed', async () => {
    await existing();
    await assertFails(uploadBytes(file(st('s1')), bytes(8), image));
    await assertFails(uploadBytes(file(st('admin1')), bytes(8), image));
    await assertFails(updateMetadata(file(st('s1')), { contentType: 'image/png' }));
    await assertFails(updateMetadata(file(st('admin1')), { customMetadata: { a: 'b' } }));
  });

  it('no client deletes a file', async () => {
    await existing();
    await assertFails(deleteObject(file(st('s1'))));
    await assertFails(deleteObject(file(st('admin1'))));
  });

  it('only a verified administrator reads a file', async () => {
    await existing();
    await assertSucceeds(getBytes(file(st('admin1'))));
    // Not its owner, not another account (whose uid is in the path or not), not signed out.
    for (const who of [st('s1'), st('s2'), st('ll1'), st(), unverifiedSt('admin1')]) {
      await assertFails(getBytes(file(who)));
      await assertFails(getMetadata(file(who)));
      await assertFails(getDownloadURL(file(who)));
    }
  });
});

describe('the enforcement switch', () => {
  const config = (database) => doc(database, 'config', 'verification');

  it('signed-in accounts read it; signed out ones do not', async () => {
    await assertSucceeds(getDoc(config(db('s1'))));
    await enforce();
    await assertSucceeds(getDoc(config(db('ll1'))));
    await assertSucceeds(getDoc(config(unverified('s2'))));
    await assertFails(getDoc(config(env.unauthenticatedContext().firestore())));
  });

  it('only an administrator turns it on and off, with a boolean and nothing else', async () => {
    for (const who of [db('s1'), db('ll1'), unverified('admin1')]) {
      await assertFails(setDoc(config(who), { enforced: true }));
    }
    await assertSucceeds(setDoc(config(db('admin1')), { enforced: true }));
    await assertFails(setDoc(config(db('s1')), { enforced: false }));
    await assertFails(deleteDoc(config(db('s1'))));
    await assertSucceeds(setDoc(config(db('admin1')), { enforced: false }));
    await assertFails(setDoc(config(db('admin1')), { enforced: 'yes' }));
    await assertFails(setDoc(config(db('admin1')), { enforced: true, extra: 1 }));
    await assertFails(setDoc(config(db('admin1')), {}));
    await assertFails(deleteDoc(config(db('admin1'))));
    await assertFails(setDoc(doc(db('admin1'), 'config', 'other'), { enforced: true }));
  });
});

// Every gated action, each by the account that performs it. `prepare` arranges what the action
// needs besides approval; every writer also has an expired block, the most lookups a write makes.
const gated = {
  'publishing a listing': {
    uid: 'll1',
    act: () => newListing(db('ll1'), 'p9', listing('ll1')),
  },
  'a visit request': {
    uid: 's2',
    act: () => setDoc(doc(db('s2'), 'bookings', 'new'), bookingDoc()),
  },
  'a move-in request': {
    uid: 's2',
    act: () => setDoc(doc(db('s2'), 'bookings', 'new'),
      bookingDoc({ kind: 'booking', timeSlot: 'Move-in', durationMonths: 9 })),
  },
  "a student's message": {
    uid: 's1',
    act: () => setDoc(doc(db('s1'), 'messages', 'm1'), messageDoc()),
  },
  // The most lookups of any gated write: the listing and the contact as well.
  "a landlord's reply": {
    uid: 'll1',
    prepare: () => putContact(env, 'll1', 's1'),
    act: () => setDoc(doc(db('ll1'), 'messages', 'm2'), messageDoc({
      senderId: 'll1', senderName: 'User ll1', receiverId: 's1', receiverName: 'User s1', participants: ['ll1', 's1'],
      threadId: 'p1__ll1__s1',
    })),
  },
  'a review': {
    uid: 's1',
    prepare: () => putStay(env, 's1'),
    act: () => addReviewTx(db('s1'), 's1', 'p1', 4),
  },
};

describe('enforcement', () => {
  for (const [what, { uid, prepare, act }] of Object.entries(gated)) {
    const arrange = async () => {
      await prepare?.();
      await rateLimit(uid);
    };

    it(`${what} needs no record while enforcement was never turned on`, async () => {
      await arrange();
      await assertSucceeds(act());
    });

    it(`${what} needs no record while enforcement is off`, async () => {
      await arrange();
      await enforce(false);
      await assertSucceeds(act());
    });

    it(`${what} is refused without an approved record while enforcement is on`, async () => {
      await arrange();
      await enforce();
      await assertFails(act());
      for (const status of ['pending', 'resubmit', 'rejected', 'revoked', 'expired']) {
        await record(uid, status);
        await assertFails(act());
      }
      // Someone else's approval does not count.
      await record(uid === 's1' ? 's2' : 's1', 'approved');
      await assertFails(act());
    });

    it(`${what} is allowed with an approved record while enforcement is on`, async () => {
      await arrange();
      await enforce();
      await record(uid, 'approved');
      await assertSucceeds(act());
    });

    // Before the daily job has marked it: the record still says approved.
    it(`${what} is refused once the approval has lapsed`, async () => {
      await arrange();
      await enforce();
      for (const expiresAt of [Date.now() - 1000, 1]) {
        await put(`verifications/${uid}`, { ...decided(uid, 'approved'), expiresAt });
        await assertFails(act());
      }
    });

    it(`${what} is allowed while the approval has not reached its end, or has none`, async () => {
      await arrange();
      await enforce();
      await put(`verifications/${uid}`, { ...decided(uid, 'approved'), expiresAt: Date.now() + DAY_MS });
      await assertSucceeds(act());
    });

    it(`${what} needs no unexpired approval while enforcement is off`, async () => {
      await arrange();
      await enforce(false);
      await put(`verifications/${uid}`, { ...decided(uid, 'approved'), expiresAt: Date.now() - 1000 });
      await assertSucceeds(act());
    });
  }

  it('an approval with an end of 0 has none', async () => {
    await rateLimit('s2');
    await enforce();
    await put('verifications/s2', { ...decided('s2', 'approved'), expiresAt: 0 });
    await assertSucceeds(gated['a visit request'].act());
  });

  it('the largest listing is published with its phone while enforcement is on', async () => {
    await rateLimit('ll1');
    await enforce();
    // With an end still to come: the most the check evaluates.
    await put('verifications/ll1', { ...decided('ll1', 'approved'), expiresAt: Date.now() + DAY_MS });
    const long = (n) => 'x'.repeat(n);
    // As the app saves it: the listing, its registry doc and its phone, in one batch.
    const d = db('ll1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'propertyIds', 'big'), { landlordId: 'll1' });
    batch.set(doc(d, 'properties', 'big', 'private', 'contact'), { phone: '0111111111' });
    batch.set(doc(d, 'properties', 'big'), listing('ll1', {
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
      nearbyServices: Array(3).fill({ name: long(180), type: 'transport', distance: '200 m' }),
    }));
    await assertSucceeds(batch.commit());
  });

  it('only new things are gated: edits, answers and cancellations go on', async () => {
    await put('messages/old', messageDoc({ createdAt: Date.now() - DAY_MS }));
    await enforce();
    await assertSucceeds(updateDoc(doc(db('ll1'), 'properties', 'p1'), { title: 'Renamed' }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'messages', 'old'), { read: true }));
    await assertSucceeds(updateDoc(doc(db('ll1'), 'bookings', 'b1'), { status: 'Accepted', updatedBy: 'll1' }));
    await assertSucceeds(updateDoc(doc(db('s1'), 'bookings', 'b1'), { status: 'Cancelled', updatedBy: 's1' }));
  });
});

describe('the private phone number and a block', () => {
  const phone = (uid) => getDoc(doc(db(uid), 'properties', 'p1', 'private', 'contact'));
  beforeEach(() => put('properties/p1/private/contact', { phone: '0111111111' }));

  it('a student the landlord blocked no longer reads the number, stay or not', async () => {
    await assertSucceeds(phone('s1'));
    await put('users/ll1/blocked/s1', { name: 'User s1', createdAt: Date.now() });
    await assertFails(phone('s1'));
    // The block is that student's alone, and the owner and an administrator still read it.
    await assertSucceeds(phone('s2'));
    await assertSucceeds(phone('ll1'));
    await assertSucceeds(phone('admin1'));
    await withDb(env, (d) => deleteDoc(doc(d, 'users', 'll1', 'blocked', 's1')));
    await assertSucceeds(phone('s1'));
  });

  it("another landlord's block changes nothing", async () => {
    await put('users/ll2/blocked/s1', { name: 'User s1', createdAt: Date.now() });
    await assertSucceeds(phone('s1'));
  });
});

describe('what the paged review queue and a refused write read', () => {
  const queue = (d, status, direction) =>
    query(collection(d, 'verifications'), where('status', '==', status), orderBy('submittedAt', direction), limit(50));

  it('an administrator pages and counts the records of each status; nobody else does', async () => {
    await record('s1', 'approved');
    await put('verifications/ll1', submission('ll1'));
    for (const [status, direction] of [['pending', 'asc'], ['approved', 'desc'], ['expired', 'desc']]) {
      await assertSucceeds(getDocs(queue(db('admin1'), status, direction)));
      await assertSucceeds(
        getCountFromServer(query(collection(db('admin1'), 'verifications'), where('status', '==', status))));
      await assertFails(getDocs(queue(db('s1'), status, direction)));
      await assertFails(
        getCountFromServer(query(collection(db('s1'), 'verifications'), where('status', '==', status))));
    }
  });

  it('an account reads its own suspension and rate-limit record, present or not, and no other', async () => {
    for (const path of ['suspensions', 'rateLimits']) {
      await assertSucceeds(getDoc(doc(db('s1'), path, 's1')));
      await assertFails(getDoc(doc(db('s1'), path, 'll1')));
    }
    await suspend('s1');
    await rateLimit('s1', 60_000);
    for (const path of ['suspensions', 'rateLimits']) {
      await assertSucceeds(getDoc(doc(db('s1'), path, 's1')));
      await assertFails(getDoc(doc(db('ll1'), path, 's1')));
    }
  });
});
