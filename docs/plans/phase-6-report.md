# Phase 6 report: bookings, reviews and favourites on the new API

Branch `phase-6-bookings`, folder `api/`. Nothing deployed; the apps still use Firebase.

## Built (`api/src/market/`, `migrations/003_market.sql`)

* **Visit and move-in requests.** A student asks for a visit or a booking. The server copies the listing's title, rent, photo
  and owner and the student's name and phone, so none can be forged. Rules follow `firestore.rules`: the same 7 time
  slots, real dates (Cairo calendar, not past, within a year), 1-24 months, notes up to 1000 characters, no request on
  your own, hidden or paused listing, 10 open requests at most, no identical open request.
* **Answers.** The landlord accepts, rejects or cancels; the student cancels or moves it (a move goes back to waiting).
  A day that has passed can only be cancelled or rejected. A visit time can be accepted once per listing, day and slot
  (two accepts at the same moment: one wins). The other side gets a notice.
* **Stays.** Accepting a move-in makes a stay; leaving Accepted before it begins removes it.
* **Reviews.** Only after the stay has begun, one per student and listing, six category stars, listing average and count
  kept in step (also on removal by the author or an administrator).
* **Favourites.** Save, list (only shown listings, without private fields), remove.
* Storage port with memory and PostgreSQL adapters; units of work lock per booking or listing (advisory locks in
  PostgreSQL).

## Tests: 137 in total, 32 new

Rules, request limits, answers, slot conflicts, concurrency, stays, reviews and ratings, favourites, HTTP end to end,
and the storage contract (memory always, PostgreSQL with `TEST_DATABASE_URL`).

## Not done, honestly

* PostgreSQL adapters still never run against a live database here.
* **Beds (capacity)**: Firestore holds one bed per accepted move-in against the listing's bed count; here only visit
  slots are protected. **Blocking users**, request rate limits, reply-time statistics, the "student verified" mark and
  the email-domain check are not ported.
* Chat, support tickets, verification documents, push and file storage are still to come; the apps still use Firebase.
