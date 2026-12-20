'use strict';

// The writes behind the account-deletion and listing-removal triggers. Every step is safe to run
// again: queries find only what is still there, and a retry repeats the same changes. Queries are
// paged and read only the fields they use, so a large account finishes within the function's limits.

const { FieldPath, FieldValue } = require('firebase-admin/firestore');
const { chunk, bookingPatch, messagePatch, reviewPatch } = require('./account');
const { ACTIVE } = require('./booking');
const { safeId } = require('./events');
const { syncIdentity } = require('./identity');
const { followNameInConversations, followListingInConversations } = require('./conversations');
const { removeReplyTimes } = require('./reply-times');
const { removeEmailCode } = require('./email-code');
const { emptyFridgesOf, forgetInCases, forgetInChores } = require('./household');

const ALREADY_EXISTS = 6; // gRPC status code
const PAGE = 200; // documents read per query page
const LISTING_BATCH = 20; // listings removed per round: each removal runs its own trigger

/**
 * Applies `ops` in batches of at most 450. Each op is { ref, patch } (an update) or { ref, remove: true }.
 */
async function writeAll(db, ops) {
  for (const group of chunk(ops)) {
    const batch = db.batch();
    for (const op of group) {
      if (op.remove) batch.delete(op.ref);
      else batch.update(op.ref, op.patch);
    }
    await batch.commit();
  }
}

/**
 * Calls `handle(docs)` for each page of `query`, `size` documents at a time, reading only `fields`.
 * Each page starts after the last document of the page before, so nothing is read twice.
 */
async function eachPage(query, fields, size, handle) {
  let last = null;
  for (;;) {
    let page = query.select(...fields).orderBy(FieldPath.documentId()).limit(size);
    if (last) page = page.startAfter(last);
    const { docs } = await page.get();
    if (docs.length === 0) return;
    await handle(docs);
    if (docs.length < size) return;
    last = docs[docs.length - 1];
  }
}

/** The ops that change each document, leaving out those whose patch is null (already done). */
const patchOps = (docs, patchOf) =>
  docs.map((d) => ({ ref: d.ref, patch: patchOf(d) })).filter((op) => op.patch);

/** Creates `ref` with `data` unless it exists; a retry finds it and does nothing. */
async function createOnce(ref, data) {
  try {
    await ref.create(data);
  } catch (err) {
    if (err.code !== ALREADY_EXISTS) throw err;
  }
}

/** Listing ids are path segments: only plain strings are used. */
const listingIds = (list) =>
  Array.isArray(list) ? list.filter((id) => typeof id === 'string' && id !== '' && !id.includes('/')) : [];

/**
 * Removes the person's favorite marker on a listing and the one count it added, if the marker is
 * still there. A repeat finds no marker and changes nothing.
 */
async function unfavorite(db, pid, uid) {
  const marker = db.doc(`properties/${pid}/favoritedBy/${uid}`);
  const listing = db.doc(`properties/${pid}`);
  await db.runTransaction(async (tx) => {
    if (!(await tx.get(marker)).exists) return;
    const snap = await tx.get(listing);
    tx.delete(marker);
    if (snap.exists) {
      const count = Number(snap.get('favoritesCount')) || 0;
      tx.update(listing, { favoritesCount: Math.max(0, count - 1) });
    }
  });
}

/** The roles a profile may name (the rules' list). */
const ROLES = ['student', 'landlord'];

/**
 * Anonymises a deleted person's records and removes what is theirs alone: everything a deletion
 * does happens here, since the app only deletes the login. `bucket` is the
 * Storage bucket of the photos and verification documents. The person's review markers and
 * rate-limit record are kept, as are reports on messages, reviews and booking requests, with the ids
 * and the copied text (a request's notes): they are the evidence an administrator acts on.
 *
 * The profile is deleted early, before the rest: a token that is still valid can then do no more
 * profile-gated writes. Its favorites are kept on deletedAccounts/{uid} first, so a retry still has
 * them, and its role on roles/{uid}, which stays.
 *
 * `tell({ noticeId, bookingId, recipient, actor, booking })` is called for each open request before
 * it is cancelled, to tell the other party. A retry may call it again for the same request, with
 * the same notice id: it must send one id only once.
 */
