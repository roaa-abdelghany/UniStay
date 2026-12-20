'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { mapApiNotice, PLAIN } = require('../lib/api-notices');
const { TEXT, render } = require('../lib/messages');

test('a booking request picks the visit or the move-in wording and keeps the request to open', () => {
  assert.deepEqual(
    mapApiNotice({ uid: 'l', code: 'booking_request', args: { kind: 'visit', student: 'Sam', property: 'Flat', date: '2026-12-25', time: '10:00 AM', bookingId: 'b1' } }),
    { code: 'new_visit_request', args: { student: 'Sam', property: 'Flat', date: '2026-12-25', time: '10:00 AM' }, bookingId: 'b1' },
  );
  assert.equal(mapApiNotice({ uid: 'l', code: 'booking_request', args: { kind: 'booking' } }).code, 'new_booking_request');
  assert.equal(mapApiNotice({ uid: 's', code: 'booking_asked', args: { kind: 'visit' } }).code, 'visit_scheduled');
  assert.equal(mapApiNotice({ uid: 's', code: 'booking_asked', args: { kind: 'booking' } }).code, 'booking_sent');
});

test('the codes the apps already show pass through; arguments become text', () => {
  const m = mapApiNotice({ uid: 'u', code: 'plan_expiring', args: { plan: 'Pro', days: 7 } });
  assert.deepEqual(m, { code: 'plan_expiring', args: { plan: 'Pro', days: '7' }, bookingId: undefined });
  assert.equal(mapApiNotice({ uid: 'u', code: 'booking_status', args: { status: 'Accepted', bookingId: 'b9' } }).bookingId, 'b9');
});

test('anything else, or a notice without a person, is dropped', () => {
  assert.equal(mapApiNotice({ uid: 'u', code: 'delete_everything', args: {} }), null);
  assert.equal(mapApiNotice({ uid: '', code: 'order_paid' }), null);
  assert.equal(mapApiNotice({ code: 'order_paid' }), null);
  assert.equal(mapApiNotice(null), null);
});

test('every notice the API can send has text in both languages', () => {
  const sample = { booking_status: { property: 'P', status: 'Accepted', date: 'd', time: 't' } };
  for (const code of [...PLAIN, 'new_visit_request', 'new_booking_request', 'visit_scheduled', 'booking_sent']) {
    assert.ok(TEXT.en[code] && TEXT.ar[code], code);
    assert.doesNotThrow(() => render(code, sample[code] || {}, 'ar'), code);
  }
});
