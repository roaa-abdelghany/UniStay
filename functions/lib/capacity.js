'use strict';

// Beds, visit slots and stays. An accepted move-in holds one of its listing's beds, marked on the
// booking as `bedTaken` (written only here), and an accepted visit holds its listing's date and time
// slot. An accepted booking of either kind also gives its student a stay at the listing
// (stays/{propertyId}__{studentId}, written only here), which the rules ask for before a review.
// Everything is decided in a transaction on the data as it is now, so that two accepts at once
// cannot both have the last bed or the same slot, and a repeated or late event changes nothing.

const { isCalendarDate } = require('./booking');
const { markerRef, newMarker } = require('./events');
const { precedes } = require('./order');

const AVAILABLE = 'Available';
const FEW_LEFT = 'Few spaces left';
const FULL = 'Fully Booked';

const beds = (listing) => Math.max(0, Number(listing.availableBeds) || 0);

/** The listing's fields after one of its free beds is taken. */
function withBedTaken(listing) {
  const left = beds(listing) - 1;
  const patch = { availableBeds: left };
  if (left === 0) patch.availability = FULL;
  // A listing its landlord marked full stays so.
  else if (left === 1 && listing.availability !== FULL) patch.availability = FEW_LEFT;
  return patch;
}

/** The listing's fields after a bed is given back. */
function withBedReturned(listing) {
  const left = beds(listing) + 1;
  const patch = { availableBeds: left };
  if (listing.availability === FULL) patch.availability = left === 1 ? FEW_LEFT : AVAILABLE;
  return patch;
}

/** A yyyy-mm-dd date as the number yyyymmdd, as stays hold it; null for anything else. */
const dayNumber = (date) => (isCalendarDate(date) ? Number(date.replaceAll('-', '')) : null);

const stayRef = (db, propertyId, studentId) => db.doc(`stays/${propertyId}__${studentId}`);

/**
 * Follows a landlord's accept of the booking at `ref`, once per event. Returns
 * { result: 'accepted' } (a move-in now holds a bed, and the student has a stay from the booking's
 * date, or from an earlier one the stay already had), { result: 'rejected', reason } with reason
 * 'unavailable' (the listing is hidden from students, see lib/visibility.js), 'slot' or 'full' (now
 * rejected by the system), or { result: 'skipped' } when the booking is no longer accepted, or it or
 * its listing is gone.
 */
async function decideAcceptance(db, { eventId, ref, studentId }) {
  const marker = markerRef(db, studentId, `${eventId}_capacity`);
  return db.runTransaction(async (tx) => {
    const stored = (await tx.get(marker)).get('outcome');
    if (stored) return stored;
    const current = await tx.get(ref);
    let outcome = { result: 'skipped' };
    if (current.exists && current.get('status') === 'Accepted') {
      const booking = current.data();
      const listingRef = db.doc(`properties/${booking.propertyId}`);
      const listing = await tx.get(listingRef);
      // A removed listing's bookings are cancelled by its own trigger.
      if (listing.exists) {
        let reason = null;
        let take = null;
        if (listing.get('hidden') === true) {
          reason = 'unavailable';
        } else if (booking.kind === 'visit') {
          if (await slotHeld(db, tx, current)) reason = 'slot';
        } else if (booking.bedTaken !== true) {
          if (beds(listing.data()) === 0) reason = 'full';
          else take = withBedTaken(listing.data());
        }
        if (reason) {
          tx.update(ref, { status: 'Rejected', updatedBy: 'system' });
          outcome = { result: 'rejected', reason };
        } else {
          const stay = stayRef(db, booking.propertyId, booking.studentId);
          const had = (await tx.get(stay)).get('fromDay');
          const day = dayNumber(booking.date);
          if (day !== null) {
            const { propertyId, studentId: student, landlordId } = booking;
            const fromDay = Number.isInteger(had) ? Math.min(had, day) : day;
            tx.set(stay, { propertyId, studentId: student, landlordId, fromDay });
          }
          if (take) {
            tx.update(listingRef, take);
            tx.update(ref, { bedTaken: true });
          }
          outcome = { result: 'accepted' };
        }
      }
    }
    tx.set(marker, newMarker({ outcome }, Date.now()), { merge: true });
    return outcome;
  });
}

