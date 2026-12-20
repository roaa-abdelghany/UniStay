# 05. Deep analysis: issues, flows, missing features, performance, solutions

Written 13 December 2026 from a read-through of the docs, backend (`firestore.rules`, `functions/`), client code and
product flows. Nothing here was measured on a running system: every cost or speed figure is an estimate from code.
Items marked **[verified]** were re-checked in the code by hand. Questions that need an owner decision are listed at the
end instead of being guessed.

## 1. Logic and flow problems

| # | Severity | Problem | Where | Solution |
| --- | --- | --- | --- | --- |
| L1 | High | **Beds are never returned when a stay ends.** `withBedReturned` runs only on cancel, reject or delete; the only scheduled function is `dailyVerificationUpkeep`. Listings drift to "Fully Booked". **[verified]** | `functions/lib/capacity.js`, `functions/index.js:503` | Daily job: Accepted move-ins whose end day has passed and `bedTaken == true` get the bed back and a terminal `Completed` status. Store an `endDay` field so the job can use an indexed range query. |
| L2 | High | **`availableBeds` is a hand-edited count** that also drives capacity transactions. A stale owner form can overwrite a bed a student just took; negative or huge values pass the rules. | `firestore.rules:390,504-506` | Split into owner-set `bedsTotal` and function-set `bedsHeld`; derive available. Bound to 0..200. |
| L3 | High | **Hidden listings are readable by any signed-in user.** Only the client skips them. **[verified]** | `firestore.rules:482-483`, `firestore_repositories.dart:73` | Backfill `hidden:false`, require `hidden == false || isOwner() || isAdmin()` in get/list, query `where('hidden','==',false)`. |
| L4 | Closed | **Gender-separated housing is not enforced.** Owner decision 13 Dec 2026: it stays a filter. `gender` is only a filter; any student can request a female-only listing. **[verified]** | `functions/lib/booking.js` | Verified `gender` on the student profile; reject mismatches in `validateBooking` and the rules. |
| L5 | High | **Rescheduling an Accepted booking silently sets it to Pending**, releasing the bed and stay. **[verified]** | `booking_screens.dart:424` | Warn in the sheet; better, keep the original held until the landlord approves the new date. |
| L6 | Closed | **A visit unlocks reviews, the phone number and the email**, and a stay never expires. Review rule checks only `fromDay <= today`. **[verified]** | `firestore.rules:671`, `capacity.js` | Owner decision 13 Dec 2026: keep as is. (Option kept for later: only completed move-ins or past visits create a review-capable stay.) |
| L7 | Med | Pending requests never expire; they stay Pending forever. | `booking.dart` (`isExpired` is display only) | Daily sweep to `Expired`, notify the student with a "try another listing" action; landlord reminder after 24 h. |
| L8 | Med | A suspended user sees generic failures, no explanation or appeal. | session/shell code | Blocking screen from `suspensions/{uid}` with reason and a link to support tickets. |
| L9 | Med | A booking cannot be edited (duration, notes), only moved or cancelled. | `booking_screens.dart` | Allow edits while Pending; optional cancel reason. |
| L10 | Med | `withBedReturned` overrides a landlord's manual "Fully Booked". | `capacity.js:30-35` | Track the manual mark separately. |
| L11 | Med | Rate limit: the 11th booking in an hour blocks all writes, including messaging. Limits fire after the write lands. | `functions/lib/rate.js:13,91` | Scope blocks to the offending kind; fixed windows allow double bursts, use a sliding window. |
| L12 | Med | Free-text `availability`, `type`, `gender`; `kind` and `timeSlot` not cross-checked; booking dates up to 2099; `validateBooking` checks the string "Fully Booked", not `availableBeds == 0`. | `firestore.rules:386-388,735,756`, `booking.js:87` | Enum validation; `(kind=='visit') == (timeSlot!='Move-in')`; cap dates near 18 months; check beds. |
| L13 | Low | Review deletion by an admin is not atomic (rating and marker fixed client-side). | `index.js:210` | Recompute the rating inside `onReviewDeleted`. |
| L14 | Low | Counters (`views`, reviews) can be inflated by unverified burner accounts. | `firestore.rules:515-518,558-565` | Require `isVerified()`. |
| L15 | Low | Legacy public `landlordPhone` stays readable on old listings. | `firestore.rules:508-509` | One-off migration to `private/contact`. |

