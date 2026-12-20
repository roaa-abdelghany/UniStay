'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { CAMPUSES, distanceFor } = require('../lib/campus');
const { checkListings } = require('../scripts/check-listings');

const read = (path) => readFileSync(resolve(__dirname, '../..', path), 'utf8');
const positions = (text, pattern) =>
  Object.fromEntries([...text.matchAll(pattern)].map((m) => [m[1], { lat: Number(m[2]), lng: Number(m[3]) }]));

test('the app, the rules and the script use the same campus positions', () => {
  const dart = positions(
    read('packages/unistay_domain/lib/src/universities_data.dart'),
    /name: '([^']+)', ar: '[^']*', kind: '[^']+', lat: ([\d.]+), lng: ([\d.]+)/g,
  );
  const rules = positions(read('firestore.rules'), /'([^']+)': latlng\.value\(([\d.]+), ([\d.]+)\)/g);
  assert.deepEqual(dart, CAMPUSES);
  // The rules list only the first four (a longer list exceeds their expression limit): each must agree.
  assert.ok(Object.keys(rules).length >= 4);
  for (const [name, position] of Object.entries(rules)) assert.deepEqual(position, CAMPUSES[name], name);
});

test('the distance is zero at the campus and null without a pin or a known campus', () => {
  assert.equal(distanceFor('Cairo University, Giza', 30.0277, 31.2101), 0);
  assert.equal(distanceFor('Cairo University, Giza', 30.1177, 31.2101), 10);
  assert.equal(distanceFor('Cairo University, Giza', undefined, 31.2), null);
  assert.equal(distanceFor('Cairo University', 30, 31), null);
});

test('the check reports wrong and unverifiable listings, and corrects only when asked', async () => {
  const pin = { university: 'Cairo University, Giza', lat: 30.1177, lng: 31.2101 };
  const stored = {
    right: { ...pin, distanceKm: 10 },
    forged: { ...pin, distanceKm: 0 },
    noPin: { university: 'Cairo University, Giza', distanceKm: 1 },
    huge: { ...pin, distanceKm: 10, additionalCosts: 'x'.repeat(501), extra: 1, photos: [{}] },
  };
  const updates = [];
  const db = {
    collection: () => ({
      get: async () => ({
        docs: Object.entries(stored).map(([id, data]) => ({
          id,
          data: () => data,
          ref: { update: async (change) => updates.push([id, change]) },
        })),
      }),
    }),
  };
  const dry = await checkListings(db, false);
  assert.deepEqual(dry.wrong, [{ id: 'forged', stored: 0, expected: 10 }]);
  assert.deepEqual(dry.unverifiable, ['noPin']);
  assert.deepEqual(dry.overLimits, [{ id: 'huge', fields: ['extra', 'additionalCosts', 'photos'] }]);
  assert.deepEqual(updates, []);
  await checkListings(db, true);
  assert.deepEqual(updates, [['forged', { distanceKm: 10 }]]);
});

test('the check reports inspection marks the activity log does not account for, and removes them when asked', async () => {
  const pin = { university: 'Cairo University, Giza', lat: 30.1177, lng: 31.2101, distanceKm: 10 };
  const mark = { date: '2026-11-20', note: 'Visited.', at: 1 };
  const stored = {
    genuine: { ...pin, inspection: mark },
    planted: { ...pin, inspection: mark },
    removedOnly: { ...pin, inspection: 'yes' },
    plain: pin,
  };
  const log = [
    { targetId: 'genuine', action: 'listing_featured' },
    { targetId: 'genuine', action: 'listing_inspected' },
    // Other actions on a listing do not account for a mark.
    { targetId: 'planted', action: 'listing_featured' },
    { targetId: 'removedOnly', action: 'listing_inspection_removed' },
  ];
  const updates = [];
  const queried = [];
  const db = {
    collection: (name) => name === 'adminLog'
      ? {
        where: (field, op, id) => ({
          get: async () => {
            assert.deepEqual([field, op], ['targetId', '==']);
            queried.push(id);
            return { docs: log.filter((e) => e.targetId === id).map((e) => ({ data: () => e })) };
          },
        }),
      }
      : {
        get: async () => ({
          docs: Object.entries(stored).map(([id, data]) => ({
            id,
            data: () => data,
            ref: { update: async (change) => updates.push([id, Object.keys(change)]) },
          })),
        }),
      },
  };
  const dry = await checkListings(db, false);
  assert.deepEqual(dry.unloggedInspections, ['planted', 'removedOnly']);
  assert.deepEqual(dry.overLimits, []);
  assert.deepEqual(queried, ['genuine', 'planted', 'removedOnly']);
  assert.deepEqual(updates, []);
  await checkListings(db, true);
  assert.deepEqual(updates, [['planted', ['inspection']], ['removedOnly', ['inspection']]]);
});

test('a university named like an Object property is not a campus', () => {
  assert.equal(distanceFor('toString', 30, 31), null);
  assert.equal(distanceFor('constructor', 30, 31), null);
  assert.equal(distanceFor('__proto__', 30, 31), null);
});
