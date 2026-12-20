# Phase 4 report: the NestJS API, billing first

Branch `phase-4-api`, folder `api/`. Nothing deployed, no Oracle machine touched. The apps are unchanged: they
still use Firebase. This phase proves that billing can live on the new backend with the same rules.

## What was built

* **NestJS 11 project** (TypeScript, Jest): health endpoint, token check, REST under `/v1`.
* **Billing module ported**: catalog, buying, receipts, approve and reject, gifts, online payment with Paymob,
  signed callback, refunds, payment report. Same checks, same words, same error codes as the Cloud Functions.
* **Storage port** with two adapters: memory (tests, and a run without a database) and PostgreSQL (JSONB documents
  with the queried columns beside them, row locks inside every unit of work, receipt numbers from a counter inside
  the same transaction so none repeats or is skipped). `migrations/001_billing.sql`.
* **Parity tests**: the original rules and the port run on the same cases and are compared, so the two backends
  cannot drift while both exist.

## Tests (50)

| Suite | What it covers |
|---|---|
| parity | catalog validation with error words, prices over time, state machine, plan/boost dates, refunds, reconcile |
| paymob | signature equal to the original, checkout and refund on the fake gateway, forged callbacks |
| billing.service | 25 flows: buying, approval once, stacking boosts, receipt numbers under concurrency, callbacks (forged, wrong amount, replay, cancelled order), refunds (claim, retry, stacked boosts, transfer, gift), report |
| http | tokens (HS256 only, expiry, "none" refused), status codes, the callback without sign-in |
| store contract | the storage rules above, on memory; on PostgreSQL when `TEST_DATABASE_URL` is set |

## Not done, honestly

* **PostgreSQL adapter is untested against a live database.** A PostgreSQL server runs on this PC, but I did not
  guess its password. Give the contract tests a database (`api/README.md`) and run them before trusting it.
* **Not ported**: pausing listings over a plan's allowance, the daily upkeep (ending boosts, plan notices, removing
  old receipts), the notice sender (a log line now), receipt file storage and its existence check, account deletion.
  They need the listings, users and notifications tables, which arrive with the marketplace schema in Phase 5.
* **Sign-in** is only a token check; issuing tokens (email code, Google, refresh) is Phase 5. The `users`,
  `admins` and `listings` tables are minimal stand-ins.
* No rate limiting, request ids, OpenAPI or structured logging yet; they are in the production plan's skeleton list.
