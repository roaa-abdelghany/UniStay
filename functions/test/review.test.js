'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { withoutReview } = require('../lib/review');
const { LISTING_CAP, exceedsCap } = require('../lib/listing');

test('removing a review undoes the running average', () => {
  // Three reviews averaging 4 (say 5, 4, 3). Removing the 3 leaves 5 and 4: average 4.5.
  assert.deepEqual(withoutReview(4, 3, 3), { rating: 4.5, reviewCount: 2 });
});

test('removing the only review resets the listing to zero', () => {
  assert.deepEqual(withoutReview(5, 1, 5), { rating: 0, reviewCount: 0 });
});

test('the cap is 50 listings: the 50th is kept, the 51st is refused', () => {
  assert.equal(LISTING_CAP, 50);
  assert.equal(exceedsCap(50), false);
  assert.equal(exceedsCap(51), true);
});
