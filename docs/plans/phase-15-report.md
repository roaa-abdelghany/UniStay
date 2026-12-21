# Phase 15 report: billing and Paymob on the API

Branch `phase-15-billing`. Nothing is deployed and no real payment was made. The switch stays **off by default**.

## What changed
- The billing engine was already in the API (Phases 4-7). This phase connects the apps to it: `ApiBillingRepository`, area `billing`.
  Billing only works together with `listings` (a boost and a plan's allowance act on listings).
- New: `GET /v1/billing/me` (the landlord's plan); old receipt pictures are removed when `FIREBASE_STORAGE_BUCKET` is set; deleting an account removes the plan record and keeps orders and payments.
- The data copy has a `--billing` option: prices, orders, plans, promotions, payments, and the receipt counter, so **receipt numbers carry on** and never repeat. Rehearsed on the emulator.
- The server files now pass the Paymob keys to the API (they did not, so online payment would have been off).
- The switch-over steps are in `DEPLOY.md`.

## Money safety
The app never sends an amount: the server prices every order. The Paymob callback is checked by its signature, a repeated callback changes nothing, and a mismatched amount is flagged and not applied (tested with a fake gateway in the billing tests).

## Still yours, and still open
- Real Paymob test keys and one real payment and refund: not done, nothing here talked to Paymob.
- Old app builds keep writing orders to Firestore after the switch; the API does not see them (step f in DEPLOY).
- Plan photo and video limits are applied by the apps, not by the API (the same as the Firestore rules today).
- Deploy, server setup and the Firebase switches.

## Checks
API tests (PostgreSQL cases run in CI), `flutter analyze packages apps`, `unistay_core` tests, and end-to-end tests against a real API process (stopped afterwards).
