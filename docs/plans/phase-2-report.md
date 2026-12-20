# Phase 2 report: landlord billing (manual payments)

Branch `phase-2-billing`. Built and tested on the emulators only (`demo-unistay`). Nothing is deployed. Until an
administrator saves a catalog the apps behave exactly as before: nothing for sale, no listing limit.

## How money moves

1. An administrator fills **Money > Pricing & offers** (plans, boosts, free tier, offers, wallet number and instructions).
2. A landlord opens **Profile > Grow your listings**, chooses a plan or a boost (a boost needs one of their live
   listings) and taps Buy. The app sends only the item id. The server prices it from the catalog and the best running
   offer and stores that price on the order.
3. Price above 0: the order waits for payment. The landlord pays by wallet or InstaPay, then uploads the receipt
   picture. The order moves to "under review".
4. An administrator opens **Money > Orders**, looks at the receipt and approves or rejects (a reason is required).
   Approving pays the order once, issues a receipt number (`UNI-2026-000001`), starts the plan or the boost and
   notifies the landlord. Every approve, reject, gift and catalog save is written to `adminLog`.
5. Price 0 (free item, or a free offer): the order is paid at once and labelled free.

## What a landlord gets

* **Plan**: extra listing slots for N days. Renewing the same plan extends from its end date.
* **Boost**: the listing is `featured` for N days; a second boost starts when the first ends. Students see the
  existing "Featured" badge. In the "Recommended" order at most one featured listing appears in every four results.
* **Free tier** (admin switch): off means no limit for anyone. On means N free listings, more need a plan.

## When a plan or boost ends

Nothing is deleted or hidden because of expiry. A boost simply stops (the `featured` mark is removed; a listing an
administrator featured by hand is left alone). When a landlord has more listings than they may show:
the landlord is told (7 days notice), then the newest extras get `paused` (students do not see them, the owner
does, marked "Paused: over your plan. Nothing is deleted"). Renewing or upgrading brings the oldest paused ones
back. A new listing made over the allowance is paused at once. Plan notices go out at 7 and 1 days.

## Server

`functions/lib/billing.js` (pure rules: catalog validation, offers, order state machine, entitlements),
`functions/lib/billing-calls.js` (callables `createOrder`, `attachReceipt`, `cancelOrder`, `reviewOrder`,
`grantEntitlement`, `setCatalog`; `dailyBillingUpkeep` at 04:00 Cairo). Rules: no client can write any billing
collection or the `featured`, `featuredUntil`, `paused` fields; receipts are readable by their landlord and admins.

## Tests

| Layer | Count |
|---|---|
| Billing rules (pricing, offers, entitlements, validation) | 20 unit tests |
| Emulator: every callable, authorisation, receipts, stacking, slots, pausing, upkeep, receipt cleanup | 20 |
| Security rules for the new collections and receipt storage | 11 |
| App: Grow screen, admin Money section, domain models, revenue, boost spreading | 31 |

## Limits and open items (need you)

* **Real payment details**: type the wallet number and InstaPay handle into Money > Pricing. Nothing is hard-coded.
* **Receipts and tax**: confirm with an accountant whether the receipt number is enough or a tax number is needed.
* **Refunds and terms** text for landlords is not written yet.
* **Account deletion** removes the plan record; orders and promotions are kept for accounting (ids and amounts only).
* **Revenue** shows the newest 100 paid orders; a proper report needs a server-side total (Phase 3 reconciliation).
* **Listing form photo and video limits** from a plan (`photoLimit`, `videoAllowed`) are stored but not yet enforced.
* An app that is not updated shows a paused listing as hidden without the explanation.
* Emulator walkthrough: start the emulators, seed an admin (`admins/{uid}`), sign in to the admin app, save a
  catalog, then buy as a landlord. `docs/implementation/test-firebase.sh functions billing.test.js` runs it headless.