async function eraseAccount(db, bucket, uid, tell = async () => {}) {
  // Written first: while it exists the profile cannot be created again (see the users rule).
  const marker = db.doc(`deletedAccounts/${uid}`);
  await createOnce(marker, { deletedAt: Date.now() });

  const profile = db.doc(`users/${uid}`);
  const snap = await profile.get();
  if (snap.exists) {
    await marker.set({ favorites: listingIds(snap.get('favorites')) }, { merge: true });
    // Roles are never deleted, so the role of a deleted account stays fixed.
    const role = snap.get('role');
    if (ROLES.includes(role)) await createOnce(db.doc(`roles/${uid}`), { role });
    await profile.delete();
  }
  // What landlords see of a student goes at once; none is written for a deleted account
  // (lib/student-cards.js).
  await db.doc(`studentCards/${uid}`).delete();
  // What they last said they were doing in a roommate home (lib/household.js).
  await db.doc(`homeStatus/${uid}`).delete();
  // And what they listed in a shared fridge.
  await emptyFridgesOf(db, uid);
  await forgetInCases(db, uid);
  await forgetInChores(db, uid);
  const favorites = listingIds((await marker.get()).get('favorites'));
  for (const pid of favorites) await unfavorite(db, pid, uid);

  await eachPage(db.collection('reviews').where('userId', '==', uid), ['userName', 'userAvatarUrl'], PAGE, async (docs) => {
    await writeAll(db, patchOps(docs, (d) => reviewPatch(d.data())));
  });

  // The other party of each booking keeps the booking, but not the notices that name this person.
  const counterparts = new Set();
  for (const [field, other] of [['studentId', 'landlordId'], ['landlordId', 'studentId']]) {
    const fields = [
      'studentId', 'landlordId', 'status', 'studentName', 'studentPhone', 'notes', 'propertyId', 'propertyTitle',
      'date', 'timeSlot',
    ];
    await eachPage(db.collection('bookings').where(field, '==', uid), fields, PAGE, async (docs) => {
      const ops = [];
      for (const d of docs) {
        const b = d.data();
        const peer = b[other];
        if (typeof peer === 'string' && peer !== '' && peer !== uid) {
          counterparts.add(peer);
          // One id for each request, however often this runs.
          const noticeId = `erased_${uid}_${d.id}`;
          await removeNotices(db, peer, d.id, safeId(noticeId));
          // Told before the cancellation: a failure in between leaves the request open for the retry.
          if (ACTIVE.includes(b.status)) {
            await tell({ noticeId, bookingId: d.id, recipient: peer, actor: uid, booking: b });
          }
        }
        const patch = bookingPatch(b, uid);
        if (patch) ops.push({ ref: d.ref, patch });
      }
      await writeAll(db, ops);
    });
  }

  // Stays and contacts name the person, as student or landlord. The open bookings are cancelled by
  // now, so no accept can write a stay again, and no contact is written for a deleted account
  // (lib/contacts.js).
  // What the person wrote to support, with the answers.
  await eachPage(db.collection('supportTickets').where('userId', '==', uid), ['userId'], PAGE, async (docs) => {
    for (const d of docs) await db.recursiveDelete(d.ref);
  });

  for (const collection of ['stays', 'contacts']) {
    for (const field of ['studentId', 'landlordId']) {
      await eachPage(db.collection(collection).where(field, '==', uid), [field], PAGE, (docs) =>
        writeAll(db, docs.map((d) => ({ ref: d.ref, remove: true }))),
      );
    }
  }

  const messageFields = ['senderId', 'receiverId', 'senderName', 'receiverName'];
  for (const field of ['senderId', 'receiverId']) {
    await eachPage(db.collection('messages').where(field, '==', uid), messageFields, PAGE, async (docs) => {
      for (const d of docs) {
        const m = d.data();
        const peer = m.senderId === uid ? m.receiverId : m.senderId;
        if (typeof peer === 'string' && peer !== '' && peer !== uid) counterparts.add(peer);
      }
      await writeAll(db, patchOps(docs, (d) => messagePatch(d.data(), uid)));
    });
  }

  // The conversation records name this person too (lib/conversations.js).
  await followNameInConversations(db, uid);

  // A person who blocked this one keeps this name in their block list: blank it.
  for (const peer of counterparts) {
    const blocked = db.doc(`users/${peer}/blocked/${uid}`);
    const block = await blocked.get();
    if (block.exists && block.get('name')) await blocked.update({ name: '' });
  }

  // The listings go too; their own removal trigger clears what hangs off them. Each id is reserved
  // first, so it cannot be taken again once the listing is gone. The phone number goes with the
  // listing here, rather than waiting for that trigger.
  await eachPage(db.collection('properties').where('landlordId', '==', uid), ['landlordId'], LISTING_BATCH, async (docs) => {
    for (const d of docs) await createOnce(db.doc(`propertyIds/${d.id}`), { landlordId: uid });
    await writeAll(db, docs.flatMap((d) => [
      { ref: db.doc(`properties/${d.id}/private/contact`), remove: true },
      { ref: d.ref, remove: true },
    ]));
  });

  await bucket.deleteFiles({ prefix: `property_photos/${uid}/`, force: true });
  // Identity documents. The profile is gone, so storage.rules accepts no new ones.
  await bucket.deleteFiles({ prefix: `verification_docs/${uid}/`, force: true });
  // The approval record names the person; a suspension means nothing once the account is gone.
  await db.doc(`verifications/${uid}`).delete();
  // The account leaves every phone and document fingerprint, and the warnings that name it: the
  // deletion record written above is what removes them all (lib/identity.js).
  await syncIdentity(db, bucket, uid, { all: true });
  // Which listings counted this person's requests (lib/daily.js). The counts stay.
  await eachPage(db.collection('listingRequesters').where('studentId', '==', uid), ['studentId'], PAGE, (docs) =>
    writeAll(db, docs.map((d) => ({ ref: d.ref, remove: true }))),
  );
  await db.doc(`suspensions/${uid}`).delete();
  await db.doc(`assistantUsage/${uid}`).delete();
  // The plan record goes with the account; orders and promotions are kept for accounting (ids and amounts only).
  await db.doc(`landlordBilling/${uid}`).delete();
  // The email verification code, which holds the address (lib/email-code.js).
  await removeEmailCode(db, uid);
  // A landlord's reply times (lib/reply-times.js). None is written for a deleted account.
  await removeReplyTimes(db, uid);
  await db.recursiveDelete(db.doc(`users/${uid}`));
}

