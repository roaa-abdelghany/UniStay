'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { TEXT, TYPE_FOR_CODE, render, messagePush, stringArgs } = require('../lib/messages');

const CODES = [
  'welcome', 'visit_scheduled', 'booking_sent', 'new_visit_request', 'new_booking_request',
  'booking_status', 'booking_invalid', 'listing_published', 'listing_limit', 'verification_expired',
  'message_refused', 'fridge_alarm', 'fridge_verdict', 'chore_check', 'chore_done', 'chore_refused',
  'order_paid', 'order_rejected', 'order_refunded', 'plan_expiring', 'listings_over_limit', 'listings_paused',
  'chat_message', 'support_reply',
];
const ARGS = {
  welcome: { name: 'Sam', role: 'student' },
  visit_scheduled: { property: 'Nile View Flat', date: '2026-12-05' },
  booking_sent: { property: 'Nile View Flat', date: '2026-12-05' },
  new_visit_request: { student: 'Sam', property: 'Nile View Flat', date: '2026-12-05', time: '10:00' },
  new_booking_request: { student: 'Sam', property: 'Nile View Flat', date: '2026-12-05' },
  booking_status: { property: 'Nile View Flat', status: 'Accepted', date: '2026-12-05', time: '10:00' },
  booking_invalid: { property: 'Nile View Flat', reason: 'past' },
  listing_published: { property: 'Nile View Flat' },
  listing_limit: { property: 'Nile View Flat' },
  verification_expired: {},
  message_refused: { property: 'Nile View Flat' },
  fridge_alarm: { name: 'Sam', item: 'milk' },
  fridge_verdict: { item: 'milk' },
  chore_check: { task: 'Dishes' },
  chore_done: { task: 'Dishes', points: 10 },
  chore_refused: { task: 'Dishes' },
  order_paid: { item: 'Boost 7 days', receipt: 'UNI-2026-000001' },
  order_rejected: { item: 'Boost 7 days', reason: 'Amount does not match' },
  order_refunded: { item: 'Boost 7 days', amount: '120' },
  plan_expiring: { plan: 'Pro', days: 7 },
  listings_over_limit: { count: 2, days: 7 },
  listings_paused: { count: 2 },
  chat_message: { from: 'Omar', property: 'Nile View Flat' },
  support_reply: { subject: 'Payment question' },
};

test('every code has English and Arabic text and an inbox type', () => {
  for (const code of CODES) {
    assert.ok(TEXT.en[code], `en ${code}`);
    assert.ok(TEXT.ar[code], `ar ${code}`);
    assert.ok(TYPE_FOR_CODE[code], `type ${code}`);
  }
  assert.equal(Object.keys(TEXT.en).length, CODES.length);
});

test('English rendering fills every placeholder', () => {
  for (const code of CODES) {
    const { title, body } = render(code, ARGS[code], 'en');
    assert.ok(title.length > 0, code);
    assert.doesNotMatch(title + body, /\{\w+\}/, code);
  }
  assert.equal(render('booking_invalid', { property: 'X', reason: 'full' }, 'en').body, 'X: the listing is fully booked.');
  assert.equal(render('welcome', { name: 'Sam', role: 'landlord' }, 'en').body, 'Hi Sam, your landlord account is ready.');
});

test('Arabic rendering is used for ar and falls back to English for other languages', () => {
  const ar = render('listing_published', { property: 'X' }, 'ar');
  assert.match(ar.title, /[؀-ۿ]/);
  assert.equal(render('listing_published', { property: 'X' }, 'fr').title, 'Listing published');
  assert.equal(
    render('booking_status', { property: 'X', status: 'Accepted', date: 'd', time: 't' }, 'ar').body,
    'X بتاريخ d الساعة t: مقبول.',
  );
});

test('every reason a request can be closed for is worded in English and Arabic', () => {
  for (const reason of ['past', 'full', 'duplicate', 'slot', 'removed', 'unavailable']) {
    const en = render('booking_invalid', { property: 'X', reason }, 'en').body;
    const ar = render('booking_invalid', { property: 'X', reason }, 'ar').body;
    assert.doesNotMatch(en, /^X: \.$/, reason);
    assert.match(ar, /[؀-ۿ]/, reason);
  }
  assert.equal(
    render('booking_invalid', { property: 'X', reason: 'slot' }, 'en').body,
    'X: that visit time is already taken.',
  );
  assert.equal(render('booking_invalid', { property: 'X', reason: 'removed' }, 'ar').body, 'X: تمت إزالة العقار.');
});

test('unknown codes throw instead of writing an empty notification', () => {
  assert.throws(() => render('payment_due', {}, 'en'), /unknown notification code/);
});

test('missing args render as empty text', () => {
  assert.equal(render('listing_published', {}, 'en').body, ' is now live.');
});

test('chat push names the sender and previews at most 100 characters', () => {
  const p = messagePush('en', 'Sam', 'x'.repeat(300));
  assert.equal(p.title, 'New message');
  assert.equal(p.body, `Sam: ${'x'.repeat(100)}`);
  assert.equal(messagePush('ar', 'Sam', 'hi').title, 'رسالة جديدة');
});

test('chat push never splits an emoji at the cut', () => {
  const kept = `${'a'.repeat(99)}\u{1F600}`;
  const { body } = messagePush('en', 'Sam', `${kept}tail`);
  assert.equal(body, `Sam: ${kept}`);
  assert.equal(body.isWellFormed(), true);
});

test('a booking notice without a listing title or student name says so', () => {
  assert.equal(
    render('new_visit_request', { date: 'd', time: 't' }, 'en').body,
    'A student asked to visit a listing on d at t.',
  );
  assert.match(render('booking_status', { status: 'Cancelled' }, 'ar').body, /أحد العقارات/);
});

test('stored args are strings', () => {
  assert.deepEqual(stringArgs({ a: 1, b: null, c: 'x' }), { a: '1', b: '', c: 'x' });
});

test('an inbox entry expires 90 days after it was written', () => {
  const { inboxEntry } = require('../lib/notify');
  const entry = inboxEntry('welcome', { name: 'Sam', role: 'student' });
  assert.equal(entry.expireAt.toMillis() - entry.createdAt, 90 * 24 * 60 * 60 * 1000);
  const { fieldOverrides } = require('../../firestore.indexes.json');
  assert.ok(fieldOverrides.some((o) => o.collectionGroup === 'notifications' && o.fieldPath === 'expireAt' && o.ttl));
});
