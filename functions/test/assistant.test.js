'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  PER_WINDOW, WINDOW_MS, PER_DAY, DAY_MS, dayUsedUp, normalize, priceRange, understand, search, reply, countMessage,
} = require('../lib/assistant');

const listing = (id, over = {}) => ({
  id,
  title: `Listing ${id}`,
  area: 'Dokki',
  university: 'Cairo University, Giza',
  type: 'Apartment',
  gender: 'Any',
  availability: 'Available',
  monthlyRent: 3000,
  distanceKm: 1,
  rating: 4,
  reviewCount: 5,
  furnished: true,
  amenities: ['Wi-Fi'],
  photos: ['https://example.com/p.jpg'],
  landlordId: 'secret-landlord',
  landlordName: 'Private Name',
  landlordPhone: '+20 100 000 0000',
  ...over,
});

test('normalises Arabic spelling and digits', () => {
  assert.equal(normalize('أوضة إلى ٣٠٠٠'), 'اوضه الي 3000');
  assert.equal(normalize('Under 3,500 EGP'), 'under 3500 egp');
});

test('reads price phrases in both languages', () => {
  assert.deepEqual(priceRange(normalize('room under 3000')), { minRent: null, maxRent: 3000 });
  assert.deepEqual(priceRange(normalize('something below 4k')), { minRent: null, maxRent: 4000 });
  assert.deepEqual(priceRange(normalize('شقة أقل من ٣٠٠٠')), { minRent: null, maxRent: 3000 });
  assert.deepEqual(priceRange(normalize('between 2000 and 3500')), { minRent: 2000, maxRent: 3500 });
  assert.deepEqual(priceRange(normalize('more than 5000 egp')).minRent, 5000);
  assert.deepEqual(priceRange(normalize('3 rooms on the 2nd floor')), { minRent: null, maxRent: null });
});

test('turns a sentence into filters', () => {
  const { intent, filters } = understand('cheap private room for girls near Ain Shams with wifi and AC under 3500');
  assert.equal(intent, 'search');
  assert.equal(filters.university, 'Ain Shams University');
  assert.equal(filters.type, 'Private Room');
  assert.equal(filters.gender, 'Female');
  assert.deepEqual(filters.amenities, ['Wi-Fi', 'Air Conditioning']);
  assert.equal(filters.maxRent, 3500);
  assert.equal(filters.sort, 'price');
});

test('understands Egyptian Arabic', () => {
  const { intent, filters } = understand('عايز شقة شباب قريبة من جامعة القاهرة في الدقي فيها تكييف', ['Dokki', 'Maadi']);
  assert.equal(intent, 'search');
  assert.equal(filters.type, 'Apartment');
  assert.equal(filters.gender, 'Male');
  assert.equal(filters.university, 'Cairo University, Giza');
  assert.equal(filters.area, 'Dokki');
  assert.deepEqual(filters.amenities, ['Air Conditioning']);
  assert.equal(filters.sort, 'distance');
});

test('"female" is not read as male, and "bedroom" is not a bed', () => {
  assert.equal(understand('female apartment').filters.gender, 'Female');
  assert.equal(understand('2 bedroom flat').filters.type, 'Apartment');
});

test('answers app questions, and searches when conditions are given', () => {
  assert.equal(understand('How do I book a visit?').topic, 'booking');
  assert.equal(understand('Is it safe to pay a deposit?').topic, 'safety');
  assert.equal(understand('ازاي الغي الحجز').topic, 'cancel');
  assert.equal(understand('how do I delete my account').topic, 'account');
  assert.equal(understand('book a shared room under 2500').intent, 'search');
  assert.equal(understand('hello').intent, 'greeting');
  assert.equal(understand('qwerty').intent, 'unknown');
});