/**
 * Whether another visit accepted before this one has the same listing, date and slot. An accepted
 * visit is not written again, so its last write is when it was accepted; of two accepted in the
 * same instant, exactly one counts as first.
 */
async function slotHeld(db, tx, visit) {
  const { propertyId, date, timeSlot } = visit.data();
  const accepted = await tx.get(
    db
      .collection('bookings')
      .where('propertyId', '==', propertyId)
      .where('date', '==', date)
      .where('timeSlot', '==', timeSlot)
      .where('status', '==', 'Accepted'),
  );
  const self = { id: visit.id, createTime: visit.updateTime };
  return accepted.docs.some(
    (d) => d.id !== visit.id && d.get('kind') === 'visit' && precedes({ id: d.id, createTime: d.updateTime }, self),
  );
}

/**
 * Gives back the bed of a booking that is no longer accepted, and clears its mark, in one
 * transaction: a repeat finds no mark. Returns whether the mark was cleared.
 */
async function releaseBed(db, ref) {
  return db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    // Accepted again before this ran: it keeps the bed it has.
    if (!current.exists || current.get('bedTaken') !== true || current.get('status') === 'Accepted') return false;
    const listingRef = db.doc(`properties/${current.get('propertyId')}`);
    const listing = await tx.get(listingRef);
    if (listing.exists) tx.update(listingRef, withBedReturned(listing.data()));
    tx.update(ref, { bedTaken: false });
    return true;
  });
}

/**
 * Gives back the bed of a deleted booking (`booking` is the document as it was), once per event:
 * there is no mark left to clear, so the event's record says it is done.
 */
async function releaseDeletedBed(db, { eventId, booking }) {
  if (booking.bedTaken !== true) return false;
  const marker = markerRef(db, booking.studentId, `${eventId}_capacity`);
  return db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return false;
    const listingRef = db.doc(`properties/${booking.propertyId}`);
    const listing = await tx.get(listingRef);
    if (listing.exists) tx.update(listingRef, withBedReturned(listing.data()));
    tx.set(marker, newMarker({ done: true }, Date.now()));
    return true;
  });
}

/**
 * Brings a student's stay at a listing in line after one of their bookings there left Accepted, or
 * an accepted one was deleted. `today` is the day (yyyy-mm-dd, Cairo) on which that happened. A
 * stay whose day had come by then is kept. One still ahead goes when no accepted booking is left,
 * and otherwise starts no earlier than the first of those left. It never creates a stay or moves one
 * earlier (only an accept judged above does), so it is safe to repeat. Returns whether it changed.
 */
async function releaseStay(db, { propertyId, studentId, today }) {
  const ref = stayRef(db, propertyId, studentId);
  return db.runTransaction(async (tx) => {
    const stay = await tx.get(ref);
    if (!stay.exists || stay.get('fromDay') <= dayNumber(today)) return false;
    const accepted = await tx.get(
      db
        .collection('bookings')
        .where('studentId', '==', studentId)
        .where('propertyId', '==', propertyId)
        .where('status', '==', 'Accepted'),
    );
    const days = accepted.docs.map((d) => dayNumber(d.get('date'))).filter((day) => day !== null);
    if (days.length === 0) {
      tx.delete(ref);
      return true;
    }
    const first = Math.min(...days);
    if (first <= stay.get('fromDay')) return false;
    tx.update(ref, { fromDay: first });
    return true;
  });
}

module.exports = {
  withBedTaken, withBedReturned, dayNumber, decideAcceptance, releaseBed, releaseDeletedBed, releaseStay,
};
