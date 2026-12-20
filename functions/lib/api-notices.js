'use strict';

// The UniStay API (api/) keeps bookings, chat and billing in its own database, so the triggers on Firestore never see
// them. It writes what it wants said to `apiNotices/{eventId}` (only the server may); index.js relays each one here
// through the same notify() the triggers use: inbox entry, push, language, the user's push setting.

// What the API may ask for, and the notice each becomes. Anything else is dropped (and logged): the API is trusted
// to write here, but it does not get to invent notice codes the apps cannot show.
const PLAIN = [
  'booking_status', 'order_paid', 'order_rejected', 'order_refunded', 'plan_expiring',
  'listings_over_limit', 'listings_paused', 'chat_message', 'support_reply',
];

/**
 * { code, args, bookingId } to hand to notify(), or null when the code is not one the API may send.
 * `booking_request` (to the landlord) and `booking_asked` (to the student) pick the visit or the move-in wording.
 */
function mapApiNotice(n) {
  if (!n || typeof n.uid !== 'string' || !n.uid || typeof n.code !== 'string') return null;
  const args = {};
  for (const [k, v] of Object.entries(n.args && typeof n.args === 'object' ? n.args : {})) args[k] = v == null ? '' : String(v);
  const bookingId = typeof args.bookingId === 'string' && args.bookingId ? args.bookingId : undefined;
  delete args.bookingId;
  const visit = args.kind !== 'booking';
  delete args.kind;
  if (n.code === 'booking_request') return { code: visit ? 'new_visit_request' : 'new_booking_request', args, bookingId };
  if (n.code === 'booking_asked') return { code: visit ? 'visit_scheduled' : 'booking_sent', args, bookingId };
  if (PLAIN.includes(n.code)) return { code: n.code, args, bookingId };
  return null;
}

module.exports = { mapApiNotice, PLAIN };
