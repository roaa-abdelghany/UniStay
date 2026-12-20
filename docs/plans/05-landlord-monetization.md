# 05. Landlord monetization: design

Money comes from landlords, never from students. This document fixes the decisions taken on 20 December 2026 and
the design that follows from them. Prices are **data, not code**: the admin sets everything in the admin app.

## 1. Decisions

| Topic | Decision |
| --- | --- |
| What landlords buy | **Featured listing boost** (top of search, home and map for a number of days) and **listing plans** (more listing slots, more photos, video, analytics) |
| Pricing | Admin-controlled catalog. A plan can be a **subscription** (monthly or yearly) or a one-off **boost**. Prices, durations and slots are editable at any time |
| Free tier | Admin-controlled: free listing slots per landlord, switchable on or off |
| Offers | Admin can run an **offer** at any time: usage free, or a percentage off, for chosen items and dates, shown with an **Offer** label |
| Payment methods | **Manual first** (wallet or InstaPay transfer, landlord uploads the receipt, admin approves) and **Paymob later**, behind one provider interface |
| Backend | Built in parallel: Cloud Functions on Firebase now (earns first), ported as one module to the NestJS API on Oracle |
| When a plan or boost ends | Listings are **never deleted or hidden because of expiry**. The paid perk ends. Listings beyond the free slots are **paused** after a 7 day notice, and the landlord can renew to bring them back |
| Working method | Phases, a working app and a review stop after each |

## 2. Money flow

```
Landlord opens "Grow" -> picks a plan or a boost for a listing
  -> app calls createOrder(itemId, propertyId?)          (the app never sends a price)
  -> server prices it: catalog price, then the best active offer, then the result (0 allowed)
  -> price 0:  order is marked paid at once, entitlement applied, labelled "Offer" or "Free tier"
  -> price > 0, manual:  order "pending payment" with the admin's payment instructions
        -> landlord pays outside the app, uploads the receipt photo
        -> order "awaiting review" -> admin approves or rejects with a reason
        -> approved: order "paid", entitlement applied, receipt number issued, landlord notified
  -> price > 0, Paymob (later):  provider returns a checkout link, the webhook (signature checked)
        marks the order paid, the same entitlement code runs
Daily job: expire boosts and plans, send notices at 7 and 1 days, pause extra listings after the notice
```

Rules that keep it honest:
- **The server owns prices.** The client sends only an item id. Offers are applied on the server at order time and the
  price is stored on the order, so a later catalog change never changes an old order.
- **Every state change is written once** (an order moves only forward: pending, awaiting review, paid or rejected,
  later refunded or expired) and is idempotent: approving twice grants once.
- **No client writes** orders, entitlements, promotions or prices. Landlords create orders and upload receipts only
  through callables; rules deny direct writes.
- **Every admin money action is logged** in `adminLog` (who, which order, old and new state).
- **Receipts are private** (landlord and admins only), deleted 90 days after a decision, listed in the data inventory.
- **Boost fairness:** at most one featured card in every four results, labelled "Featured", never above an exact
  keyword match the student typed.

## 3. Data model (Firestore now, PostgreSQL later)

| Collection | Holds | Written by |
| --- | --- | --- |
| `billingCatalog/config` | `plans[]` (id, names en/ar, type subscription or boost, priceEgp, periodDays, listingSlots, photoLimit, videoAllowed, active, sort), `freeTier` {enabled, freeListings}, `offers[]` (id, labels en/ar, mode free or percentOff, percent, appliesTo item ids, startsAt, endsAt, active), `payment` {methods, instructions en/ar, walletNumber, instapayHandle}, `currency` | admins only |
| `landlordBilling/{uid}` | current plan, period end, slots granted, slots used, paused count, notice dates | functions only |
| `orders/{id}` | landlordId, itemType, itemId, propertyId, listPrice, offerId, finalPrice, provider, status, receiptPath, decision, reviewer, timestamps | functions only (landlord can read own, admins read all) |
| `promotions/{id}` | propertyId, orderId, startsAt, endsAt, status active or ended | functions only |
| `properties/{id}` | `featured`, `featuredUntil` (server written), `paused`, `pausedReason` | functions only |
| `adminLog/{id}` | money actions | functions only |

