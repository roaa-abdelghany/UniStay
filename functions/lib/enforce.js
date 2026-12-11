'use strict';

const { Timestamp } = require('firebase-admin/firestore');
const { evaluate } = require('./rate');
const { markerRef, newMarker, isSameWrite } = require('./events');

// rateLimits/{uid} holds plain numbers while counting; blockedUntil is stored as a Timestamp,
// which the security rules compare with request.time.
function toStored(state) {
  const out = { ...state };
  if (typeof out.blockedUntil === 'number') {
    out.blockedUntil = Timestamp.fromMillis(out.blockedUntil);
  }
  return out;
}

/**
 * Applies the rate limit of `kind` to the write that raised event `eventId`: the document
 * `offender`, made by `uid` at `createTime`. One transaction, and only once per event: a repeat
 * gets the first answer and changes nothing. Returns { allowed, done }; `done` means the event
 * needs no further work.
 *
 * A refused document is deleted, if it is still the one written, and `onRefused(tx, snaps)` runs
 * in the same transaction; `extraReads` (documents or queries) are read first, so the callback
 * can reverse the write's effects.
 */
async function enforceLimit(
  db,
  { uid, kind, eventId, offender, createTime, extraReads = [], onRefused = null },
) {
  const limitRef = db.doc(`rateLimits/${uid}`);
  const marker = markerRef(db, uid, eventId);
  return db.runTransaction(async (tx) => {
    const seen = await tx.get(marker);
    if (seen.exists) return { allowed: seen.get('allowed'), done: seen.get('done') === true };
    const limitSnap = await tx.get(limitRef);
    const offenderSnap = await tx.get(offender);
    const snaps = [];
    for (const ref of extraReads) snaps.push(await tx.get(ref));
    const nowMs = Date.now();
    const { allowed, blocked, next } = evaluate(
      limitSnap.exists ? limitSnap.data() : undefined,
      kind,
      nowMs,
      writtenAtMs(createTime),
    );
    if (!blocked) tx.set(limitRef, toStored(next));
    tx.set(marker, newMarker({ allowed, done: !allowed }, nowMs));
    if (!allowed && isSameWrite(offenderSnap, createTime)) {
      tx.delete(offender);
      if (onRefused) await onRefused(tx, snaps);
    }
    return { allowed, done: !allowed };
  });
}

// When the write was made, in ms, from a Firestore Timestamp; null when not known.
function writtenAtMs(time) {
  return time && typeof time.toMillis === 'function' ? time.toMillis() : null;
}

/**
 * Counts one action of `kind` by `uid`, once per event, and changes no other document: for a
 * write that has to stay (a booking edit, a photo). `writtenAt` is when the action was made (ms),
 * so a block that began later does not refuse it. Returns false when it is over the limit or the
 * caller is blocked.
 */
async function countWithinLimit(db, { uid, kind, eventId, writtenAt = null }) {
  const limitRef = db.doc(`rateLimits/${uid}`);
  const marker = markerRef(db, uid, eventId);
  return db.runTransaction(async (tx) => {
    const seen = await tx.get(marker);
    if (seen.exists) return seen.get('allowed');
    const snap = await tx.get(limitRef);
    const nowMs = Date.now();
    const { allowed, blocked, next } = evaluate(
      snap.exists ? snap.data() : undefined,
      kind,
      nowMs,
      writtenAt,
    );
    if (!blocked) tx.set(limitRef, toStored(next));
    tx.set(marker, newMarker({ allowed }, nowMs));
    return allowed;
  });
}

module.exports = { enforceLimit, countWithinLimit };
