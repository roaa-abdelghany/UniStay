# Phase 8 report: the Firebase bridge

Branch `phase-8-firebase-bridge`. Nothing deployed. 187 tests pass in `api/`; the type-check is clean.

* **Firebase sign-in tokens** (`src/auth/firebase.ts`): the API accepts the RS256 token the apps already hold. Checks: Google's current key (cached as long
  as Google says, refetched at most once a minute for an unknown key), issuer and audience = the project, not expired, not from the future, a subject.
  Anything else is anonymous. Our own sign-in token still works. Off unless `FIREBASE_PROJECT_ID` is set. A Firebase user not yet copied here is
  not an account (the services answer "sign in"): copy first, then switch the app.
* **Admin endpoints** (`/v1/admin/...`): search people (no password hashes), suspend / unsuspend (not yourself, not an administrator), stats for the
  dashboard front page, listing reports (people report once per listing; staff list and resolve or dismiss). Hiding a listing already existed.
* **Copy from Firestore** (`src/migrate/firestore.ts`, `scripts/copy-firestore.ts`): users, administrators and listings, by Firestore id, as an upsert
  (run it again any time; it keeps a password an account has since got). Lenient conversion of older shapes (timestamps, old availability labels),
  a report of what was skipped or dropped. It only reads Firestore, and refuses the real project unless `--production`.
  **Rehearsed against the Firestore emulator** with made-up old-style documents (`scripts/rehearse-copy.sh`): 4 users, 1 admin (1 unknown skipped),
  2 listings (1 without owner skipped) arrived as expected.
* Storage ports got what the copy and admin need (upsert user, search, suspend, counts, put listing, reports), memory and PostgreSQL, migration 005.

## Not done

* PostgreSQL adapters (incl. the new SQL) still unrun on a live database. The copy has only run into the memory store.
* Copy scripts for bookings, stays, reviews, favourites, chats, tickets, billing: each comes with its own stage.
* The apps still talk to Firebase: the Flutter side of the switch (a flagged API client, area by area) is the next big piece.
* Admin endpoints for editing the pricing catalog exist from Phase 4 (`/v1/billing/...`); the dashboard UI is not rewired.