test('searches by every condition and sorts as asked', () => {
  const all = [
    listing('a', { monthlyRent: 3500 }),
    listing('b', { monthlyRent: 2500 }),
    listing('c', { monthlyRent: 2000, availability: 'Fully Booked' }),
    listing('d', { monthlyRent: 2200, gender: 'Male' }),
    listing('e', { monthlyRent: 2100, amenities: [] }),
  ];
  const found = search(all, { gender: 'Female', amenities: ['Wi-Fi'], maxRent: 3600, sort: 'price' });
  assert.deepEqual(found.map((l) => l.id), ['b', 'a']);
});

test('replies with listing cards that carry no landlord details', () => {
  const r = reply('apartment under 4000', 'en', [listing('a')]);
  assert.equal(r.intent, 'search');
  assert.match(r.text, /1 place/);
  assert.equal(r.listings[0].id, 'a');
  assert.doesNotMatch(JSON.stringify(r), /secret-landlord|Private Name|\+20 100/);
});

test('a card carries the day of an inspection, and not its note', () => {
  const inspection = { date: '2026-11-20', note: 'Private remark', at: 1 };
  const r = reply('apartment under 4000', 'en', [listing('a', { inspection }), listing('b', { rating: 3 })]);
  assert.deepEqual(r.listings.map((l) => [l.id, l.inspectedOn]), [['a', '2026-11-20'], ['b', '']]);
  assert.doesNotMatch(JSON.stringify(r), /Private remark/);
});

test('answers in Arabic when asked in Arabic, whatever the app language', () => {
  const r = reply('شقة أقل من 4000', 'en', [listing('a')]);
  assert.match(r.text, /وجدت/);
});

test('drops facilities when nothing has them, and says so', () => {
  const r = reply('apartment with parking', 'en', [listing('a')]);
  assert.match(r.text, /Nothing has all of those facilities/);
  assert.equal(r.listings.length, 1);
});

test('says when nothing matches', () => {
  const r = reply('apartment under 1000', 'en', [listing('a')]);
  assert.equal(r.listings.length, 0);
  assert.match(r.text, /Nothing matches/);
});

test('limits messages per window', () => {
  let usage = null;
  for (let i = 0; i < PER_WINDOW; i++) usage = countMessage(usage, 1000);
  assert.equal(usage.count, PER_WINDOW);
  assert.equal(countMessage(usage, 2000), null);
  assert.equal(countMessage(usage, 1000 + WINDOW_MS).count, 1);
});

test('limits messages per day, from the day\'s first message', () => {
  let usage = null;
  // Spread over windows, so that only the day's limit can refuse.
  for (let i = 0; i < PER_DAY; i++) usage = countMessage(usage, 1000 + Math.floor(i / PER_WINDOW) * WINDOW_MS);
  assert.equal(usage.dayCount, PER_DAY);
  const later = 1000 + DAY_MS - 1;
  assert.equal(countMessage(usage, later), null);
  assert.equal(dayUsedUp(usage, later), true);
  const next = countMessage(usage, 1000 + DAY_MS);
  assert.deepEqual([next.count, next.dayCount], [1, 1]);
});

test('a window that is used up is not the day', () => {
  let usage = null;
  for (let i = 0; i < PER_WINDOW; i++) usage = countMessage(usage, 1000);
  assert.equal(dayUsedUp(usage, 1000), false);
});

test('a listing hidden from students is never shown, nor read for its area', () => {
  const listings = [
    listing('open', { hidden: false }),
    listing('unmarked'),
    listing('gone', { hidden: true, monthlyRent: 1000, area: 'Zamalek' }),
  ];
  const found = reply('apartment under 5000', 'en', listings);
  assert.deepEqual(found.listings.map((l) => l.id).sort(), ['open', 'unmarked']);
  // Neither the exact search nor the one that drops the facilities brings it back.
  assert.deepEqual(reply('apartment with parking under 1500', 'en', listings).listings, []);
  assert.deepEqual(reply('apartment under 1500', 'en', listings).listings, []);
  const only = reply('room in zamalek', 'en', [listings[2]]);
  assert.deepEqual(only.listings, []);
  assert.doesNotMatch(only.text, /zamalek/i);
});

