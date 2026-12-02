'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { overLimits, exceedsCap, LISTING_CAP } = require('../lib/listing');

test('a listing with rooms outside 1 to 50 is reported; an absent count is not', () => {
  for (const rooms of [0, 51, 2.5, '3', null]) {
    assert.deepEqual(overLimits({ rooms }), ['rooms'], `rooms ${JSON.stringify(rooms)}`);
  }
  for (const rooms of [1, 2, 50]) assert.deepEqual(overLimits({ rooms }), [], `rooms ${rooms}`);
  assert.deepEqual(overLimits({ title: 'x' }), []);
});

test('an inspection mark is a known field: it does not stop the owner editing the listing', () => {
  assert.deepEqual(overLimits({ inspection: { date: '2026-11-20', note: 'Visited.', at: 1 } }), []);
});

test('the landlord cap is 50 listings', () => {
  assert.equal(LISTING_CAP, 50);
  assert.equal(exceedsCap(50), false);
  assert.equal(exceedsCap(51), true);
});
