'use strict';

// What follows from one person blocking another (users/{uid}/blocked/{other}).

const { isNotAfter } = require('./order');

/**
 * Ends every Pending booking between the two, in either direction: Rejected where the blocker is
 * the landlord, Cancelled where the blocker is the student. Both are the system's changes, so no
 * notice is sent. Accepted bookings are left alone.
 *
 * `blockedAt` is when the block was made. If it has been lifted by the time this runs, only
 * requests unchanged since then are ended, so a late run cannot end one made after unblocking.
 * Safe to run again. Returns how many bookings it ended.
 */
async function endPendingBookings(db, { blocker, blocked, blockedAt }) {
  const sides = [
    { studentId: blocked, landlordId: blocker, status: 'Rejected' },
    { studentId: blocker, landlordId: blocked, status: 'Cancelled' },
  ];
  return db.runTransaction(async (tx) => {
    const standing = (await tx.get(db.doc(`users/${blocker}/blocked/${blocked}`))).exists;
    const ending = [];
    for (const { studentId, landlordId, status } of sides) {
      const pending = await tx.get(
        db
          .collection('bookings')
          .where('studentId', '==', studentId)
          .where('landlordId', '==', landlordId)
          .where('status', '==', 'Pending'),
      );
      for (const d of pending.docs) {
        if (standing || isNotAfter(d.updateTime, blockedAt)) ending.push({ ref: d.ref, status });
      }
    }
    for (const { ref, status } of ending) tx.update(ref, { status, updatedBy: 'system' });
    return ending.length;
  });
}

/** Whether `uid` has blocked `other`. */
async function hasBlocked(db, uid, other) {
  return (await db.doc(`users/${uid}/blocked/${other}`).get()).exists;
}

/**
 * Whether a notice about `actor`'s change to a booking must be withheld from `recipient`: the
 * recipient blocked the actor, or the actor blocked the recipient and the change ends a pending
 * request (the app does that as part of blocking, and the blocked person is not told). Other
 * changes by the blocker, such as cancelling an accepted visit, are still announced.
 */
async function withholdsStatusNotice(db, { recipient, actor, before, after }) {
  if (await hasBlocked(db, recipient, actor)) return true;
  const endsRequest = before.status === 'Pending' && ['Rejected', 'Cancelled'].includes(after.status);
  return endsRequest && hasBlocked(db, actor, recipient);
}

module.exports = { endPendingBookings, hasBlocked, withholdsStatusNotice };
