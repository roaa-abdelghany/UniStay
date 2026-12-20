'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { normalizeText, findDuplicateOf, similarRent } = require('../lib/listing-quality');

const flat = (id, over = {}) => ({
  id,
  address: '12 Tahrir St, Dokki',
  university: 'Cairo University, Giza',
  monthlyRent: 3500,
  createdAt: 1000,
  ...over,
});

test('text is compared without case, punctuation, spacing, Arabic marks or Arabic digits', () => {
  assert.equal(normalizeText('12 Tahrir St.,  Dokki'), normalizeText('12 tahrir st dokki'));
  assert.equal(normalizeText('شارع ١٢ التحرير'), normalizeText('شارع 12 التحرير'));
  assert.equal(normalizeText('أحمد'), normalizeText('احمد'));
  assert.equal(normalizeText(null), '');
});

test('the same address, university and about the same rent is a repeat of the older listing', () => {
  const original = flat('a', { createdAt: 1000 });
  const repost = flat('b', { address: '12 tahrir st dokki', monthlyRent: 3600, createdAt: 2000 });
  assert.equal(findDuplicateOf(repost, [original, repost]), 'a');
});

test('the older listing is never marked as a repeat of the newer one', () => {
  const original = flat('a', { createdAt: 1000 });
  const repost = flat('b', { createdAt: 2000 });
  assert.equal(findDuplicateOf(original, [original, repost]), null);
});

test('another address, university or a very different rent is not a repeat', () => {
  const original = flat('a');
  assert.equal(findDuplicateOf(flat('b', { address: '14 Tahrir St, Dokki', createdAt: 2000 }), [original]), null);
  assert.equal(findDuplicateOf(flat('b', { university: 'Ain Shams University', createdAt: 2000 }), [original]), null);
  assert.equal(findDuplicateOf(flat('b', { monthlyRent: 6000, createdAt: 2000 }), [original]), null);
});

test('an address too short to tell flats apart never counts', () => {
  const a = flat('a', { address: 'Giza' });
  assert.equal(findDuplicateOf(flat('b', { address: 'Giza', createdAt: 2000 }), [a]), null);
});

test('with several originals the oldest is named', () => {
  const list = [flat('c', { createdAt: 500 }), flat('a', { createdAt: 300 }), flat('d', { createdAt: 900 })];
  assert.equal(findDuplicateOf(flat('z', { createdAt: 2000 }), list), 'a');
});

test('rents within 10 % or 200 EGP are similar; others and non-numbers are not', () => {
  assert.equal(similarRent(3500, 3800), true);
  assert.equal(similarRent(1000, 1190), true);
  assert.equal(similarRent(3500, 4000), false);
  assert.equal(similarRent('x', 3500), false);
});
