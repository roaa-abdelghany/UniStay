'use strict';

// What a listing says about its landlord's standing, both written only here (the rules let no
// client write them):
//
//   - properties/{id}.hidden, which students may not see, is true while the landlord is suspended
//     or their approval is withdrawn or expired. Never having been approved hides nothing.
//   - properties/{id}.landlordVerified, the "Verified landlord" badge, is true only while the
//     landlord's approval holds and they are not suspended.

const { chunk } = require('./account');

// The verification statuses that hide a landlord's listings.
const HIDING_STATUSES = ['revoked', 'expired'];

// Listings brought in line per transaction (a transaction holds up to 500 writes).
const BATCH = 400;

/** Whether the listings of a landlord with these two records (snapshots) are to be hidden. */
const hides = (suspension, verification) =>
  suspension.exists || HIDING_STATUSES.includes(verification.get('status'));

/** Whether an approval that ends at `end` (milliseconds; 0 or absent: never) has ended at `now`. */
const hasEnded = (end, now) => Number.isFinite(end) && end > 0 && end <= now;

/**
 * Whether the listings of a landlord with these two records are to carry the badge at `now`: an
 * approval as a landlord whose end, if it has one, has not come.
 */
function verifies(suspension, verification, now) {
  if (suspension.exists) return false;
  if (verification.get('status') !== 'approved' || verification.get('role') !== 'landlord') return false;
  return !hasEnded(verification.get('expiresAt'), now);
}

/** A landlord id is used in paths: one segment. */
const isId = (id) => typeof id === 'string' && id !== '' && !id.includes('/');

/**
 * Sets `hidden` and `landlordVerified` on every listing of a landlord to what their suspension and
 * verification records say now. Each batch reads the two records, its listings and writes in one
 * transaction, so a repeated, late or concurrent run cannot leave an older answer behind. A listing
 * that is gone, or already as wanted, is not written. With `apply` false nothing is written. Returns
 * how many listings were hidden, shown again, given the badge, had it taken away, and were left as
 * they were: { hidden, shown, verified, unverified, unchanged }.
 */
async function syncVisibility(db, landlordId, { apply = true, now = Date.now() } = {}) {
  const totals = { hidden: 0, shown: 0, verified: 0, unverified: 0, unchanged: 0 };
  if (!isId(landlordId)) return totals;
  // Ids only. A listing created after this is brought in line by its own creation trigger.
  const found = await db.collection('properties').where('landlordId', '==', landlordId).select().get();
  for (const group of chunk(found.docs.map((d) => d.ref), BATCH)) {
    const changed = await db.runTransaction(async (tx) => {
      const [suspension, verification, ...listings] = await tx.getAll(
        db.doc(`suspensions/${landlordId}`),
        db.doc(`verifications/${landlordId}`),
        ...group,
      );
      const hide = hides(suspension, verification);
      const badge = verifies(suspension, verification, now);
      const count = { hidden: 0, shown: 0, verified: 0, unverified: 0, unchanged: 0 };
      for (const listing of listings) {
        if (!listing.exists || listing.get('landlordId') !== landlordId) continue;
        const patch = {};
        if ((listing.get('hidden') === true) !== hide) {
          patch.hidden = hide;
          count[hide ? 'hidden' : 'shown'] += 1;
        }
        if ((listing.get('landlordVerified') === true) !== badge) {
          patch.landlordVerified = badge;
          count[badge ? 'verified' : 'unverified'] += 1;
        }
        if (Object.keys(patch).length === 0) count.unchanged += 1;
        else if (apply) tx.update(listing.ref, patch);
      }
      return count;
    });
    for (const key of Object.keys(totals)) totals[key] += changed[key];
  }
  return totals;
}

module.exports = { HIDING_STATUSES, hasEnded, syncVisibility };
