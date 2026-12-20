# Phase 5 report: accounts, listings and the rest of billing on the new API

Branch `phase-5-marketplace`, folder `api/`. Nothing deployed; the apps still use Firebase. This phase is a first
slice of the marketplace schema, chosen because billing depends on it: **who people are** and **what they list**.

## What was built

* **Sign-in** (`src/identity/`): register (student or landlord; an administrator is made only in the database),
  login, refresh, logout, `GET /v1/me`.
  * Passwords: scrypt with a random salt, cost stored in the hash. Only the hash is kept.
  * Wrong password and unknown email give the same answer and take the same time. Five wrong tries per email and thirty
    per address in 15 minutes are refused for a while.
  * Access tokens last 15 minutes. Refresh tokens last 30 days, are stored as SHA-256, and are **single use**: a
    spent token used again ends the whole sign-in (it was copied). Two refreshes at once give one new pair.
* **Listings** (`src/listings/`): create, edit, delete, my listings, one listing, search.
  * The owner can write only the owner's fields. `hidden`, `paused`, `featured`, `featuredUntil`, rating and counts
    are the server's and cannot be sent.
  * Students see live listings only (not hidden, not paused) and never the owner's phone; the owner and an
    administrator see everything. An administrator can hide a listing.
  * Photos must be https links. At most 100 listings per account.
  * Search: university, type, gender (mixed fits all), furnished, rent range, words; sort by recommended, price, newest;
    paging. "Recommended" puts at most one featured listing in every four results and never above an exact title match.
* **Billing parts left over from Phase 4**: listings over the plan are paused after a 7-day notice (never deleted), a
  listing made over the allowance is paused at once, a bigger plan or a refund re-checks, and the **daily upkeep**
  (ends boosts, plan notices at 7 and 1 days, receipt pictures removed 90 days after the decision) runs every 6 hours
  and on demand (`POST /v1/admin/billing/upkeep`).
* **Storage**: ports for accounts and listings with memory and PostgreSQL adapters (`migrations/002_*.sql`: password
  hash, unique email, refresh tokens). Billing now reads accounts through the accounts port.

## Tests (105)

Passwords, registration and sign-in rules, limits, refresh rotation and reuse, listing validation (every refusal),
who sees what, search and the featured spread, slots and the upkeep (ported from the Cloud Functions' scenarios),
HTTP end to end, and the storage contract (memory always; PostgreSQL when `TEST_DATABASE_URL` is set, as in CI).

## Not done, honestly

* **Still not run against a live PostgreSQL** on this PC (no password to a database that is not mine to guess). CI runs
  the contract tests on a throwaway PostgreSQL once GitHub Actions works again (billing issue on the account).
* **Not in this slice**: bookings and visits, chat (WebSocket), reviews, verification documents, favourites, support
  tickets, notifications and push (a log line stands in), file storage for photos and receipts (Cloudinary), email
  codes and Google sign-in, password reset, data migration from Firestore, and the apps' switch to this API.
* **Student email domains** are not checked at sign-up (the Firestore rules' list of 44 domains still needs your
  confirmation). The sign-up limit is per process; with several API processes a shared limiter (Redis) is needed.
* No OpenAPI, request ids or structured logging yet.
