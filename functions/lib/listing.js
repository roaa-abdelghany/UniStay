'use strict';

const { FieldValue } = require('firebase-admin/firestore');
const { markerRef, newMarker } = require('./events');

// A landlord may keep at most this many listings; the newest one beyond it is removed.
const LISTING_CAP = 50;

function exceedsCap(count) {
  return count > LISTING_CAP;
}

// What an administrator featured or inspected: the listing's name and place. Only its owner changes
// these. Not `area`: the app works it out from the address again on every save, so an older listing's can
// change when nothing about its place has.
const IDENTITY = ['title', 'address', 'university', 'lat', 'lng'];

const rewritesIdentity = (before, after) =>
  IDENTITY.some((key) => (before[key] ?? null) !== (after[key] ?? null));

/** Whether the change from `before` to `after` rewrites the identity of a featured listing. */
function rewritesFeatured(before, after) {
  return after.featured === true && rewritesIdentity(before, after);
}

// An inspection mark, {date, note, at}: `at`, when it was recorded, tells a later mark from this one
// even when the administrator writes the same day and note again.
const sameMark = (a, b) =>
  a != null && b != null && ['date', 'note', 'at'].every((key) => (a[key] ?? null) === (b[key] ?? null));

/**
 * Whether the change from `before` to `after` rewrites the identity of an inspected listing, which
 * carries its mark over to something nobody inspected. A change of the mark itself is an
 * administrator's (the rules refuse an owner's).
 */
function rewritesInspected(before, after) {
  return sameMark(before.inspection, after.inspection) && rewritesIdentity(before, after);
}

/**
 * Takes the featured mark off a listing whose identity was changed, once per event: a repeat cannot
 * undo an administrator featuring it again. Returns whether the mark was taken off.
 */
async function unfeatureIfRewritten(db, { eventId, ref, before, after }) {
  // Most updates (a view, a favourite, a bed) end here, without a read.
  if (!rewritesFeatured(before, after)) return false;
  const marker = markerRef(db, after.landlordId, `${eventId}_featured`);
  return db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return false;
    const current = await tx.get(ref);
    const featured = current.exists && current.get('featured') === true;
    if (featured) tx.update(ref, { featured: false });
    tx.set(marker, newMarker({ done: true }, Date.now()));
    return featured;
  });
}

/**
 * Takes the inspection mark off a listing whose identity was changed, once per event. A mark an
 * administrator recorded after that change stays. Returns whether the mark was taken off.
 */
async function uninspectIfRewritten(db, { eventId, ref, before, after }) {
  if (!rewritesInspected(before, after)) return false;
  const marker = markerRef(db, after.landlordId, `${eventId}_inspected`);
  return db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return false;
    const current = await tx.get(ref);
    const stale = current.exists && sameMark(current.get('inspection'), after.inspection);
    if (stale) tx.update(ref, { inspection: FieldValue.delete() });
    tx.set(marker, newMarker({ done: true }, Date.now()));
    return stale;
  });
}

// The size limits of firestore.rules (boundedFields and validListing), for finding stored
// listings that are over them.
const TEXT_LIMITS = {
  title: 120, address: 200, area: 200, additionalCosts: 500, description: 3000,
  landlordAvatarUrl: 2000, videoUrl: 2000,
};
// These share one limit.
const SHORT_TEXT = [
  'university', 'type', 'gender', 'availability', 'landlordName', 'landlordPhone',
];
const SHORT_TOTAL = 400;
const LIST_LIMITS = { photos: 24000, amenities: 1500, rules: 3000, keywords: 40000 };
const COUNT_LIMITS = { photos: 12, amenities: 30, rules: 30, keywords: 200, nearbyServices: 3 };
const FIELDS = [
  ...Object.keys(TEXT_LIMITS), ...SHORT_TEXT, ...Object.keys(LIST_LIMITS), 'distanceKm', 'monthlyRent', 'deposit',
  'furnished', 'rooms', 'availableBeds', 'availableFrom', 'pausedByOwner', 'featured', 'rating', 'reviewCount', 'views',
  'favoritesCount', 'lat', 'lng', 'landlordId', 'nearbyServices', 'createdAt',
  // Written by administrators; it does not stop the owner editing the listing.
  'inspection',
  // Written by the functions (lib/visibility.js); nor do they.
  'hidden', 'landlordVerified',
  // Counted by the functions (lib/daily.js).
  'requestsCount',
  // Written by the functions for plans and boosts (lib/billing-calls.js).
  'paused', 'pausedReason', 'featuredUntil',
];

/** Names of the fields of listing `data` that are unknown, mistyped or too large. */
function overLimits(data) {
  const bad = new Set(Object.keys(data).filter((key) => !FIELDS.includes(key)));
  for (const [key, max] of Object.entries(TEXT_LIMITS)) {
    const value = data[key];
    if (value != null && (typeof value !== 'string' || value.length > max)) bad.add(key);
  }
  for (const [key, max] of Object.entries(COUNT_LIMITS)) {
    const value = data[key];
    if (value != null && (!Array.isArray(value) || value.length > max)) bad.add(key);
  }
  for (const [key, max] of Object.entries(LIST_LIMITS)) {
    const value = data[key];
    if (!Array.isArray(value)) continue;
    if (value.some((v) => typeof v !== 'string') || value.join('').length > max) bad.add(key);
  }
  // The rules accept rooms only as a whole number from 1 to 50, when the field is present.
  if ('rooms' in data && !(Number.isInteger(data.rooms) && data.rooms >= 1 && data.rooms <= 50)) {
    bad.add('rooms');
  }
  // The rules accept availableFrom only as a yyyy-mm-dd day, when it is not null.
  if (data.availableFrom != null && !/^20\d{2}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/.test(String(data.availableFrom))) {
    bad.add('availableFrom');
  }
  if (SHORT_TEXT.map((key) => String(data[key] ?? '')).join('').length > SHORT_TOTAL) {
    bad.add(SHORT_TEXT.join('+'));
  }
  const places = Array.isArray(data.nearbyServices) ? data.nearbyServices : [];
  const placeKeys = ['name', 'type', 'distance'];
  if (places.some((p) => !p || Object.keys(p).some((k) => !placeKeys.includes(k))
      || Object.values(p).join('').length > 200)) {
    bad.add('nearbyServices');
  }
  return [...bad];
}

module.exports = {
  LISTING_CAP, exceedsCap, overLimits, rewritesFeatured, rewritesInspected, unfeatureIfRewritten,
  uninspectIfRewritten,
};
