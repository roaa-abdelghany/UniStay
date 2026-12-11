'use strict';

// Student cards: studentCards/{uid} {name, avatarUrl, university, memberSince, verified}, written
// only here. It is all that a landlord the student has contacted may see of them (the rules); the
// profile stays private. Never add the email, phone, budget, preferences or history.

const { hasEnded } = require('./visibility');

// The profile fields a card is made from: a change to any other leaves it as it is.
const PROFILE_FIELDS = ['name', 'avatarUrl', 'university', 'role'];

const cardRef = (db, uid) => db.doc(`studentCards/${uid}`);

/** `v` cut to at most `max` characters without splitting one; '' for anything but a string. */
const text = (v, max) => (typeof v === 'string' ? [...v].slice(0, max).join('') : '');

/** A web address of a picture, or null. The profile's owner writes it, so it is checked here. */
const picture = (v) => (typeof v === 'string' && v.length <= 2000 && /^https?:\/\//i.test(v) ? v : null);

/**
 * The card of a student with this profile and verification record (undefined when there is none) at
 * `now`: verified only while an approval holds, also before the daily job has marked a lapsed one.
 */
function cardOf(profile, verification, memberSince, now = Date.now()) {
  return {
    name: text(profile.name, 100),
    avatarUrl: picture(profile.avatarUrl),
    university: text(profile.university, 200),
    memberSince,
    verified: verification?.status === 'approved' && !hasEnded(verification.expiresAt, now),
  };
}

/** Whether a stored card is exactly `card`, with nothing more. */
const sameCard = (stored, card) =>
  Object.keys(stored).length === Object.keys(card).length &&
  Object.entries(card).every(([field, value]) => stored[field] === value);

/** When an account was created, in milliseconds, as Auth has it; null when Auth has no such account. */
const accountCreatedAt = (auth) => async (uid) => {
  try {
    const { metadata } = await auth.getUser(uid);
    return Date.parse(metadata.creationTime) || null;
  } catch (err) {
    if (err.code === 'auth/user-not-found' || err.code === 'auth/invalid-uid') return null;
    throw err;
  }
};

/**
 * Writes the card of a student account as its profile and verification record are now, or removes
 * the card of an account that is to have none: no profile, a landlord, or a deleted account. It
 * reads the current records in a transaction, so a late or repeated event cannot restore an older
 * card. `joinedAt(uid)` gives the time the account was created, or null; it is asked only for a card
 * that does not have it yet, and the profile's own creation time stands in for null.
 * With `apply` false nothing is written. Returns 'created', 'updated', 'removed', 'present' (up to
 * date) or 'none' (no card, and none wanted).
 */
async function syncStudentCard(db, uid, { joinedAt, apply = true }) {
  const ref = cardRef(db, uid);
  return db.runTransaction(async (tx) => {
    const card = await tx.get(ref);
    const profile = await tx.get(db.doc(`users/${uid}`));
    const deleted = await tx.get(db.doc(`deletedAccounts/${uid}`));
    if (!profile.exists || deleted.exists || profile.get('role') !== 'student') {
      if (!card.exists) return 'none';
      if (apply) tx.delete(ref);
      return 'removed';
    }
    const verification = await tx.get(db.doc(`verifications/${uid}`));
    const memberSince = card.get('memberSince') || (await joinedAt(uid)) || profile.createTime.toMillis();
    const next = cardOf(profile.data(), verification.data(), memberSince);
    if (card.exists && sameCard(card.data(), next)) return 'present';
    if (apply) tx.set(ref, next);
    return card.exists ? 'updated' : 'created';
  });
}

module.exports = { PROFILE_FIELDS, cardRef, cardOf, accountCreatedAt, syncStudentCard };
