'use strict';

// A listing's figures by day, properties/{id}/dailyStats/{yyyyMMdd} (the Cairo date):
// { landlordId, views, saves, requests, accepted }. Written only here, and each thing is counted
// once however often its event is delivered (see lib/events.js). A day is the one on which the
// thing happened, however late its event is handled. Nothing is written for a listing that is
// gone; the figures are removed with the listing (lib/erase.js).
//
// The listing's own requestsCount counts students, not requests: listingRequesters/{propertyId__uid}
// ({ propertyId, studentId }, written and read only by the functions) says a student has been
// counted, so asking, cancelling and asking again adds nothing. It goes with the listing or the
// account.

const { FieldValue, Timestamp } = require('firebase-admin/firestore');
const { markerRef, newMarker } = require('./events');
const { cairoToday } = require('./booking');

const FIGURES = ['views', 'saves', 'requests', 'accepted'];

// How long a booking's accept is remembered: it can be rescheduled and accepted again weeks or
// months after the first time.
const ACCEPT_TTL_MS = 400 * 24 * 60 * 60 * 1000;

/** The id of the figures of the Cairo day of `atMs`. */
const dayId = (atMs) => cairoToday(atMs).replaceAll('-', '');

/** Where it is recorded that a listing's requestsCount has counted a student. */
const requesterRef = (db, propertyId, uid) => db.doc(`listingRequesters/${propertyId}__${uid}`);

/** In `tx`, adds one to `figure` of the listing (a snapshot); a new day gets every figure. */
function addOne(db, tx, listing, figure, day) {
  const counts = Object.fromEntries(FIGURES.map((f) => [f, FieldValue.increment(f === figure ? 1 : 0)]));
  tx.set(
    db.doc(`properties/${listing.id}/dailyStats/${day}`),
    { landlordId: listing.get('landlordId'), ...counts },
    { merge: true },
  );
}

/**
 * Counts one `figure` unless the record rateLimits/{uid}/events/{key} says it has been, and keeps
 * a new record for `ttlMs` (events.js's own time when left out). Returns whether it counted now.
 */
async function countOnce(db, { propertyId, figure, day, uid, key, ttlMs }) {
  const marker = markerRef(db, uid, key);
  const listingRef = db.doc(`properties/${propertyId}`);
  return db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return false;
    const listing = await tx.get(listingRef);
    // The students who have asked about the listing, beside its views and favourites:
    // recommendations weigh the three, and students cannot read the figures by day. A deleted
    // account is not recorded again.
    let first = false;
    if (listing.exists && figure === 'requests') {
      const [counted, deleted] = await tx.getAll(
        requesterRef(db, propertyId, uid),
        db.doc(`deletedAccounts/${uid}`),
      );
      first = !counted.exists && !deleted.exists;
    }
    if (listing.exists) {
      addOne(db, tx, listing, figure, day);
      if (first) {
        tx.set(requesterRef(db, propertyId, uid), { propertyId, studentId: uid });
        tx.update(listingRef, { requestsCount: FieldValue.increment(1) });
      }
    }
    const record = newMarker({ done: true }, Date.now());
    if (ttlMs) record.expireAt = Timestamp.fromMillis(Date.now() + ttlMs);
    tx.set(marker, record);
    return listing.exists;
  });
}

/** A view: `uid` opened the listing for the first time (its view marker was created). */
function countView(db, { propertyId, uid, eventId, atMs }) {
  return countOnce(db, { propertyId, figure: 'views', day: dayId(atMs), uid, key: `${eventId}_daily` });
}

/**
 * A save by `uid`. The record is of the listing and the day, not of the event: saving, removing and
 * saving again counts once a day, and removing a save takes nothing back.
 */
function countSave(db, { propertyId, uid, atMs }) {
  const day = dayId(atMs);
  return countOnce(db, { propertyId, figure: 'saves', day, uid, key: `save_${propertyId}_${day}` });
}

/** A request of student `uid` that passed its checks. */
function countRequest(db, { propertyId, uid, eventId, atMs }) {
  return countOnce(db, { propertyId, figure: 'requests', day: dayId(atMs), uid, key: `${eventId}_daily` });
}

/**
 * An accept of booking `bookingId` of student `uid`. The record is of the booking, not of the event:
 * rescheduled and accepted again, it counts once. It is kept beside the booking, which must not be
 * written for this: when an accepted visit was last written decides who holds its time slot
 * (lib/capacity.js).
 */
function countAcceptance(db, { propertyId, bookingId, uid, atMs }) {
  return countOnce(db, {
    propertyId,
    figure: 'accepted',
    day: dayId(atMs),
    uid,
    key: `accepted_${bookingId}`,
    ttlMs: ACCEPT_TTL_MS,
  });
}

module.exports = { FIGURES, dayId, requesterRef, countView, countSave, countRequest, countAcceptance };
