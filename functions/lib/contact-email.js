'use strict';

// A landlord's email address, for a student who may reach them directly: one with a stay at the
// listing (an accepted visit or move-in request) whom the landlord has not blocked. The rules show
// the listing's phone number to the same accounts. The address is read from Firebase Auth when asked
// for, and stored nowhere.

const { HttpsError } = require('firebase-functions/v2/https');
const { hasBlocked } = require('./blocks');

/**
 * The `landlordEmail` callable: `data` is `{propertyId}`. Resolves to `{email}`, '' when the
 * landlord has no confirmed address.
 */
async function landlordEmail({ db, auth }, { uid, data }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to contact a landlord.');
  const propertyId = data?.propertyId;
  if (typeof propertyId !== 'string' || !/^[^/]{1,128}$/.test(propertyId) || propertyId.startsWith('.')) {
    throw new HttpsError('invalid-argument', 'Name a listing.');
  }
  const refused = () => new HttpsError('permission-denied', 'Shown after an accepted visit.');
  const listing = await db.doc(`properties/${propertyId}`).get();
  const landlordId = listing.data()?.landlordId;
  // A listing that is gone is refused like any other without a stay, so that ids tell nothing.
  if (!landlordId) throw refused();
  if (landlordId !== uid) {
    const [stay, blocked] = await Promise.all([
      db.doc(`stays/${propertyId}__${uid}`).get(),
      hasBlocked(db, landlordId, uid),
    ]);
    if (!stay.exists || blocked) throw refused();
  }
  const user = await auth.getUser(landlordId).catch((error) => {
    if (error?.code === 'auth/user-not-found') return null;
    throw error;
  });
  return { email: user?.email && user.emailVerified && !user.disabled ? user.email : '' };
}

module.exports = { landlordEmail };
