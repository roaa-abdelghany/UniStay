'use strict';

// Booking checks run when a booking is created or rescheduled. Pure: the caller loads the listing
// and the student's other bookings for the same listing.

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
// A visit time as the apps offer it, e.g. '01:00 PM'.
const SLOT_RE = /^(\d{1,2}):(\d{2}) (AM|PM)$/;
const ACTIVE = ['Pending', 'Accepted'];
// How long a move-in lasts when the request does not say (Booking.defaultStayMonths in the apps).
const STAY_MONTHS = 12;

/** A yyyy-mm-dd string that is a real day (2026-02-31 is not). */
function isCalendarDate(s) {
  if (typeof s !== 'string' || !DATE_RE.test(s)) return false;
  const [y, m, d] = s.split('-').map(Number);
  const t = new Date(Date.UTC(y, m - 1, d));
  return t.getUTCFullYear() === y && t.getUTCMonth() === m - 1 && t.getUTCDate() === d;
}

/** Today's date (yyyy-mm-dd) on the Cairo calendar, the time zone the apps use. */
function cairoToday(nowMs = Date.now()) {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date(nowMs));
}

/** The time of day in Cairo, in minutes after midnight. */
function cairoMinutes(nowMs = Date.now()) {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Africa/Cairo',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(new Date(nowMs));
  const part = (type) => Number(parts.find((p) => p.type === type).value);
  return part('hour') * 60 + part('minute');
}

/** When a visit slot starts, in minutes after midnight; null for any other value. */
function slotMinutes(slot) {
  const match = typeof slot === 'string' ? SLOT_RE.exec(slot) : null;
  if (!match) return null;
  const [, hour, minute, half] = match;
  return ((Number(hour) % 12) + (half === 'PM' ? 12 : 0)) * 60 + Number(minute);
}

/**
 * The day a stay starting on `date` ends: `months` later (STAY_MONTHS when absent), on the last day
 * of that month when it is shorter. As Booking.endDate in the apps.
 */
function stayEnd(date, months) {
  if (!isCalendarDate(date)) return date;
  const [y, m, d] = date.split('-').map(Number);
  const month = m - 1 + (Number.isInteger(months) ? months : STAY_MONTHS);
  const lastOfMonth = new Date(Date.UTC(y, month + 1, 0)).getUTCDate();
  return new Date(Date.UTC(y, month, Math.min(d, lastOfMonth))).toISOString().slice(0, 10);
}

/** The last day a booking is still current: an accepted move-in lasts until its stay ends. */
function lastDay(booking) {
  return booking.status === 'Accepted' && booking.kind !== 'visit'
    ? stayEnd(booking.date, booking.durationMonths)
    : booking.date;
}

// A visit whose time today has already come. `minutes` is the time of day in Cairo.
function slotPassed(booking, today, minutes) {
  if (booking.kind !== 'visit' || booking.date !== today || minutes === undefined) return false;
  const start = slotMinutes(booking.timeSlot);
  return start !== null && start <= minutes;
}

/**
 * { ok: true } or { ok: false, reason } with reason 'past' | 'full' | 'duplicate'.
 * A missing listing counts as 'full' (it can no longer be booked).
 * `others` are the student's other bookings for the same listing (any kind, any status).
 * `today` and `minutes` are the date and time of day in Cairo when the request was made.
 */
function validateBooking({ booking, listing, others, today, minutes }) {
  if (!isCalendarDate(booking.date) || booking.date < today || slotPassed(booking, today, minutes)) {
    return { ok: false, reason: 'past' };
  }
  if (!listing || listing.availability === 'Fully Booked') {
    return { ok: false, reason: 'full' };
  }
  const duplicate = (others || []).some(
    (o) =>
      o.id !== booking.id &&
      o.kind === booking.kind &&
      ACTIVE.includes(o.status) &&
      typeof o.date === 'string' &&
      lastDay(o) >= today,
  );
  if (duplicate) return { ok: false, reason: 'duplicate' };
  return { ok: true };
}

module.exports = {
  cairoToday,
  cairoMinutes,
  slotMinutes,
  stayEnd,
  validateBooking,
  isCalendarDate,
  ACTIVE,
};
