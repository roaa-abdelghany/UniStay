'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { cairoToday, validateBooking } = require('../lib/booking');

const today = '2026-12-01';
const booking = (over = {}) => ({ id: 'b2', kind: 'visit', date: '2026-12-05', status: 'Pending', ...over });
const listing = (over = {}) => ({ availability: 'Available', ...over });

test('cairoToday uses the Cairo calendar, not UTC', () => {
  // 23:30 UTC on 28 Nov is already 29 Nov in Cairo (UTC+2 in winter).
  assert.equal(cairoToday(Date.UTC(2026, 10, 28, 23, 30)), '2026-11-29');
  assert.equal(cairoToday(Date.UTC(2026, 10, 28, 12, 0)), '2026-11-28');
});

test('a valid, future booking on an open listing passes', () => {
  assert.deepEqual(validateBooking({ booking: booking(), listing: listing(), others: [], today }), { ok: true });
});

test('a date before today is refused as past; today itself is allowed', () => {
  assert.deepEqual(
    validateBooking({ booking: booking({ date: '2026-11-30' }), listing: listing(), others: [], today }),
    { ok: false, reason: 'past' },
  );
  assert.equal(validateBooking({ booking: booking({ date: today }), listing: listing(), others: [], today }).ok, true);
});

test('a malformed date counts as past', () => {
  assert.equal(
    validateBooking({ booking: booking({ date: '01/12/2026' }), listing: listing(), others: [], today }).reason,
    'past',
  );
});

test('a missing listing or a fully booked one is refused as full', () => {
  assert.equal(validateBooking({ booking: booking(), listing: null, others: [], today }).reason, 'full');
  assert.equal(
    validateBooking({ booking: booking(), listing: listing({ availability: 'Fully Booked' }), others: [], today })
      .reason,
    'full',
  );
});

test('another active request by the same student for the same listing and kind is a duplicate', () => {
  const accepted = [booking({ id: 'old', status: 'Accepted', date: '2026-12-20' })];
  assert.equal(validateBooking({ booking: booking(), listing: listing(), others: accepted, today }).reason, 'duplicate');
  const pending = [booking({ id: 'old', status: 'Pending', date: today })];
  assert.equal(validateBooking({ booking: booking(), listing: listing(), others: pending, today }).reason, 'duplicate');
});

test('past, cancelled or rejected earlier requests, or another kind, do not count as duplicates', () => {
  const others = [
    booking({ id: 'a', status: 'Accepted', date: '2026-11-01' }),
    booking({ id: 'b', status: 'Cancelled', date: '2026-12-20' }),
    booking({ id: 'c', status: 'Rejected', date: '2026-12-20' }),
    booking({ id: 'd', status: 'Pending', date: '2026-12-20', kind: 'booking' }),
  ];
  assert.deepEqual(validateBooking({ booking: booking(), listing: listing(), others, today }), { ok: true });
});

test('the booking itself is never its own duplicate', () => {
  const others = [booking({ status: 'Pending', date: '2026-12-05' })];
  assert.deepEqual(validateBooking({ booking: booking(), listing: listing(), others, today }), { ok: true });
});

const { isCalendarDate, cairoMinutes, slotMinutes, stayEnd } = require('../lib/booking');

test('cairoMinutes is the Cairo time of day, in winter and in summer', () => {
  assert.equal(cairoMinutes(Date.UTC(2026, 11, 1, 8, 30)), 10 * 60 + 30); // UTC+2
  assert.equal(cairoMinutes(Date.UTC(2026, 6, 1, 8, 30)), 11 * 60 + 30); // UTC+3
  assert.equal(cairoMinutes(Date.UTC(2026, 11, 1, 22, 0)), 0); // midnight, not 24:00
});

test('slot times are read from the labels the apps offer', () => {
  assert.deepEqual(
    ['10:00 AM', '11:00 AM', '01:00 PM', '03:00 PM', '07:00 PM', '12:00 AM', '12:00 PM'].map(slotMinutes),
    [600, 660, 780, 900, 1140, 0, 720],
  );
  for (const other of ['Move-in', '10:00', '', undefined]) assert.equal(slotMinutes(other), null);
});

test('a visit slot earlier today is past; a later one, another day and a move-in are not', () => {
  const at = (over, minutes = 12 * 60) =>
    validateBooking({ booking: booking({ date: today, ...over }), listing: listing(), others: [], today, minutes });
  assert.deepEqual(at({ timeSlot: '11:00 AM' }), { ok: false, reason: 'past' });
  // The slot that starts this very minute has started.
  assert.deepEqual(at({ timeSlot: '01:00 PM' }, 13 * 60), { ok: false, reason: 'past' });
  assert.equal(at({ timeSlot: '01:00 PM' }, 13 * 60 - 1).ok, true);
  assert.equal(at({ timeSlot: '03:00 PM' }).ok, true);
  assert.equal(at({ timeSlot: '10:00 AM', date: '2026-12-02' }).ok, true);
  assert.equal(at({ kind: 'booking', timeSlot: 'Move-in' }, 23 * 60).ok, true);
});

test('a stay ends its months after it starts, 12 when not said, on a day the month has', () => {
  assert.equal(stayEnd('2026-09-01', 9), '2027-06-01');
  assert.equal(stayEnd('2026-09-01', null), '2027-09-01');
  assert.equal(stayEnd('2026-09-01', undefined), '2027-09-01');
  assert.equal(stayEnd('2027-01-31', 1), '2027-02-28');
  assert.equal(stayEnd('2027-11-30', 3), '2028-02-29');
  assert.equal(stayEnd('soon', 3), 'soon');
});

test('an accepted move-in counts as a duplicate until its stay ends; a pending one until its date', () => {
  const stay = (over) => booking({ id: 'old', kind: 'booking', date: '2026-09-01', durationMonths: 4, ...over });
  const check = (other, day = today) =>
    validateBooking({
      booking: booking({ kind: 'booking', date: '2028-06-01' }),
      listing: listing(),
      others: [other],
      today: day,
    });
  assert.equal(check(stay({ status: 'Accepted' })).reason, 'duplicate');
  assert.equal(check(stay({ status: 'Accepted' }), '2027-01-01').reason, 'duplicate');
  assert.equal(check(stay({ status: 'Accepted' }), '2027-01-02').ok, true);
  assert.equal(check(stay({ status: 'Pending' })).ok, true);
  assert.equal(check(stay({ status: 'Accepted', durationMonths: null }), '2027-09-01').reason, 'duplicate');
});

test('an impossible calendar date (2026-02-31) is refused as past, though its shape is right', () => {
  assert.equal(isCalendarDate('2026-02-31'), false);
  assert.equal(isCalendarDate('2026-02-29'), false);
  assert.equal(isCalendarDate('2028-02-29'), true);
  assert.deepEqual(validateBooking({ booking: booking({ date: '2026-02-31' }), listing: listing(), others: [], today }), {
    ok: false,
    reason: 'past',
  });
});
