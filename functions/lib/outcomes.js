'use strict';

// The checks that follow the rate limit on a new document. Each is decided once: the first run
// acts and stores the outcome with the event's record, and a repeat only reads it, so that it
// never judges the same write again against newer data.

const { validateBooking, ACTIVE } = require('./booking');
const { exceedsCap } = require('./listing');
const { markerRef, newMarker, isSameWrite } = require('./events');
const { precedes } = require('./order');

/**
 * Validates a new booking, cancelling an invalid one. `booking` is the document as created.
 * Returns { result: 'valid' }, { result: 'invalid', reason } (now cancelled), or
 * { result: 'skipped' } when it is invalid but has since changed or gone, so nothing is said.
 */
async function decideBooking(db, { eventId, ref, createTime, booking, today, minutes }) {
  const marker = markerRef(db, booking.studentId, eventId);
  return db.runTransaction(async (tx) => {
    const stored = (await tx.get(marker)).get('outcome');
    if (stored) return stored;
    const current = await tx.get(ref);
    const listing = await tx.get(db.doc(`properties/${booking.propertyId}`));
    // Only active requests can clash, and only those made before this one: of two requests made
    // at once, the later is cancelled and the earlier stands, so neither cancels the other.
    const sameListing = await tx.get(
      db
        .collection('bookings')
        .where('studentId', '==', booking.studentId)
        .where('propertyId', '==', booking.propertyId)
        .where('status', 'in', ACTIVE),
    );
    const earlier = sameListing.docs.filter((d) =>
      precedes({ id: d.id, createTime: d.createTime }, { id: ref.id, createTime }),
    );
    const verdict = validateBooking({
      booking: { id: ref.id, ...booking },
      listing: listing.exists ? listing.data() : null,
      others: earlier.map((d) => ({ id: d.id, ...d.data() })),
      today,
      minutes,
    });
    let outcome = { result: 'valid' };
    if (!verdict.ok) {
      const untouched =
        isSameWrite(current, createTime) &&
        current.get('status') === 'Pending' &&
        current.get('updatedBy') === booking.studentId;
      if (untouched) {
        tx.update(ref, { status: 'Cancelled', updatedBy: 'system' });
        outcome = { result: 'invalid', reason: verdict.reason };
      } else {
        outcome = { result: 'skipped' };
      }
    }
    tx.set(marker, { outcome }, { merge: true });
    return outcome;
  });
}

/**
 * Validates a student's reschedule like a new request, cancelling an invalid one. `booking` is the
 * document as the student left it. Returns as decideBooking does; 'skipped' means it has changed
 * again since, and that change decides. A listing hidden from students (lib/visibility.js) takes no
 * reschedule: reason 'unavailable'. A new request for one is refused by the rules.
 */
async function decideReschedule(db, { eventId, ref, booking, today, minutes }) {
  // A record of its own: the event's plain record belongs to the edit limit (lib/enforce.js).
  const marker = markerRef(db, booking.studentId, `${eventId}_reschedule`);
  return db.runTransaction(async (tx) => {
    const stored = (await tx.get(marker)).get('outcome');
    if (stored) return stored;
    const current = await tx.get(ref);
    const listing = await tx.get(db.doc(`properties/${booking.propertyId}`));
    const sameListing = await tx.get(
      db
        .collection('bookings')
        .where('studentId', '==', booking.studentId)
        .where('propertyId', '==', booking.propertyId)
        .where('status', 'in', ACTIVE),
    );
    const unchanged =
      current.exists &&
      ['status', 'date', 'timeSlot', 'updatedBy'].every((key) => current.get(key) === booking[key]);
    let outcome = { result: 'skipped' };
    if (unchanged) {
      // A request made later and still pending does not count: its own check cancels it.
      const self = { id: ref.id, createTime: current.createTime };
      const others = sameListing.docs.filter(
        (d) =>
          d.id !== ref.id &&
          (d.get('status') === 'Accepted' || precedes({ id: d.id, createTime: d.createTime }, self)),
      );
      const verdict =
        listing.exists && listing.get('hidden') === true
          ? { ok: false, reason: 'unavailable' }
          : validateBooking({
              booking: { id: ref.id, ...current.data() },
              listing: listing.exists ? listing.data() : null,
              others: others.map((d) => ({ id: d.id, ...d.data() })),
              today,
              minutes,
            });
      outcome = { result: 'valid' };
      if (!verdict.ok) {
        tx.update(ref, { status: 'Cancelled', updatedBy: 'system' });
        outcome = { result: 'invalid', reason: verdict.reason };
      }
    }
    tx.set(marker, newMarker({ outcome }, Date.now()), { merge: true });
    return outcome;
  });
}

/**
 * Applies the per-landlord cap to a new listing. Returns { result: 'published' },
 * { result: 'limit' } (now deleted), or { result: 'skipped' } when it was already gone.
 */
async function decideListing(db, { uid, eventId, ref, createTime }) {
  const marker = markerRef(db, uid, eventId);
  return db.runTransaction(async (tx) => {
    const stored = (await tx.get(marker)).get('outcome');
    if (stored) return stored;
    // The listing is beyond the cap only if more than the cap were created before it, so of
    // several creates at once the newest ones are removed and the first ones stay.
    const siblings = await tx.get(db.collection('properties').where('landlordId', '==', uid));
    const current = await tx.get(ref);
    const self = { id: ref.id, createTime };
    const earlier = siblings.docs.filter((d) => precedes({ id: d.id, createTime: d.createTime }, self));
    let result = 'published';
    if (exceedsCap(earlier.length + 1)) {
      result = isSameWrite(current, createTime) ? 'limit' : 'skipped';
      if (result === 'limit') tx.delete(ref);
    }
    const outcome = { result };
    tx.set(marker, { outcome }, { merge: true });
    return outcome;
  });
}

/**
 * The listing's title and the student's name as stored, for the notices about a booking: what the
 * booking itself says about them was typed by its creator. A missing record gives ''.
 */
async function bookingNames(db, { propertyId, studentId }) {
  const [listing, student] = await Promise.all([
    db.doc(`properties/${propertyId}`).get(),
    db.doc(`users/${studentId}`).get(),
  ]);
  return { property: listing.get('title') || '', student: student.get('name') || '' };
}

module.exports = { decideBooking, decideReschedule, decideListing, bookingNames };
