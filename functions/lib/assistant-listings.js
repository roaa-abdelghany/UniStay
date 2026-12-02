'use strict';

// The listings the help chat bot searches (lib/assistant.js). Reading them on every message would
// cost a read per listing per message, so each running instance keeps them for ten minutes. A
// change, a listing newly hidden included, reaches the bot's answers within that time; the listing
// page and the rules follow it at once.

const logger = require('firebase-functions/logger');

const CACHE_MS = 10 * 60 * 1000;
// The most listings searched. Beyond it the answers cover only part, which is logged.
const LIMIT = 2000;
// The public fields the bot reads: never a landlord's name, phone or id.
const FIELDS = [
  'title', 'area', 'university', 'type', 'gender', 'availability', 'monthlyRent', 'distanceKm', 'rating',
  'reviewCount', 'furnished', 'amenities', 'photos', 'hidden', 'lat', 'lng', 'inspection',
];

/** A reader of `db`'s listings that remembers them for CACHE_MS. Concurrent calls share one read. */
function listingCache(db, { now = Date.now, cacheMs = CACHE_MS, limit = LIMIT } = {}) {
  let held = null; // { at, listings: Promise }

  return function listings() {
    if (held && now() - held.at < cacheMs) return held.listings;
    const reading = db()
      .collection('properties')
      .select(...FIELDS)
      .limit(limit)
      .get()
      .then((snap) => {
        if (snap.docs.length >= limit) logger.warn('assistant searches only part of the listings', { limit });
        return snap.docs.map((d) => ({ id: d.id, ...d.data() }));
      });
    const mine = { at: now(), listings: reading };
    held = mine;
    // A failed read is not remembered.
    reading.catch(() => {
      if (held === mine) held = null;
    });
    return reading;
  };
}

module.exports = { CACHE_MS, LIMIT, FIELDS, listingCache };
