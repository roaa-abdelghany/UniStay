'use strict';

// An event may be delivered more than once (a retry, or a duplicate from the platform). What was
// done for it is recorded in rateLimits/{uid}/events/{eventId}, so that nothing is counted,
// decided or deleted a second time. Clients cannot read or write these records.

const { Timestamp } = require('firebase-admin/firestore');

// Far longer than the platform keeps retrying. firestore.indexes.json deletes expired records.
const MARKER_TTL_MS = 7 * 24 * 60 * 60 * 1000;

// Event ids are used as document ids; keep them to one path segment.
function safeId(eventId) {
  return String(eventId).replace(/[/\s]/g, '_');
}

function markerRef(db, uid, eventId) {
  return db.doc(`rateLimits/${uid}/events/${safeId(eventId)}`);
}

/** A new record holding `fields`. */
function newMarker(fields, nowMs) {
  return { ...fields, expireAt: Timestamp.fromMillis(nowMs + MARKER_TTL_MS) };
}

/** Records that the event needs no further work. */
function markDone(db, uid, eventId) {
  return markerRef(db, uid, eventId).set({ done: true }, { merge: true });
}

/**
 * Claims the event's one attempt at its work: true for the first caller, false for any other,
 * including one that runs at the same time. Used where a repeat would repeat a visible effect.
 */
function claimDone(db, uid, eventId) {
  const ref = markerRef(db, uid, eventId);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.get('done') === true) return false;
    tx.set(ref, { done: true }, { merge: true });
    return true;
  });
}

/** Whether `snap` is still the document the event was raised for: some ids can be used again. */
function isSameWrite(snap, createTime) {
  return snap.exists && snap.createTime.isEqual(createTime);
}

module.exports = { MARKER_TTL_MS, safeId, markerRef, newMarker, markDone, claimDone, isSameWrite };
