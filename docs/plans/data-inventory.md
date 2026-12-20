# Data inventory

Every personal data field, where it lives today (Firestore or Storage) and its retention. Update this file in the
same change that adds a field. The account deletion and export code is built from it.

| Data | Collection or path | Who reads it | Retention |
| --- | --- | --- | --- |
| Name, email, role, university, language, budget, preferences | `users/{uid}` | owner, admins | until account deletion |
| Role copy | `roles/{uid}` | server | until deletion |
| Student card (name, picture, university, verified) | `studentCards/{uid}` | student, admins, a landlord the student contacted | until deletion |
| Phone number | `properties/{id}/private/contact`, `identityKeys` (fingerprint only) | owner, admins, students with a stay | until listing or account deletion |
| Identity documents | Storage `verification_docs/{uid}/` | admins only | 30 days after a decision, or 30 days after upload if unused |
| Verification record and decision | `verifications/{uid}` | owner, admins | until deletion |
| Chat messages | `messages`, `conversations` | the two participants, admins on report | until deletion of either account's data rules (see `functions/lib/erase.js`) |
| Bookings and visits | `bookings`, `stays` | student, landlord, admins | until deletion |
| Reviews | `reviews`, `reviewers` (hashed email) | public (name shown) | until deletion |
| Reports | `reports`, `messageReports`, `reviewReports` | admins | until resolved and removed |
| Notifications | `users/{uid}/notifications` | owner | 90 days |
| Push tokens | `users/{uid}/devices` | server | until sign-out or deletion |
| Listing photos | Storage `property_photos/{landlordId}/` | public | until listing deletion |
| Admin actions | `adminLog` | admins | kept, contains ids only |
| Support tickets and messages | support collections | owner, admins | until deletion |
| Payment receipt pictures | Storage `receipts/{landlordId}/` | the landlord and admins | 90 days after the order is decided (`dailyBillingUpkeep`) |
| Orders and receipts (number, price, status, decision) | `orders` | the landlord, admins | kept for accounting; contains ids and amounts only |
| Plan, boost and slot state | `landlordBilling`, `promotions`, `counters/orders` | the landlord (own), admins | plan record removed with the account; orders and promotions kept for accounting |
| Provider payment records (transaction id, order, amount, flag) | `payments` | admins | kept for accounting; no card data is ever stored (the card page is Paymob's) |
| Prices, offers, payment instructions | `billingCatalog/config` | every signed-in user | kept |

To confirm during Phase 1: exact retention for chat after one side deletes their account, and whether support
messages need a fixed retention period.
