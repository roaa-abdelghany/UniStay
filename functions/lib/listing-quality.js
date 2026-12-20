'use strict';

// Listing quality: spotting a listing that repeats another one. A landlord who posts the same flat
// twice (to appear twice in the results) or a second landlord who copies a listing gets the newer
// one marked `duplicateOf` (server-only, like `hidden`): the listing stays, the mark is for the
// administrators and, later, for the ranking. Nothing is deleted or hidden because of it.

const logger = require('firebase-functions/logger');

const ARABIC_DIGITS = '٠١٢٣٤٥٦٧٨٩';

/** Lower case, Arabic digits as 0-9, punctuation and spaces dropped: "12 Tahrir St." ~ "12 tahrir st". */
function normalizeText(value) {
  return String(value || '')
    .toLowerCase()
    .replace(/[٠-٩]/g, (d) => String(ARABIC_DIGITS.indexOf(d)))
    .replace(/[\u064B-\u065F\u0670]/g, '') // Arabic marks
    .replace(/[أإآ]/g, 'ا')
    .replace(/[^\p{L}\p{N}]+/gu, '');
}

/** What two listings of the same flat share: the address and the university, and about the same rent. */
function duplicateKey(listing) {
  return `${normalizeText(listing.address)}|${normalizeText(listing.university)}`;
}

/** Within 10 % (or 200 EGP) of each other: a re-post with a small change is still the same flat. */
function similarRent(a, b) {
  const x = Number(a);
  const y = Number(b);
  if (!Number.isFinite(x) || !Number.isFinite(y)) return false;
  return Math.abs(x - y) <= Math.max(200, 0.1 * Math.max(x, y));
}

/**
 * The id of the oldest of `others` ({ id, ...listing }) that `listing` repeats, or null. A listing with no
 * usable address (under 6 letters or digits) never counts: "Cairo" matches too much.
 */
function findDuplicateOf(listing, others) {
  const key = duplicateKey(listing);
  if (normalizeText(listing.address).length < 6) return null;
  const matches = others
    .filter((o) => o.id !== listing.id && duplicateKey(o) === key && similarRent(o.monthlyRent, listing.monthlyRent))
    // Only an older listing is the original.
    .filter((o) => Number(o.createdAt || 0) <= Number(listing.createdAt || Infinity))
    .sort((a, b) => Number(a.createdAt || 0) - Number(b.createdAt || 0) || a.id.localeCompare(b.id));
  return matches.length ? matches[0].id : null;
}

/** Marks a new listing that repeats one of the same landlord's, or of any landlord at the same address. */
async function markDuplicate(db, ref, listing) {
  const sameAddress = await db
    .collection('properties')
    .where('university', '==', listing.university)
    .where('area', '==', listing.area || '')
    .limit(100)
    .get();
  const others = sameAddress.docs.map((d) => ({ id: d.id, ...d.data() }));
  const original = findDuplicateOf({ id: ref.id, ...listing }, others);
  if (!original) return null;
  try {
    await ref.update({ duplicateOf: original });
  } catch (e) {
    // The listing was deleted in the meantime (its owner, the cap, an erased account): nothing to mark.
    if (e && (e.code === 5 || e.code === 'not-found')) return null;
    throw e;
  }
  logger.info('duplicate listing marked', { listing: ref.id, original });
  return original;
}

module.exports = { normalizeText, duplicateKey, similarRent, findDuplicateOf, markDuplicate };
