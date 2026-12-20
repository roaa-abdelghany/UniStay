# UniStay API (NestJS)

Phase 4 of the plan: the backend that will replace the Cloud Functions, started with the part that earns money,
**billing**. It runs beside Firebase; the apps still use Firebase until Phase 5 switches them over, one call at a time.

```
src/billing/rules.ts            ported from functions/lib/billing.js (pure rules; parity-tested against the original)
src/billing/billing.service.ts  orders, receipts, approvals, gifts, online payment, refunds, payment report
src/billing/store.ts            the storage port; memory.store.ts and pg.store.ts implement it
src/payments/                   the provider interface and Paymob (ported, same fake-gateway tests)
src/auth/                       HS256 tokens (the sign-in itself comes in Phase 5)
migrations/                     PostgreSQL tables
```

## Run

```powershell
cd api
npm install
npm test                 # 50 tests, no database needed
$env:JWT_SECRET = "a-random-string-of-at-least-32-characters"
npm run build; npm start # in memory, or set DATABASE_URL for PostgreSQL (migrations run on start)
```

`GET /health` answers without a token. Everything under `/v1` mirrors the callables of the Cloud Functions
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
