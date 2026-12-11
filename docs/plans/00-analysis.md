# 00. Analysis: what exists, what is critical, what is missing

## 1. What exists (verified December 2026)

- Flutter monorepo: `student_mobile` (students and landlords), `landlord_mobile`, `admin_web_dashboard`, and four
  packages (`unistay_domain`, `unistay_core`, `unistay_design_system`, `unistay_shared_features`). About 100,000
  lines of Dart including generated translations (English and Arabic, RTL).
- Firebase back end: Auth, Firestore (about 30 collections), Storage, 35 Cloud Functions (`functions/index.js`,
  logic in `functions/lib/`), 2,000-line `firestore.rules`, indexes, and about 20 rule-test suites.
- Static analysis is clean and tests pass for the domain (285), design system (66) and shared features (468)
  packages; the remaining suites were still being confirmed when this was written.
- Never deployed. Never run on a real phone, with real push, real Google sign-in, real email or a live database.

## 2. Critical features (the product fails without them)

| # | Feature | Where it lives today | Why it is critical |
| --- | --- | --- | --- |
| 1 | Listings with photos, map pin, filters, search | `properties`, `firestore_repositories.dart`, `functions/lib/listing.js` | The supply side; empty or wrong listings kill trust |
| 2 | Search and recommendations | `unistay_domain` logic, on device | Main discovery path; must stay fast and correct |
| 3 | Booking and visit requests with capacity | `booking.js`, `capacity.js` | The conversion event; double booking is the worst bug |
| 4 | Chat with privacy rules | `messages`, `conversations.js` | Where deals are made; abuse and scams happen here |
| 5 | Identity verification (documents) | `verification.js`, `identity.js` | Stores ID photos: highest legal and security risk |
| 6 | Contact privacy (phone only after accepted stay) | rules + `contacts.js` | Core promise to landlords |
| 7 | Moderation: reports, suspension, hidden listings | admin dashboard, `visibility.js` | Keeps the marketplace safe |
| 8 | Email verification and sign-in | `email-code.js`, Auth | Gate for every write |
| 9 | Notifications and push | `notify.js`, FCM | Landlords must see requests quickly |
| 10 | Account deletion and data erasure | `erase.js` | Legal requirement (data protection) |

## 3. Gaps

### 3.1 Product gaps
- No payments, deposits or receipts. Money moves outside the app, which is both a trust gap and a revenue gap.
- No roommate matching. Postponed by the owner.
- No landlord billing: "featured" exists as a flag but cannot be bought.
- No SMS or phone verification (not built on purpose).
- Only four universities and Cairo-area coverage.
- No listing quality tools: duplicate detection, photo moderation, required minimum photos.
- No in-app tenancy signing; the agreement is a draft only.
- No web version of the student app for search-engine traffic (listings are not indexable).

### 3.2 Engineering gaps
- **Single-vendor coupling:** the data layer is one 2,000-line Firestore repository (`firestore_repositories.dart`)
  plus Firestore rules that hold the authorization logic. Moving to Postgres means rewriting that logic as API code.
  The repository interfaces in `unistay_domain` are the seam that makes this possible.
- No observability: no structured logs, metrics, tracing or alerting defined in code.
- No load test and no measured cost; every cost figure is an estimate.
- CI has never run (there was no remote until now); Android and iOS builds are unproven.
- Android release builds fall back to the debug signing key when no keystore exists
  (`apps/student_mobile/android/app/build.gradle.kts`): fail the build instead.
- Scheduled jobs (`dailyVerificationUpkeep`) are not exercised by the emulator tests.
- Photos have no thumbnails; phone apps keep no disk cache. Downloads are the largest estimated cost.
- Free shared routing service (`routing.openstreetmap.de`) is used for walking routes; its terms for commercial use
  are unconfirmed.
- Placeholder legal text: terms, privacy policy and the tenancy draft need legal and Arabic review.

### 3.3 Security gaps
- App Check is available but off by default (`ENFORCE_APP_CHECK`).
- `rules-tests` has a high-severity advisory in `@grpc/grpc-js` (test tooling only, not shipped).
  The `functions` advisory (`websocket-driver`) was fixed on import.
- ID documents are stored with the same infrastructure as photos; after the move they need their own private
  bucket, encryption and an access audit trail.
- No documented incident response, backup restore drill or key rotation.
- Rate limits live in Firestore documents; after the move they must live in Redis and be tested under load.

## 4. Risks of the chosen path (Oracle + Postgres + Redis)

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Rewrite of auth, data layer and 35 functions in 12 weeks | Schedule slip | Port by module behind the existing repository interfaces; keep Firebase running until cut-over |
| Oracle Always Free instances can be reclaimed if idle, and capacity is not guaranteed | Outage | Keep real load on both VMs, keep infrastructure as code, keep tested backups off the VM, upgrade to paid (pay-as-you-go) before public launch if needed |
| No managed database: backups, upgrades, tuning are yours | Data loss | Daily encrypted `pg_dump` plus WAL archive to object storage; monthly restore drill |
| Two small servers, no failover | Downtime | Accept for v1 with a documented recovery time; Cloudflare in front; health checks and alerts |
| Own auth is easy to get wrong | Account takeover | Use proven libraries, ASVS L2 checklist, rate limits, refresh token rotation, tests |
| Realtime chat load on 1 OCPU | Latency | Redis pub/sub, one WebSocket gateway process, load test at 2,000 concurrent connections |
| Solo developer | Bus factor | Docs, infrastructure as code, CI from day one |

## 5. What to keep as is

Domain logic (`unistay_domain`), design system, translations, shared screens, the recommender, the rules *as a
specification*: every rule-test case becomes an API authorization test. The 20 rule-test suites are the most
valuable asset for the rewrite: they say exactly who may do what.
