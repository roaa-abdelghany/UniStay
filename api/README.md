# UniStay API (NestJS)

The backend that will replace the Cloud Functions. Firebase Authentication remains the sign-in provider; the API
verifies Firebase ID tokens and stores account profiles in PostgreSQL.

```
src/billing/rules.ts            ported from functions/lib/billing.js (pure rules; parity-tested against the original)
src/billing/billing.service.ts: orders, approvals, gifts, online payment, refunds, payment report
src/verification/: PostgreSQL-backed submissions, admin review and enforcement
src/storage/: private R2 images, file permissions, retention and short-lived signed reads
src/billing/store.ts: storage port; memory.store.ts and pg.store.ts implement it
src/payments/: provider interface and Paymob (ported, same fake-gateway tests)
src/identity/: PostgreSQL-backed profiles and administrator membership
src/listings/: validation, owner-only edits, public view and search
src/market/: visit and move-in requests, stays, reviews and favourites
src/auth/: Firebase ID-token verification and request guard
migrations/: PostgreSQL schema changes (001-009)
```

## Run

```powershell
cd api
npm install
$env:FIREBASE_PROJECT_ID = "your-firebase-project-id"
npm test
npm run build; npm start # in memory, or set DATABASE_URL for PostgreSQL (migrations run on start)
```

`GET /health` answers without a token. The API accepts only Firebase ID tokens; its former email/password and
refresh-token endpoints are disabled. After Firebase sign-up, the client calls `PUT /v1/me` with the profile fields
(`name`, `role`, optional `phone` and `avatarUrl`); the email and account ID come from the verified Firebase token.
`GET /v1/me` returns the PostgreSQL profile and its `admin` membership. Listings:
`GET /v1/listings` (search), `GET/POST/PATCH/DELETE /v1/listings/:id`, `GET /v1/my/listings`. Everything under `/v1` mirrors the callables of the Cloud Functions
(`POST /v1/billing/orders`, `.../orders/:id/review`, `.../pay-online`, `.../refund`, `PUT /v1/billing/catalog`,
`GET /v1/billing/payment-report`, `POST /v1/webhooks/paymob`). Errors keep the functions' codes:
`{ "error": { "code": "permission-denied", "message": "..." } }`.