## 4. Server (Cloud Functions, `functions/lib/billing.js`)

- `getCatalog` (public read of active, localised, with the offer already applied and the label).
- `createOrder`, `attachReceipt`, `cancelOrder` (landlord).
- `reviewOrder` approve or reject, `grantEntitlement` (manual gift), `setCatalog` (admin, validated: positive
  integers, known fields, max sizes, audit logged).
- `onOrderPaid` entitlement engine (plan activation, boost start, slot top-up) in one transaction.
- `dailyBillingUpkeep` expiry, notices, pausing extra listings, receipt cleanup.
- `PaymentProvider` interface: `createCheckout`, `verifyWebhook`, `refund`. Implementations `manual` and `paymob`
  (Paymob built against a fake HTTP server in tests; real keys added by the owner later).
- Listing creation checks free slots plus plan slots on the server (rules cannot count reliably).

## 5. Apps

Landlord ("Grow" area in the landlord screens):
1. Plans and prices with offer labels and the free-tier banner.
2. Boost a listing: choose days, see estimated reach, pay, track order status.
3. My orders and receipts, upload receipt, renewal reminders, "paused listing" banner with a renew button.
4. Result stats for a boost (views and requests during the boost).

Admin dashboard:
1. **Pricing**: edit plans, free tier, payment instructions.
2. **Offers**: create, schedule, end; preview what landlords see.
3. **Orders**: queue of receipts to approve or reject, filters, search, full history.
4. **Revenue**: totals by day, plan and boost, active subscriptions, upcoming expiries, offers cost.
5. **Gift or adjust**: grant free days or slots with a reason.

Students see only the effects: a "Featured" label and ranking. No payment UI.

## 6. Phases

| Phase | Content | Exit check |
| --- | --- | --- |
| **1** | Integrate Sama's landlord UI from `contrib/`; quality and safety gaps (thumbnails, photo checks, duplicate detection, saved-search alerts) | App builds, all suites green, her screens live |
| **2** | Billing core: catalog, free tier, offers, orders, manual payment and receipts, entitlements, boost ranking, expiry, admin pricing, offers, orders and revenue screens, landlord Grow area, rules and tests, emulator walkthrough | Full manual flow works on emulators; authorisation tests for every function |
| **3** | Paymob provider module, webhooks, refunds, reconciliation report | Passes against the fake gateway; ready for test keys |
| **4** | Oracle API: billing module port, then the rest (see `01-production-implementation.md`) in parallel | Billing endpoints pass the same tests |
| **5** | Growth: referral codes, public listing pages, neighbourhood guides, response badge | Per feature |

## 7. Tests

- Pricing: list price, free tier, offer free, offer percent off with rounding, overlapping offers (best one wins),
  expired offer, offer not for that item.
- Order state machine: every illegal move refused, idempotent approve, concurrent approve and cancel.
- Entitlements: plan activation, renewal extends from the old end, boost stacking, slot limit blocks a new listing,
  expiry pauses extras after notice, renewal unpauses.
- Authorisation: landlord A cannot read or touch landlord B's orders or receipts; students cannot call any billing
  function; only admins approve; no client write reaches billing collections (rules tests).
- Abuse: client-sent price ignored, receipt size and type limits, rate limits on order creation, replayed webhook.
- Ranking: featured share cap, label always present, expired boost leaves at once.

## 8. Open items (need the owner)

- Real payment instructions (wallet number, InstaPay handle) go into the admin Pricing screen, not the code.
- Paymob: merchant account and test keys are needed for Phase 3 testing against the real service.
- Receipts, invoices and tax: confirm with an accountant whether receipts must carry a tax number.
- Refund policy text (English and Arabic) and the landlord terms for paid features.
