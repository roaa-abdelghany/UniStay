# UniStay API (NestJS)

Phase 4 of the plan: the backend that will replace the Cloud Functions, started with the part that earns money,
**billing**. It runs beside Firebase; the apps still use Firebase until Phase 5 switches them over, one call at a time.

```
src/billing/rules.ts            ported from functions/lib/billing.js (pure rules; parity-tested against the original)
src/billing/billing.service.ts  orders, receipts, approvals, gifts, online payment, refunds, payment report
src/billing/store.ts            the storage port; memory.store.ts and pg.store.ts implement it
src/payments/                   the provider interface and Paymob (ported, same fake-gateway tests)
src/identity/                   accounts: register, login, refresh-token rotation, logout, scrypt passwords, login limits
src/listings/                   listings: validation, owner-only edits, public view, search with the featured spread
src/market/                     visit and move-in requests, stays, reviews, favourites
src/auth/                       HS256 access tokens and the request guard
migrations/                     PostgreSQL tables (001 billing, 002 accounts and listings, 003 market)
```

## Run

```powershell
cd api
npm install
npm test                 # about 137 tests, no database needed
$env:JWT_SECRET = "a-random-string-of-at-least-32-characters"
npm run build; npm start # in memory, or set DATABASE_URL for PostgreSQL (migrations run on start)
```

`GET /health` answers without a token. Sign-in: `POST /v1/auth/register|login|refresh|logout`, `GET /v1/me`. Listings:
`GET /v1/listings` (search), `GET/POST/PATCH/DELETE /v1/listings/:id`, `GET /v1/my/listings`. Everything under `/v1` mirrors the callables of the Cloud Functions
(`POST /v1/billing/orders`, `.../orders/:id/review`, `.../pay-online`, `.../refund`, `PUT /v1/billing/catalog`,
`GET /v1/billing/payment-report`, `POST /v1/webhooks/paymob`). Errors keep the functions' codes:
`{ "error": { "code": "permission-denied", "message": "..." } }`.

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

Phase 8: set `FIREBASE_PROJECT_ID` and the API also accepts the apps' Firebase sign-in tokens (the person must have been copied over first). Admin routes under `/v1/admin/` (users, suspend, stats, reports); `POST /v1/listings/:id/report`.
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
