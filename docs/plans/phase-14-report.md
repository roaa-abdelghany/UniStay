# Phase 14 report: reports, accounts and the rest of listings

Branch `phase-14-parity`. Nothing is deployed. All switches stay **off by default**.

## Reports
Reports on listings, reviews and requests now follow the area their subject lives in, as message reports already did. Firestore only accepts a report about something it holds, so before this, reporting would have failed with those areas on. Administrators read and close them through the API.

## Accounts (a blocker found while scoping)
- Someone who signed up **after** the data copy had no record in the API, so every API area would have refused them. The app now sends who is signed in (`PUT /v1/me`) before its first API call.
- Deleting an account now also removes the person's data from the API (`DELETE /v1/me`): their listings, saved places, reviews (ratings recounted), tickets, blocks, reports and requests; beds are given back; messages stay with the other person, without the name. Payment records are kept. It needs a sign-in from the last 10 minutes.

## Listings
Search around a campus, nearest, recommendations, rent comparison, the moderation list, featuring, daily numbers and landlord contact updates are served by the API. Photos stay in Firebase Storage, by design.

## Still open
- Billing and Paymob are still on Firebase (Phase 15).
- The data copy does not bring over past daily numbers or old reports.
- If the API cannot be reached right after an account is deleted (three tries), that data stays and must be removed by hand. A server-side trigger would close this.
- Nearby searches read up to 2000 live listings in memory: fine for now, not for a large market.
- Nothing is deployed; that stays your step.

## Checks
API tests (PostgreSQL cases run in CI), `flutter analyze packages apps`, `unistay_core` tests, and end-to-end tests against a real API process (stopped afterwards).
