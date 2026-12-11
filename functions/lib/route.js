'use strict';

// The walking route along streets from a campus to a listing, from an OSRM routing service built on
// OpenStreetMap data. Each pair is asked for once and kept in routeCache/{listing}/campuses/{campus},
// so that the apps' views cost a read, not a request to the service. Only the two positions are
// sent: nothing about who asks.
//
// The default service, routing.openstreetmap.de, is free and shared. Its rules allow one request a
// second and no heavy use (docs/RELEASE.md, "Walking routes"): the function runs in one instance,
// which spaces its requests. ROUTING_URL names another service, or "off" for none.

const { HttpsError } = require('firebase-functions/v2/https');
const logger = require('firebase-functions/logger');
const { CAMPUSES, distanceFor } = require('./campus');

const DEFAULT_URL = 'https://routing.openstreetmap.de/routed-foot';
const USER_AGENT = 'app.unistay';
const SPACING_MS = 1100;
// A request that would have to wait longer for its turn is turned away: the app draws the direct line.
const MAX_WAIT_MS = 5000;
const TIMEOUT_MS = 6000;
// Beyond this, in a straight line, no route is asked for. It covers a city and its suburbs: a
// listing too far to walk to still shows its way along the streets.
const MAX_KM = 60;
// The longest encoded route kept and sent.
const MAX_POINTS = 30000;

const cachePath = (propertyId, university) => `routeCache/${propertyId}/campuses/${university}`;

const unavailable = () => new HttpsError('unavailable', 'The walking route is not available right now.');

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Gives out turns `spacingMs` apart: resolves to false when the turn is too far off to wait for. */
function createTurns({ now = Date.now, wait = sleep, spacingMs = SPACING_MS, maxWaitMs = MAX_WAIT_MS } = {}) {
  let next = 0;
  return async function turn() {
    const at = now();
    const mine = Math.max(at, next);
    if (mine - at > maxWaitMs) return false;
    next = mine + spacingMs;
    if (mine > at) await wait(mine - at);
    return true;
  };
}

/**
 * Asks the service at `base` for the way on foot. Resolves to `{points, meters}`, with `points` null
 * when the service says there is no way; rejects when it gives no answer to rely on.
 */
async function askService({ base, from, to, fetcher }) {
  const at = (p) => `${p.lng.toFixed(6)},${p.lat.toFixed(6)}`;
  const url =
    `${base.replace(/\/+$/, '')}/route/v1/foot/${at(from)};${at(to)}` +
    '?overview=full&geometries=polyline&steps=false&alternatives=false';
  const response = await fetcher(url, {
    headers: { 'User-Agent': USER_AGENT },
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  const body = await response.json().catch(() => null);
  if (body?.code === 'NoRoute' || body?.code === 'NoSegment') return { points: null, meters: null };
  const found = body?.code === 'Ok' ? body.routes?.[0] : null;
  if (!found || typeof found.geometry !== 'string' || !found.geometry || !Number.isFinite(found.distance)) {
    throw new Error(`no route in the answer (HTTP ${response.status})`);
  }
  if (found.geometry.length > MAX_POINTS) return { points: null, meters: null };
  return { points: found.geometry, meters: Math.round(found.distance) };
}

/**
 * The `walkingRoute` callable: `data` is `{propertyId, university}`. Resolves to `{points, meters}`
 * (an encoded polyline, precision 5, and the length of the way), both null when there is no way on
 * foot to draw.
 */
async function walkingRoute({ db, env = {}, fetcher = fetch, turn, now = Date.now }, { uid, data }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to see walking routes.');
  const propertyId = data?.propertyId;
  const university = data?.university;
  if (typeof propertyId !== 'string' || !/^[^/]{1,128}$/.test(propertyId) || propertyId.startsWith('.')) {
    throw new HttpsError('invalid-argument', 'Name a listing.');
  }
  if (typeof university !== 'string' || !Object.hasOwn(CAMPUSES, university)) {
    throw new HttpsError('invalid-argument', 'Name a university.');
  }

  const listing = await db.doc(`properties/${propertyId}`).get();
  if (!listing.exists) throw new HttpsError('not-found', 'That listing is not there.');
  const { lat, lng } = listing.data();
  const km = distanceFor(university, lat, lng);
  if (km === null || !Number.isFinite(km) || km > MAX_KM) return { points: null, meters: null };

  const from = CAMPUSES[university];
  const to = { lat, lng };
  // The two ends a kept route was made for: a campus or a pin that moved makes it stale.
  const ends = [from.lat, from.lng, to.lat, to.lng].join(',');
  const ref = db.doc(cachePath(propertyId, university));
  const kept = (await ref.get()).data();
  if (kept && kept.ends === ends) return { points: kept.points, meters: kept.meters };

  const base = env.ROUTING_URL || DEFAULT_URL;
  if (!base.startsWith('https://')) throw unavailable();
  if (!(await turn())) throw unavailable();
  let found;
  try {
    found = await askService({ base, from, to, fetcher });
  } catch (error) {
    logger.warn('walking route not fetched', { error: String(error?.message || error) });
    throw unavailable();
  }
  await ref.set({ ...found, ends, at: now() });
  return found;
}

module.exports = { DEFAULT_URL, SPACING_MS, MAX_WAIT_MS, MAX_KM, cachePath, createTurns, walkingRoute };
