# Phase 10 report: bookings and reviews through the API

Branch `phase-10-bookings-api`. Nothing deployed. Off by default, like Phase 9.

## What changed

* **Flags**: `--dart-define=UNISTAY_API_AREAS=listings,bookings,reviews` (any mix; each area is switched on its own).
* **`ApiBookingRepository`** (`packages/unistay_core/lib/src/api/`): every method of the app's `BookingRepository`.
  The API hands a person all their requests; the student's list, the landlord's lists (all, waiting, accepted ahead) and
  "between these two" are cut from that. A student's move sends the new day/time; a rejection sends its reason and note.
  The live lists look again every 15 seconds.
* **`ApiReviewRepository`**: list, star counts, several listings, find, can-review, add, delete. Only "latest reviews across all
  listings" (admin) still reads Firestore.
* **`api_poll.dart`**: the shared "look again every few seconds" helper (Phase 9's repository uses it too).

## API changes this needed (to match what Firestore already does)

* Rejection reason and note (`full` / `date` / `other`, note up to 300 characters), only on a landlord's rejection.
* `studentVerified` on a request and `verifiedStudent` on a review: set only when the Firebase token says the email is confirmed and it
  is a listed university address. The 44 domains are a copy of the rules' list; a test fails if the two ever differ.
* `GET /v1/listings/:id/can-review`.
* PostgreSQL fix found by CI's real database: a booking's status is read from its column (it was also stored inside the JSON and read stale).

## Verified

* API 202 tests, type-check clean. Flutter: `flutter analyze packages apps` clean; `unistay_core` 322 tests.
* 18 new Dart tests with a fake server, plus **end to end against the real API process**: a student asks, the landlord rejects with a reason
  (read back by the student), a duplicate is refused, a move goes back to waiting, a cancel, can-review false, a review refused without a stay.

## Not done

* **Favourites** live in the user profile repository, which is its own area (next).
* A request can only be dated today or later, so a review can't be completed end to end without waiting for a stay's start day; the rule is
  covered by the API's own tests.
* The API returns up to 500 requests per person; Firestore's "all of them" call has no such limit.
* The student's phone is sent to the landlord with the request, as in Firestore (the apps only show it after acceptance).
* Notifications: the API's notifier only writes a log line today (`logNotifier`), so a request or answer made through the API sends no push or in-app notice yet. Wiring the notifier to Firestore/FCM is needed before this area goes to real users.
* Until every area's parity gaps close, use the flags on a staging copy, not for real users.