Set `R2_ENDPOINT`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` and `R2_BUCKET` on the API server only; the R2 bucket
must remain private. Verification uploads require a verified, unsuspended student or landlord and are limited to
JPG/PNG/WebP/GIF under 8 MiB. Receipts require an eligible landlord and are limited to JPG/PNG/WebP under 5 MiB.
The API issues admin-only signed reads that expire within 60 seconds. Admin endpoints are
`GET /v1/admin/verifications`, `GET /v1/admin/verifications/counts`,
`GET /v1/admin/verifications/:userId/flags`, `POST /v1/admin/verifications/:userId/decision`, and
`GET /v1/admin/verifications/document-url`; `PUT /v1/admin/verifications/enforcement` controls enforcement. Users upload at
`POST /v1/verifications/me/documents` and submit at `PUT /v1/verifications/me`. Admin receipt viewing uses
`GET /v1/billing/receipt-url?path=...`. Configure the exact R2 CORS policy and web API origins in
`docs/RELEASE.md` before enabling the admin web client.

## Testing PostgreSQL

The storage contract tests run on memory always, and on PostgreSQL when you give them a database to write to
(they create a schema of their own and drop it afterwards):

```powershell
$env:TEST_DATABASE_URL = "postgres://user:pass@localhost:5432/unistay_test"; npm test
```

## Keeping two backends honest

Until Phase 5 retires the functions, `test/parity.spec.ts` runs the original `functions/lib/billing.js` and
`src/billing/rules.ts` on the same cases (catalog validation and its error words, prices at many moments, the order
state machine, plan and boost dates, refunds, allowances, reconciliation). `test/paymob.spec.ts` checks the ported
signature against the original. Change a rule in the functions first, then port it; the tests fail if they differ.

Admin routes require administrator membership: `GET /v1/admin/users?q=...&limit=...` searches profiles,
`GET /v1/admin/users/:id` reads one profile, and `POST /v1/admin/users/:id/suspended` suspends with
`{ "suspended": true, "reason": "..." }` or restores with `{ "suspended": false }`. Suspension reasons and
the deciding administrator are persisted. `GET /v1/admin/reports?status=open|resolved|dismissed` and
`POST /v1/admin/reports/:id` manage listing reports. Message, review, and booking reports use
`GET /v1/admin/{message|review|booking}-reports?closed=false&limit=50` and
`PATCH /v1/admin/{message|review|booking}-reports/:id` with a `resolved` or `dismissed` status.
`DELETE /v1/admin/bookings/:id` removes a reported booking. These routes and their records use the API stores
(PostgreSQL in production), not Firestore or Storage. `GET /v1/admin/stats` returns the dashboard totals.
Support uses `GET /v1/admin/support/tickets` for the staff inbox; admins read a ticket with
`GET /v1/support/tickets/:id`, reply with `POST /v1/support/tickets/:id/messages`, and change its status with
`PATCH /v1/support/tickets/:id`. The API checks administrator membership for staff inbox, replies, and staff
status changes; ticket messages and statuses are stored by the PostgreSQL-backed chat store.
Admin billing uses the `/v1/billing` API and PostgreSQL stores; approving, rejecting, and refunding orders are
administrator-only. The admin dashboard enables billing and verification through the API, keeps Paymob online
payments off, and uses private R2 storage for receipts and verification documents. Enable `listings,billing` in
`UNISTAY_API_AREAS` for billing because it depends on listings, and add `verification` when switching the app's
verification workflow to the API. Paymob checkout also requires
`PAYMOB_CHECKOUT_ENABLED=true`; leave it unset to keep checkout off. Refunds for existing Paymob payments remain
available when provider credentials are configured.
Listing moderation uses
`GET /v1/admin/listings`, `POST /v1/admin/listings/:id/featured`, `POST /v1/admin/listings/:id/hidden`, and
`POST /v1/admin/listings/:id/inspection`. Inspection writes include the listing details reviewed by the admin so
the API can refuse a stale mark. People can report a listing with `POST /v1/listings/:id/report`.
Phase 11: set `NOTIFY_VIA_FIRESTORE=1` (with `FIREBASE_PROJECT_ID` and Google credentials) and the API's notices go to people: it writes `apiNotices/{id}` in Firestore and the `relayApiNotice` Cloud Function turns each into the usual inbox entry and push. Off, they are only logged.
Copy from Firestore: `bash scripts/rehearse-copy.sh` (emulator rehearsal), `scripts/copy-firestore.ts` (the real one; refuses production without `--production`).

Phase 6 routes: `POST/GET /v1/bookings`, `GET/PATCH /v1/bookings/:id`, `GET/POST /v1/listings/:id/reviews`,
`DELETE /v1/listings/:id/reviews/:userId`, `GET /v1/favourites`, `PUT/DELETE /v1/favourites/:id`.
Phase 10 additions: `GET /v1/listings/:id/can-review` (stay begun and not yet reviewed), a rejection takes
`rejectReason` (`full` | `date` | `other`) and a `rejectNote` (300 characters), and a request or review is marked
`studentVerified` / `verifiedStudent` only when the Firebase token says the email is confirmed and it is a listed
university address (the domain list is checked against `firestore.rules` by a test).

**Phase 12.** `GET /v1/contacts` and `GET /v1/messages/unread` serve the app's chat area (`UNISTAY_API_AREAS=chat,favourites`); see `docs/plans/phase-12-report.md`.

**Phase 13.** Support tickets for the app (`UNISTAY_API_AREAS=support`), message reports, and the copy of activity data: see `docs/plans/phase-13-report.md`.

**Phase 14.** `PUT`/`DELETE /v1/me`, review and request reports, search around a point, daily numbers and admin listing actions: see `docs/plans/phase-14-report.md`.

**Phase 15.** `GET /v1/billing/me`, receipt clean-up and the billing copy: see `docs/plans/phase-15-report.md`.