/**
 * Deletes the inbox entries of `peer` that belong to one booking (they name the person who left),
 * except the entry `keep`: the notice that the booking was cancelled for that reason.
 */
async function removeNotices(db, peer, bookingId, keep) {
  await eachPage(
    db.collection(`users/${peer}/notifications`).where('bookingId', '==', bookingId),
    ['bookingId'],
    PAGE,
    (docs) => writeAll(db, docs.filter((d) => d.id !== keep).map((d) => ({ ref: d.ref, remove: true }))),
  );
}

/**
 * Cancels the pending and accepted bookings of a deleted listing, calling `tell(bookingId, booking)`
 * for each. The notice comes first: a failure before the cancellation leaves the booking open for
 * the retry, so `tell` must send one booking's notice only once. Does nothing when a listing with
 * this id exists again.
 */
async function cancelListingBookings(db, id, tell) {
  if ((await db.doc(`properties/${id}`).get()).exists) return;
  // Cancelled bookings leave the query, so each round reads the next ones.
  const open = db.collection('bookings').where('propertyId', '==', id).where('status', 'in', ACTIVE).limit(PAGE);
  for (;;) {
    const { docs } = await open.get();
    for (const d of docs) {
      await tell(d.id, d.data());
      await db.runTransaction(async (tx) => {
        const current = await tx.get(d.ref);
        // One closed in the meantime keeps who closed it.
        if (!current.exists || !ACTIVE.includes(current.get('status'))) return;
        tx.update(d.ref, { status: 'Cancelled', updatedBy: 'system' });
      });
    }
    if (docs.length < PAGE) return;
  }
}

/**
 * Removes the reports on a review that is gone. Judged from what is stored now, not from the event
 * that asked: a review id is taken again by its author's next review, so a report stays only while
 * the stored review still has the author and comment it names. A repeat, or a run that comes late,
 * therefore leaves the reports on a newer review.
 */
async function removeReviewReports(db, reviewId) {
  const review = db.doc(`reviews/${reviewId}`);
  const reports = db.collection('reviewReports').where('reviewId', '==', reviewId);
  await eachPage(reports, ['reviewId'], PAGE, (docs) =>
    db.runTransaction(async (tx) => {
      const current = await tx.get(review);
      const found = await Promise.all(docs.map((d) => tx.get(d.ref)));
      for (const report of found) {
        const about =
          current.exists &&
          current.get('userId') === report.get('authorId') &&
          current.get('comment') === report.get('text');
        if (report.exists && !about) tx.delete(report.ref);
      }
    }),
  );
}

/**
 * Removes what hangs off a deleted listing: its reviews and the reports on them, the stays at it, its
 * subcollections (the phone number and the daily figures among them), and the favorites of students
 * who saved it. The listing itself is already gone, and its id stays reserved. Contacts are between
 * two people, not about a listing, so they stay; so do conversations about it, whose records are
 * marked. Does nothing when a listing with this id exists again.
 */
async function removeListingRecords(db, id) {
  if ((await db.doc(`properties/${id}`).get()).exists) return;
  for (const collection of ['reviews', 'reviewReports', 'stays', 'listingRequesters']) {
    await eachPage(db.collection(collection).where('propertyId', '==', id), ['propertyId'], PAGE, (docs) =>
      writeAll(db, docs.map((d) => ({ ref: d.ref, remove: true }))),
    );
  }
  // The daily figures name the landlord; a deleted account's go this way, with its listings.
  for (const sub of ['favoritedBy', 'private', 'reviewers', 'viewedBy', 'dailyStats']) {
    await db.recursiveDelete(db.collection(`properties/${id}/${sub}`));
  }
  // The walking routes kept for it (lib/route.js).
  await db.recursiveDelete(db.collection(`routeCache/${id}/campuses`));
  await eachPage(db.collection('users').where('favorites', 'array-contains', id), ['favorites'], PAGE, (docs) =>
    writeAll(db, docs.map((d) => ({ ref: d.ref, patch: { favorites: FieldValue.arrayRemove(id) } }))),
  );
  await followListingInConversations(db, id);
}

module.exports = {
  eraseAccount,
  cancelListingBookings,
  removeReviewReports,
  removeListingRecords,
  eachPage,
  writeAll,
};
