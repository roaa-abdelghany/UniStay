'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { reviewerKey } = require('../lib/reviewers');

test('the review marker key is the SHA-256 of the lower-case address', () => {
  // The same vector as packages/unistay_core/test/reviewer_key_test.dart.
  const expected = '17e92ffbbbfca8445257c3bea9a93166fc597d8de77474772e8920f334b99388';
  assert.equal(reviewerKey('sam@cu.edu.eg'), expected);
  assert.equal(reviewerKey('Sam@CU.edu.eg'), expected);
  assert.notEqual(reviewerKey('sara@cu.edu.eg'), expected);
});
