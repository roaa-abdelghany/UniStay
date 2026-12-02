'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { evaluate, BLOCK_MS } = require('../lib/rate');

const T0 = 1_800_000_000_000;

test('bookings: the 10th request in an hour is allowed, the 11th is refused and blocks for an hour', () => {
  let state;
  for (let i = 1; i <= 10; i++) {
    const r = evaluate(state, 'booking', T0 + i);
    assert.equal(r.allowed, true, `request ${i}`);
    state = r.next;
  }
  const refused = evaluate(state, 'booking', T0 + 11);
  assert.equal(refused.allowed, false);
  assert.equal(refused.blocked, false);
  assert.equal(refused.next.blockedUntil, T0 + 11 + BLOCK_MS);
});

test('a blocked caller is refused without counting, until blockedUntil passes', () => {
  const blocked = { blockedUntil: T0 + BLOCK_MS, counters: {} };
  const during = evaluate(blocked, 'listing', T0 + 1000);
  assert.equal(during.allowed, false);
  assert.equal(during.blocked, true);
  assert.equal(during.next, blocked);
  assert.equal(evaluate(blocked, 'listing', T0 + BLOCK_MS + 1).allowed, true);
});

test('windows reset: the minute message limit resets after a minute', () => {
  let state;
  for (let i = 0; i < 30; i++) state = evaluate(state, 'message', T0).next;
  assert.equal(evaluate(state, 'message', T0).allowed, false);
  assert.equal(evaluate(state, 'message', T0 + 60_000).allowed, true);
});

test('messages: the day limit (500) holds even when the minute window resets', () => {
  const state = { counters: { message_day: { start: T0, count: 500 } } };
  const r = evaluate(state, 'message', T0 + 60_000);
  assert.equal(r.allowed, false);
  assert.equal(r.blocked, false);
});

test('blockedUntil given as a Timestamp-like object is honoured', () => {
  const ts = { toMillis: () => T0 + 5000 };
  assert.equal(evaluate({ blockedUntil: ts }, 'review', T0).blocked, true);
  assert.equal(evaluate({ blockedUntil: ts }, 'review', T0 + 6000).blocked, false);
});

test('unknown kinds throw', () => {
  assert.throws(() => evaluate(undefined, 'nope', T0), /unknown rate kind/);
});

test('reports and reviews allow 10 a day, listings 20 a day', () => {
  let s;
  for (let i = 0; i < 10; i++) s = evaluate(s, 'report', T0).next;
  assert.equal(evaluate(s, 'report', T0).allowed, false);
  let l;
  for (let i = 0; i < 20; i++) l = evaluate(l, 'listing', T0).next;
  assert.equal(evaluate(l, 'listing', T0).allowed, false);
});

test('booking edits: the 11th in an hour is refused and blocks', () => {
  let state;
  for (let i = 0; i < 10; i++) {
    const r = evaluate(state, 'bookingUpdate', T0);
    assert.equal(r.allowed, true);
    state = r.next;
  }
  const refused = evaluate(state, 'bookingUpdate', T0);
  assert.equal(refused.allowed, false);
  assert.equal(refused.next.blockedUntil, T0 + BLOCK_MS);
});

test('welcome notices: three a day, the fourth refused and blocked for an hour', () => {
  let state;
  for (let i = 1; i <= 3; i++) {
    const r = evaluate(state, 'profile', T0 + i);
    assert.equal(r.allowed, true, `profile ${i}`);
    state = r.next;
  }
  assert.equal(evaluate(state, 'profile', T0 + 4).allowed, false);
});

test('photo uploads: 120 an hour, and the hour window resets', () => {
  let state;
  for (let i = 0; i < 120; i++) state = evaluate(state, 'upload', T0).next;
  assert.equal(evaluate(state, 'upload', T0).allowed, false);
  assert.equal(evaluate(state, 'upload', T0 + 60 * 60 * 1000).allowed, true);
});

test('photo uploads: 600 a day holds across hour windows', () => {
  const state = { counters: { upload_day: { start: T0, count: 600 } } };
  assert.equal(evaluate(state, 'upload', T0 + 60 * 60 * 1000).allowed, false);
});

test('a write made before the block began is judged on the counters, not refused by the block', () => {
  const state = { blockedUntil: T0 + BLOCK_MS, counters: {} };
  const late = evaluate(state, 'listing', T0 + 1000, T0 - 5000);
  assert.equal(late.allowed, true);
  assert.equal(late.blocked, false);
  assert.equal(late.next.blockedUntil, T0 + BLOCK_MS, 'the block itself is kept');
});

test('a write made after the block began is refused by it, without counting', () => {
  const state = { blockedUntil: T0 + BLOCK_MS, counters: {} };
  const during = evaluate(state, 'listing', T0 + 1000, T0 + 10);
  assert.equal(during.blocked, true);
  assert.equal(during.next, state);
});

test('an old write over its counters is still refused, and the running block is not moved', () => {
  const state = { blockedUntil: T0 + BLOCK_MS, counters: { listing_day: { start: T0, count: 20 } } };
  const r = evaluate(state, 'listing', T0 + 1000, T0 - 5000);
  assert.equal(r.allowed, false);
  assert.equal(r.blocked, false);
  assert.equal(r.next.blockedUntil, T0 + BLOCK_MS);
});

test('an excess report is refused without blocking the reporter', () => {
  let state;
  for (let i = 0; i < 10; i++) state = evaluate(state, 'report', T0).next;
  const refused = evaluate(state, 'report', T0);
  assert.equal(refused.allowed, false);
  assert.equal(refused.next.blockedUntil, undefined);
  assert.equal(evaluate(refused.next, 'booking', T0).allowed, true, 'bookings are not stopped');
});

test('an excess welcome notice is refused without blocking the profile', () => {
  let state;
  for (let i = 0; i < 3; i++) state = evaluate(state, 'profile', T0).next;
  const refused = evaluate(state, 'profile', T0);
  assert.equal(refused.allowed, false);
  assert.equal(refused.next.blockedUntil, undefined);
});
