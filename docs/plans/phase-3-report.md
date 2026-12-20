# Phase 3 report: online payment behind a provider interface

Branch `phase-3-paymob`. Emulators and a fake Paymob gateway only. Nothing deployed, no real account touched.

## What was built

* **Provider interface** (`functions/lib/payments/`): `createCheckout`, `verifyWebhook`, `refund`. Paymob is the
  first provider; a second one (or the Oracle API of Phase 4) only has to supply the same three functions.
* **Landlord**: on a waiting order, "Pay online" opens the provider's page (https only). The order turns paid by
  itself when the callback arrives. The transfer-and-receipt way stays beside it.
* **Callback** (`paymobCallback`): verifies the signature, records every transaction once, pays the order only when
  amount, gateway order and state all fit; otherwise flags it.
* **Refunds** (`refundOrder`, admin, reason required): online orders go back through the gateway; transfer orders are
  closed and the admin is told to send the money by hand. A plan loses the days that order added, a boost loses its
  days (stacked boosts keep the others). The landlord is notified. Gifts and free orders cannot be refunded.
* **Check payments** (`paymentReport`, admin): the provider's payments of the last 30 days against orders: money
  taken for an unpaid order, a paid order without a payment, different amounts, and flagged callbacks.
* **Admin app**: "Let landlords pay online" switch, Refund button on paid orders, Refunded filter, Check payments.
* **Rules**: new `payments` collection, admins read, nobody writes.

## Tests

| Layer | Count |
|---|---|
| Provider, signature, fake gateway | 10 |
| Refund and reconciliation rules (in billing.test.js) | 8 |
| Emulator: checkout, callback (forged, wrong amount, replay, cancelled order, plan/boost), refunds, report | 19 |
| Security rules for payments | 1 |
| Apps and domain | 13 |

## Not done / needs you

See `06-paymob-go-live.md`: real keys, the real-account check, Paymob's fees, and the refund policy text.
The fake gateway proves our side; it cannot prove Paymob's real field names.
