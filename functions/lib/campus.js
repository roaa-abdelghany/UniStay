'use strict';

// Campus positions, as in the apps' catalog.dart and firestore.rules (campuses()): change all
// three together. test/campus.test.js checks that they agree.
const CAMPUSES = {
  'Cairo University, Giza': { lat: 30.0277, lng: 31.2101 },
  '6th of October University': { lat: 29.977, lng: 30.948 },
  'MSA University, October': { lat: 29.9567, lng: 30.9582 },
  'Ain Shams University': { lat: 30.077, lng: 31.285 },
};

/** Great-circle distance in km, as the app computes it (geo.dart), rounded to 0.1 km. */
function distanceFor(university, lat, lng) {
  // Own keys only: "toString" or "constructor" are not campuses.
  if (!Object.hasOwn(CAMPUSES, university)) return null;
  const campus = CAMPUSES[university];
  if (typeof lat !== 'number' || typeof lng !== 'number') return null;
  const rad = (deg) => (deg * Math.PI) / 180;
  const a =
    Math.sin(rad(lat - campus.lat) / 2) ** 2 +
    Math.cos(rad(campus.lat)) * Math.cos(rad(lat)) * Math.sin(rad(lng - campus.lng) / 2) ** 2;
  const km = 2 * 6371 * Math.asin(Math.min(1, Math.sqrt(a)));
  return Math.round(km * 10) / 10;
}

// The walking time shown with a distance is an estimate, as in the apps' geo.dart: change both
// together. It assumes a walk at 4.8 km/h along streets that make the way 1.3 times the straight
// line the distances are measured on.
const WALKING_KM_PER_HOUR = 4.8;
const WALKING_DETOUR_FACTOR = 1.3;

/** About how many minutes it takes to walk to a place `km` away in a straight line; at least 1. */
function walkingMinutes(km) {
  return Math.max(1, Math.round(((km * WALKING_DETOUR_FACTOR) / WALKING_KM_PER_HOUR) * 60));
}

module.exports = { CAMPUSES, distanceFor, walkingMinutes };