## 2. Performance and cost

| # | Severity | Problem | Solution |
| --- | --- | --- | --- |
| P1 | High | "Within N km of another campus" or nearest-first reads up to 3×500×5 documents per page and can return an empty page (`readAround`, `firestore_repositories.dart:173,271-280`). | Geohash/grid cell field and `whereIn` on cells, or limit to the student's own campus; lower the cap to about 100; return partial results. |
| P2 | High | Selective filters (gender, furnished, rooms, amenities, move-in, near) run client-side after the server page; at low match rates 2,000 reads fill 100 rows (`pageSearch`, `query_plan.dart:90`). | Push cheap equality filters (gender, furnished, rooms, availability) into the query with composite indexes; "refine your filters" hint after two near-empty pages. |
| P3 | High | Landlord analytics: one `dailyStats` query per listing plus unbounded bookings and reviews (`analytics_screens.dart:80-108`). | Per-landlord rollup document written by a function, or one collection-group query; cache five minutes. |
| P4 | Med | Chat costs about 25 operations per message; opening a thread with 100 unread messages triggers 100 invocations (`conversations.js`, `index.js:138-153`). | Incremental conversation updates; mark read with one conversation-level write. |
| P5 | Med | `onProfileWritten` runs on every favourite or recently-viewed write (`index.js:454-472`). | Move those fields to a sub-document or local storage. |
| P6 | Med | Hot document: every first view writes the listing, a function transaction re-reads it, and each write fires `onListingUpdated`. | Read `landlordId` outside the transaction; aggregate `views` from `dailyStats` or shard. |
| P7 | Med | Recommendations are recomputed in `build` with an O(N² log N) pick (`home_screen.dart:91-130`, `recommendation_engine.dart:374,488`); every profile write (including `recordView`) rebuilds Home, Search, Map and Details. | Memoise on a key; `BlocSelector` for inputs; single sort; precompute listing word sets. |
| P8 | Med | No thumbnails and no disk cache: about 200 to 500 KB per card (`layout.dart:317-350`). | 400 px and 1000 px variants, `thumbUrl`, `cached_network_image`. Do this before judging Firebase cost. |
| P9 | Med | Unread badge reads up to 100 full message documents (`firestore_repositories.dart:1281`); "load more" re-subscribes with a bigger limit, O(pages²) (`user_list_cubit.dart:112-117`). | Per-conversation unread counters; `startAfterDocument` paging. |
| P10 | Med | List caps are large: properties 500, reviews 2,000 (not scoped to a listing), bookings 2,000, messages 2,000 (`firestore.rules:483,666,712-715,829-832`). | Lower to 50 to 100 and require `propertyId` equality on reviews. |
| P11 | Med | Startup is serial before the first frame (`main.dart:16-21`, `bootstrap.dart:15-39`). | `runApp` first with a splash; parallelise or defer date formatting and Crashlytics. |
| P12 | Med | Landlord message rules sit exactly at the 10-lookup limit; any new check breaks them (`firestore.rules:833-862`). | A function-written `pairBlocks` marker replaces two lookups. |
| P13 | Low | Orphaned Storage photos after listing deletion or edit; all student approvals expire at the same instant on 1 October and the daily job (one instance, 540 s) cannot finish thousands. | Delete by URL or weekly sweep; spread expiry dates or batch pushes. |
| P14 | Low | Scheduled jobs scan whole sets; 13 of 60 composite indexes include the `keywords` array; no TTL on `dailyStats`; web bundles have no deferred imports. | Summary documents; audit which index combinations the app uses; TTL; deferred imports for landlord screens in the student web build. |

## 3. Missed features (Egypt student-housing market)

