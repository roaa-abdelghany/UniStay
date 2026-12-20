# Paymob: going live

Phase 3 built online payment against a **fake** Paymob (`functions/test/fake-paymob.js`). Nothing here has talked to
the real Paymob yet. The field names and the signature recipe follow Paymob's public documentation as known when
this was written, and **must be checked against a real test account** before any real money moves.

## What you do (you, not the code)

1. Open a Paymob merchant account and ask for **test mode** keys first.
2. In Paymob's dashboard note: the **API key**, the **HMAC secret**, the **card integration id**, the **iframe id**.
3. Set the transaction **processed callback** to the `paymobCallback` function URL of the project (shown after deploy).
   The response callback (browser redirect) is not used: the order updates from the server callback only.
4. Store the four values as Firebase secrets (never in the repo, never in the apps):
   `PAYMOB_API_KEY`, `PAYMOB_HMAC_SECRET`, `PAYMOB_INTEGRATION_ID`, `PAYMOB_IFRAME_ID`
   (`firebase functions:secrets:set NAME`).
5. In the admin app, **Money > Pricing & offers**, switch on "Let landlords pay online" and save.
   Until both the secrets and the switch exist, landlords only see the transfer-and-receipt flow.

## Check against the real test account, in this order

| Check | What to look at | Where the code assumes it |
|---|---|---|
| Auth | `POST /api/auth/tokens {api_key}` returns `token` | `paymob.js` `authToken` |
| Order | `POST /api/ecommerce/orders` returns `id`; our order id is sent as `merchant_order_id` | `createCheckout` |
| Payment key | `POST /api/acceptance/payment_keys` returns `token`; amounts are in piastres | `createCheckout` |
| Checkout link | `/api/acceptance/iframes/{iframeId}?payment_token=` opens the card page | `createCheckout` |
| Callback signature | the HMAC-SHA512 of the listed fields, in that order, equals the `hmac` query value | `HMAC_FIELDS`, `sign` |
| Callback body | `obj.order.merchant_order_id`, `obj.success`, `obj.pending`, `obj.is_refunded`, `obj.amount_cents` | `verifyWebhook` |
| Refund | `POST /api/acceptance/void_refund/refund {transaction_id, amount_cents}` | `refund` |

If any field differs, only `functions/lib/payments/paymob.js` and the fake gateway change. Everything else (orders,
settlement, refunds, the report, the apps) talks to the provider interface.

## Rules the code enforces

* A callback with a wrong signature is answered 401 and not even stored.
* An order is paid only when the signature is valid, the amount equals the order price (in EGP), the gateway order id
  matches the one we stored, and the order is still open. Anything else is **stored and flagged** (`payments/{id}.flag`)
  and shows in **Money > Revenue > Check payments**. Nothing is silently applied.
* The same callback twice (Paymob retries) does nothing the second time.
* A refund is claimed first, so two clicks cannot send the money twice; if the gateway refuses, the order stays paid.

## Open questions for you

* Card fees: Paymob's fee comes out of what you receive. Prices are the landlord's price; decide whether to add it.
* Receipts for online payments: the receipt number is issued the same way as for transfers.
* Refund policy text for landlords (how long, which items). Admins give a reason; the landlord is told.
