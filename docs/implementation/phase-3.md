# Phase 3: search and analytics

No AI provider, no API keys, no outside services.

## P3-1 Landlord analytics from existing data

1. `/analytics` (all properties) and `/analytics/:id` (one property) in the landlord app and the
   landlord side of the combined app.
2. Each dashboard "Listing performance" row gets an arrow (mirrored in Arabic) to that property's
   page; the card gets "View all analytics". Rows on the all-properties page open the same pages.
3. Show: views, saves, requests by kind and status, acceptance and cancellation rates, rating and
   category scores, and a funnel views → saves → requests → accepted as horizontal bars. Sort the
   list by any of them. Say plainly that views and saves are lifetime totals.
4. Calculations are pure functions in the domain, with tests (zero data, division by zero).

## P3-2 Daily figures

`properties/{id}/dailyStats/{yyyyMMdd}` (Cairo date) `{landlordId, views, saves, requests,
accepted}`, incremented only by functions, idempotently (see `functions/lib/events.js`). Owner
and admin read. 7 / 30 / 90 day selector with a bar chart drawn with plain widgets. Remove with
the listing. Collecting starts at release: say so on the page.

## P3-3 Smarter search on the device

1. One text normaliser for Arabic (alef, ya, ta marbuta, diacritics, Arabic digits, leading
   "ال") used by keyword building and by queries, mirrored in JavaScript where keywords are
   built server-side, plus a backfill script for stored `keywords`.
2. Ignore filler words, so "flat near MSA with wifi" does not require every word.
3. Port the sentence parser of `functions/lib/assistant.js` to the domain (`parseSearch`): a
   submitted search that names a university, type, gender, facility or price sets the matching
   `FilterState` fields, shows removable chips, and searches the remaining words.
4. Landlords can enter up to 3 nearby services (type, name, distance) on the listing form;
   search gains a "near: transport / supermarket / pharmacy" filter.

## P3-4 Inspected badge

Admins can mark a listing inspected (date and short note) and remove the mark; cards and details
show "Inspected" with the date. Owners cannot write it. Logged in the admin activity log.