Ranked by value to a first campus launch.

1. **Per-bed / per-room pricing and unit choice.** One `monthlyRent` and a bed count cannot express a shared flat rented by the bed. Add `units: [{label, price, gender, beds}]` and let the student pick one.
2. **WhatsApp contact** (`wa.me`, normalising `01xxxxxxxxx` to `+20`) behind the same gate as the phone number.
3. **Lease flexibility:** custom move-out date and notice; today only 4, 9 or 12 months and a single `availableFrom`.
4. **Notification preferences:** per type (booking, message, match, price, availability) and quiet hours; today one push switch.
5. **Landlord reply promise** on the booking form ("usually replies in X"), and a nudge or alternatives when waiting.
6. **Landlord-set visit slots and blackout days** (fixed six slots today; two requests for one slot are decided by "first accepted wins").
7. **Rejection is a dead end:** add "similar listings" and "try another slot".
8. **Saved-search alerts**, including "a bed opens for September" (now possible with `availableFrom`).
9. **Commute beyond walking** (microbus, transit, ride estimates); public web listing pages; payments, deposits and receipts.
10. **Accessibility and RTL pass:** text sizes of 12 on key actions, `excludeSemantics` on choice buttons, a native-reviewed Arabic pass.

## 4. Plan and documentation issues

- **The 12-week full rewrite looks unrealistic** for one developer (own auth, 35 functions, about 2,000 lines of rules logic, WebSocket chat, observability, pen test, beta) and replaces something that already works with about 1,771 tests. Nothing has ever been deployed. Suggested: a staging Firebase deployment and a pilot first, or a two-week spike on one module (bookings).
- **Own JWT auth is a security risk** that Firebase Auth already covers; a hybrid (keep Firebase Auth, verify tokens in the new API) avoids it. A "full move off Firebase" still keeps Firebase for FCM, App Check and Crashlytics.
- **Oracle free tier** (two small VMs, no failover, idle reclaim, capacity not guaranteed) cannot carry Postgres, Redis, WebSockets and a virus scanner at the targeted load; the plan itself says to pay before launch.
- **The cost comparison is one-sided:** thumbnails and a disk cache would cut Firebase cost too; the new-stack figure omits Cloudinary overage, email caps, Sentry and monitoring.
- **Doc contradictions to fix:** email provider (plans say Brevo/SMTP, code uses a Gmail app password with about 500/day); Android signing (plans say release falls back to the debug key; `bundleRelease` already throws, only `assembleRelease` falls back); index count (59 in RELEASE vs about 60 in the file); test counts; "no remote" vs an existing `.git`; `data-inventory.md` exists but is incomplete (no homes, fridge, chores, conversations, `identityKeys` retention, `rateLimits`); My Room is built but listed as "after v1".
- **Rules tests do not port one-to-one:** the 10-lookup and 1,000-expression limits disappear in a port.
- **Exit criterion "real Android and iOS" needs a Mac**, which the docs say the owner lacks.

## 5. What is already good

Core booking is transactional with Cairo-time as the single source of truth; cancel, reschedule, duplicate and past-date checks exist on client and server; search is debounced with a stale-response guard and a gap-free cursor; the home feed is cached 30 minutes; subscriptions and controllers are disposed; about 20 rules suites document who may do what.

## 6. Suggested order

1. **Correctness first:** L1 (bed release, scheduled later as phase M3 of `06-master-plan.md`), L2 (bed counters), L3 (hidden listings), L5. L4 and L6 are closed by owner decision.
2. **Cheap performance wins:** P8 (thumbnails, cache), P7 and P2 (rebuilds, pushed-down filters), P9, P11.
3. **Cost shape before scale:** P1, P3, P4, P5, P6.
4. **Market features:** per-bed pricing, WhatsApp, notification preferences, expiry and saved-search alerts.
5. **Deployment reality:** staging project and a pilot on Firebase before deciding on the rewrite.

## 7. Questions that need an owner decision

Open questions are collected in section 7 of `06-master-plan.md`.