test('a "nearest" with no university compares from one campus, the student’s own, and says which', () => {
  const msa = 'MSA University, October';
  const o6u = '6th of October University';
  const all = [
    // 0.2 km from its own campus, which is some kilometres from MSA's.
    listing('close-to-own', { university: 'Ain Shams University', distanceKm: 0.2, lat: 30.0788, lng: 31.285 }),
    listing('msa', { university: msa, distanceKm: 1.5 }),
    listing('by-msa', { university: o6u, distanceKm: 2.5, lat: 29.9603, lng: 30.9582 }),
  ];
  const r = reply('nearest apartment', 'en', all, msa);
  assert.deepEqual(r.listings.map((l) => [l.id, l.distanceFrom]), [['by-msa', msa], ['msa', msa], ['close-to-own', msa]]);
  assert.match(r.text, /nearest to MSA University/);
  assert.match(reply('اقرب شقة', 'ar', all, msa).text, /الأقرب إلى جامعة MSA/);

  // With no campus of the student's to compare from, each card and the answer name whose distance it is.
  for (const none of [null, '', 'toString']) {
    const own = reply('nearest apartment', 'en', all, none);
    assert.deepEqual(own.listings.map((l) => [l.id, l.distanceFrom]), [
      ['close-to-own', 'Ain Shams University'], ['msa', msa], ['by-msa', o6u],
    ]);
    assert.match(own.text, /each distance is from that listing’s own university/);
  }

  // A university named in the message stands, and another order compares nothing.
  assert.deepEqual(reply('nearest apartment near MSA', 'en', all, o6u).listings.map((l) => [l.id, l.distanceFrom]),
    [['msa', '']]);
  const cheap = reply('cheap apartment', 'en', all, msa);
  assert.ok(cheap.listings.every((l) => l.distanceFrom === ''));
  assert.doesNotMatch(cheap.text, /nearest to|each distance/);
});

test('a walking time from a campus finds listings of every university near it, and measures from it', () => {
  const msa = 'MSA University, October';
  const o6u = '6th of October University';
  const all = [
    // Listed for another university, about 0.4 km north of MSA's campus.
    listing('near', { university: o6u, distanceKm: 2.5, lat: 29.9603, lng: 30.9582 }),
    listing('own-far', { university: msa, distanceKm: 3 }),
    listing('own-near', { university: msa, distanceKm: 0.5 }),
    // Another university's without a pin: its distance from MSA cannot be known.
    listing('no-pin', { university: o6u, distanceKm: 0.1 }),
  ];
  const r = reply('10 minutes walk from MSA, nearest', 'en', all);
  assert.deepEqual(r.listings.map((l) => [l.id, l.distanceKm, l.distanceFrom]), [
    ['near', 0.4, msa],
    ['own-near', 0.5, msa],
  ]);
  assert.match(r.text, /within about 10 min walk of MSA University/);
  assert.doesNotMatch(r.text, /near MSA/);
  assert.match(reply('شقة ١٠ دقايق مشي من MSA', 'ar', all).text, /على بعد حوالي 10 دقائق مشياً من جامعة MSA/);
  assert.match(reply('شقة ١٥ دقيقة مشي من MSA', 'ar', all).text, /حوالي 15 دقيقة مشياً/);

  // Without a university, each listing's own distance, and no campus on the card.
  const own = reply('5 minutes walk', 'en', all);
  assert.equal(own.intent, 'search');
  assert.deepEqual(own.listings.map((l) => [l.id, l.distanceFrom]), [['no-pin', '']]);

  // "Near" a university still means the listings listed for it.
  assert.deepEqual(reply('apartment near MSA', 'en', all).listings.map((l) => l.id), ['own-near', 'own-far']);
});
