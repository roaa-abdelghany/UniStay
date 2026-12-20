# Phase 9 report: the Flutter side of the API switch (listings first)

Branch `phase-9-flutter-api`. Nothing deployed. Off by default: a build without the flags behaves exactly as before.

## How it works

* **The flag** (`packages/unistay_core/lib/src/api/api_config.dart`): `--dart-define=UNISTAY_API_URL=https://api...` and `--dart-define=UNISTAY_API_AREAS=listings`.
  Going back is one build without them. (A per-user rollout, 10% then 50%, needs Remote Config: a later step.)
* **Sign-in stays with Firebase** (the hybrid plan): the app sends its Firebase ID token and the API accepts it (Phase 8). No sign-in rewrite.
* **`ApiClient`**: small JSON client, token on every call, timeouts, and the API's refusals become exceptions with the same codes the Cloud Functions use;
  a server that cannot be reached becomes the "network failed" failure the screens already show.
* **`ApiPropertyRepository`** implements the app's own `PropertyRepository`, so no screen changed: search (paged, all filters and sorts), one listing, by ids,
  featured, my listings, create/edit/delete, availability, views, the owner's phone (shared only with the owner, staff, and a student whose request is accepted).
  The "live" streams look again every 20 seconds (the API has no push yet).
* **Wiring**: `UniStayServices.firebase()` picks it only when the flag is on. The three apps needed no change.

## API changes this needed (found by comparing with the app's real words)

* The API used its own words for types, gender and availability. It now uses the apps': Apartment / Private Room / Shared Room / Bed, Any / Male / Female,
  Available / Few spaces left / Fully Booked (also in beds, the copy script and all tests).
* New filters: rooms, distance, amenities, featured; new sorts: distance, rating, and the apps' `price_asc` / `price_desc`.
* Nearby services take the apps' shape; `GET /v1/listings/:id/contact` and `POST /v1/listings/:id/view` (once per person), migration 006.

## Verified

* API: 191 tests pass, type-check clean. Flutter: 20 new tests (config, client, repository with a fake server) pass; `flutter analyze packages/unistay_core` is clean.
* **End to end**: the Dart repository ran against the real API process (memory mode): register, create, search, filter, the phone staying private, views,
  availability, delete, a refusal. `test/api_e2e_test.dart` (skipped unless `UNISTAY_API_E2E_URL` is set; the file says how).

## Not done (parity gaps: these still read Firestore, so use the flag on a staging copy, not for real users yet)

Map-ring search around a campus, `nearest`, `candidates`, `comparable`, daily stats, admin moderation page, pinning (`setFeatured`), `updateLandlordContact`, photo upload,
sample seeding. Free-text search is a plain "contains" in the API (Firestore uses keywords): results differ a little. PostgreSQL adapters are still unrun on a live database.
The other areas (bookings, chat, reviews, billing, support) each need their own repository, copy script and stage.
