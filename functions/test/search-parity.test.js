'use strict';
// The assistant and the apps read typed text the same way. These cases are shared with
// packages/unistay_domain/test/search_parser_test.dart, so a difference between them fails one of
// the two. The expected `rest` is the apps' alone.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { normalize, understand, vocabulary } = require('../lib/assistant');
const { wordsOf, keywordsFor } = require('../lib/text');
const { walkingMinutes } = require('../lib/campus');
const cases = require(path.join(__dirname, '../../packages/unistay_domain/test/fixtures/search_cases.json'));

test('the word tables are the ones the apps hold', () => {
  assert.deepEqual(vocabulary, cases.vocabulary);
});

test('normalises as the apps do', () => {
  for (const [text, expected] of cases.normalise) assert.equal(normalize(text), expected, text);
});

test('splits and folds words as the apps do', () => {
  for (const [text, expected] of cases.words) {
    assert.deepEqual(wordsOf(text).map((w) => [w.raw, w.folded, w.stem]), expected, text);
  }
});

test('builds the keywords the apps build', () => {
  for (const { fields, keywords } of cases.keywords) {
    assert.deepEqual(keywordsFor(fields), keywords, fields[0]);
  }
});

test('works out walking times as the apps do', () => {
  assert.ok(cases.walking.length > 3);
  for (const [km, minutes] of cases.walking) assert.equal(walkingMinutes(km), minutes, `${km} km`);
});

test('reads every shared sentence as the apps do', () => {
  assert.ok(cases.sentences.length > 30);
  for (const { text, parsed } of cases.sentences) {
    assert.deepEqual(understand(text, cases.areas).filters, parsed, text);
  }
});
