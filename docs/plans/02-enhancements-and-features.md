# 02. Enhancements and feature plan

Ordering uses value for the first 10,000 students against effort. "S" is under a week, "M" one to three weeks,
"L" more than three.

## 1. Enhancements to what exists

| # | Enhancement | Why | Effort | When |
| --- | --- | --- | --- | --- |
| E1 | Cloudinary thumbnails and three image widths, plus a disk cache in the apps | Biggest download cost; faster lists | S | Phase 2 to 4 |
| E2 | Offline-friendly lists: show last results while loading, retry with backoff | Weak mobile networks | S | Phase 4 |
| E3 | Search quality: Arabic normalisation (alef and ya variants, tashkeel), synonyms ("studio", "ستوديو"), typo tolerance with Postgres `pg_trgm` | Arabic users type many ways | M | Phase 2 |
| E4 | Server-side recommendations option: same scoring in the API, device keeps learning locally | Consistent results across devices | M | After v1 |
| E5 | Listing quality gate: at least 3 photos, price and address required, duplicate photo and duplicate address detection | Fewer fake or low quality listings | M | Phase 3 |
| E6 | Photo moderation (Cloudinary add-on or a queue for admins) | Inappropriate images | S to M | Phase 5 |
| E7 | Chat: image messages, typing indicator, scam phrase warnings extended (off-platform payment, "send deposit") | Safety and usability | M | After v1 |
| E8 | Notifications settings per type and quiet hours | Reduce churn | S | After v1 |
| E9 | Accessibility pass: screen reader labels, contrast, text scale 200 percent, keyboard focus on web | Quality and store review | M | Phase 5 |
| E10 | Performance: list virtualisation checks, image decode sizes, startup time under 2 s on a mid Android phone | Retention | S | Phase 5 |
| E11 | Admin: bulk actions, saved filters, export CSV for reports | Operations scale | M | After v1 |
| E12 | Crash and performance reporting kept (Crashlytics) or replaced (Sentry self-hosted is heavy: prefer Sentry cloud free plan) | Find bugs in the field | S | Phase 4 |
| E13 | Fail Android release without keystore; reproducible builds; Fastlane for store uploads | Release safety | S | Phase 0 |
| E14 | Remote config for feature flags (own `/v1/config` endpoint, cached in Redis) | Safe rollouts and kill switches | S | Phase 3 |
| E15 | Replace free routing service with a hosted OSRM or paid provider, or keep with a cache and a straight-line fallback | Terms and reliability | S | Phase 5 |

## 2. New features

### 2.1 For revenue (ranked)
1. **Featured listings (landlord pays).** Boost in search and the home feed for 7, 14 or 30 days; clearly labelled
   "Featured". Start with manual payment (bank transfer or mobile wallet) confirmed by an admin, then add a payment
   gateway when the company setup exists. Needs `promotions` table, admin screen, expiry job, and analytics showing
   the landlord the extra views. Effort M.
2. **Verified landlord badge fee** (optional, covers the cost of review). Effort S once verification exists.
3. **Landlord plans** (later): free for 1 to 2 listings, paid for more. Effort M.
4. **Partner perks** (later): student discounts from nearby shops, paid by the shops. Effort M, needs sales.

### 2.2 For growth and trust
1. **Public web listing pages** (server rendered or a static export) so Google can index listings and share cards
   look right. Share link opens the app if installed. Effort M.
2. **Referral code** for students and landlords with a reward (featured days for landlords). Effort S.
3. **Landlord response badge** and ranking boost for fast replies (reply time already measured). Effort S.
4. **Saved search alerts**: notify when a listing matches filters (job on new listing). Effort M.
5. **Verified student reviews with photos** (moderated). Effort M.
6. **Neighbourhood guide**: costs, transport time to campus, safety notes written by admins. Effort S.
7. **Virtual tour or short video upload** (Cloudinary video, size capped). Effort M.

### 2.3 Planned earlier, kept for after v1
- **Payments** (deposit, rent, receipts, refunds) through a local gateway. Needs company registration, terms for
  refunds and disputes, and a ledger table. Effort L. Do not start before v1 is stable.
- **Roommate matching**: questionnaire (sleep time, cleanliness, smoking, budget), compatibility score, consent
  based contact. Effort L. Privacy and safety review first (minors, gender separation rules in Egypt).
- **My Room** (home, fridge, alarm, tasks): port to the API as a module; add notifications for fridge changes.
  Effort M. Chess and vouchers stay optional.
- **In-app tenancy agreement signing** with a lawyer-approved template and e-signature provider. Effort L.

### 2.4 Operations features
- Landlord import by CSV or by copying from an existing listing. Effort S.
- Admin analytics dashboard (signups, listings, requests, response time, funnel) from Postgres views. Effort M.
- In-app announcement banners from the admin app. Effort S.
- Customer support macros and ticket assignment. Effort S.

## 3. Suggested release train after v1

| Release | Contents |
| --- | --- |
| v1.0 | Core marketplace on the new backend |
| v1.1 | Featured listings (manual payment), referral, saved-search alerts, web listing pages |
| v1.2 | My Room port, response badge, neighbourhood guide |
| v1.3 | Payments for featured listings through a gateway, landlord plans |
| v2.0 | Roommate matching, deposits and rent payments, e-signature |

## 4. Measures of success

Track from the first beta: weekly active students, listings with 3 or more photos, request to acceptance rate,
median landlord reply time, chat messages per request, reports per 1,000 listings, crash-free sessions (target above
99.5 percent), and cost per active student. Every feature above should name the measure it moves.
