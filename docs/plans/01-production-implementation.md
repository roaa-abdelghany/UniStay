# 01. Production implementation plan: Firebase to Oracle

Goal: the same product, running on two Oracle VMs with PostgreSQL, Redis, a NestJS API and Cloudinary, launched in
about 12 weeks. Each phase has an exit check; do not start a phase before the last one passes.

## 1. Target architecture

```
Flutter apps (student/landlord, admin web)
        │ HTTPS (REST/JSON) + WSS
        ▼
Cloudflare (DNS, TLS, WAF, rate limit, cache for public listing pages)
        │
        ▼
Server A  (ARM, 1 OCPU, 6 GB)                 Server B  (ARM, 1 OCPU, 6 GB)
  Caddy/nginx reverse proxy                     PostgreSQL 16 (+ PostGIS)
  NestJS API (2 processes, one is the           pgBackRest / pg_dump + WAL archive
    WebSocket gateway)                          node_exporter, postgres_exporter
  BullMQ workers (jobs, emails, upkeep)         private network only (VCN), no public port
  Redis 7 (cache, rate limits, pub/sub,
    queues, refresh-token store)
        │
        ├──► Cloudinary (listing photos: upload signature, transform, CDN)
        ├──► Private bucket (Oracle Object Storage) for ID documents, encrypted, pre-signed URLs
        ├──► FCM (push delivery only)
        └──► Brevo or SMTP (email codes and notices)
```

Notes:
- Only Server A has a public address, behind Cloudflare. Server B accepts connections from Server A's private
  address only.
- ID documents never go to Cloudinary. They use a private bucket with short-lived signed URLs, admin-only, deleted
  30 days after a decision (current behaviour, kept).
- Memory plan for A (6 GB): Redis 1 GB cap with `allkeys-lru` for cache only (queues and sessions in a separate
  logical DB with `noeviction`, or a second Redis instance), API 2 GB, workers 1 GB, proxy and OS the rest.
  For B: `shared_buffers` 1.5 GB, `effective_cache_size` 4 GB, `max_connections` 60 behind PgBouncer.
- Infrastructure as code (Terraform for Oracle, Ansible or cloud-init plus Docker Compose for services) so both
  servers can be rebuilt in under an hour.

## 2. Data model (PostgreSQL)

The Firestore collections map to tables. Key choices:

| Firestore | PostgreSQL |
| --- | --- |
| `users`, `roles`, `studentCards` | `users` (id, email, password_hash, role, status), `profiles`, `student_cards` view; role is immutable (trigger) |
| `properties` + `private/contact` | `properties` (PostGIS `geography` point, GIN index for keywords and facilities), `property_contacts` (separate table, access checked in API) |
| `viewedBy`, `favoritedBy`, `dailyStats` | `property_views`, `favorites`, `property_daily_stats` (upsert counters, updated by workers) |
| `bookings`, `stays`, `listingRequesters` | `bookings` (state machine column + check constraints), `stays` |
| `messages`, `conversations`, `contacts` | `conversations`, `conversation_members` (unread counts), `messages` (partition by month later), `contacts` |
| `reviews`, `reviewers`, review reports | `reviews` (unique student+property), `review_reports` |
| `reports`, `messageReports` | `reports` with a `kind` column |
| `blocks` | `blocks` (both directions checked in queries) |
| `verifications`, `identityKeys`, `verificationFlags` | `verifications`, `verification_documents`, `identity_keys` (hashed phone and document fingerprints) |
| `suspensions`, `admins`, `adminLog` | `suspensions`, `admin_roles`, `audit_log` (append-only, no UPDATE or DELETE grant) |
| `rateLimits` | Redis keys, not tables |
| `notifications`, `devices` | `notifications` (90-day retention job), `devices` |
| `routeCache` | `route_cache` or Redis with a long TTL |
| My Room (later) | `homes`, `home_members`, `fridge_items`, `chores`, ... |

Rules for the schema:
- Every table has `id uuid` (v7), `created_at`, `updated_at`. Foreign keys everywhere. Constraints replace
  rule checks wherever possible (capacity, one review per stay, no negative rent).
- Migrations: one tool (Prisma Migrate or Drizzle Kit), reviewed in pull requests, never edited after merge.
- Authorization is not in the database for v1. It is in the API, centralised in one policy layer
  (see section 4) and tested from the old rules test cases. Optionally add Postgres row-level security for the
  highest-risk tables (documents, messages) as a second line of defence.
- Personal data columns are listed in a data inventory file used by deletion and export code.

## 3. API design

- Style: REST/JSON under `/v1`, OpenAPI generated from NestJS decorators, published as `openapi.json` and used to
  generate a Dart client (`openapi-generator` or `dio`-based hand-written client in `unistay_core`).
- Resource groups: `auth`, `me`, `properties`, `search`, `bookings`, `conversations`, `messages`, `reviews`,
  `reports`, `verification`, `notifications`, `uploads`, `admin/*`, `support`, `routes`.
- Pagination: cursor-based. Every list endpoint has a maximum page size enforced server side.
- Errors: one JSON shape `{code, message, details}` with stable `code` values the apps translate.
- Realtime: one WebSocket per signed-in app. Events: `message.created`, `message.read`, `booking.updated`,
  `notification.created`. Server fan-out through Redis pub/sub, so a second API process can be added.
- Idempotency: `Idempotency-Key` header on booking, message and report creation (stored in Redis for 24 hours).
- Versioning: apps send `X-App-Version`; the API can refuse versions below a minimum with a clear code (force
  update).

### Mapping of Cloud Functions to API modules

| Cloud Function(s) | New home |
| --- | --- |
| `onMessageCreated/Written`, `onMessageReportCreated` | `MessagesModule`: validation, rate limit, hidden-listing check and conversation update in one transaction; push through a queue |
| `onBookingCreated/Updated/Deleted`, `onBookingReportCreated` | `BookingsModule` with capacity check inside a transaction (`SELECT ... FOR UPDATE` on the property) |
| `onProfileCreated/Written`, `onAccountDeleted`, `onBlockCreated` | `UsersModule`, `AccountsModule` (deletion as a queued, resumable job), `BlocksModule` |
| `onVerificationWritten`, `onSuspensionWritten`, `dailyVerificationUpkeep` | `VerificationModule`, `SuspensionsModule`, scheduled BullMQ job (expiry, document deletion) |
| `onListing*` (created, updated, viewed, saved, deleted) | `PropertiesModule`; counters through queued jobs; inspection mark cleared on address change as before |
| `onReviewCreated/Deleted`, `onReviewReportCreated` | `ReviewsModule` (stay required, one per student, rating recomputed in the same transaction) |
| `onReportCreated` | `ReportsModule` |
| `onPhotoUploaded` | Cloudinary webhook plus signed upload; limits enforced by the upload signature |
| `assistantChat` | `AssistantModule` (rule-based, port `assistant.js` as is; cache listings in Redis for 10 minutes) |
| `sendEmailCode`, `confirmEmailCode` | `AuthModule` email code flow, codes hashed in Redis with 10-minute TTL |
| `walkingRoute` | `RoutesModule`, with cache and a self-hosted or paid OSRM option |
| `landlordEmail` | `ContactsModule` |
| `myHome`, `setHomeStatus`, `updateFridge`, `fridgeAlarm`, `choreBoard` | After v1: `HomesModule` |
| `onSupportMessageCreated` | `SupportModule` |

## 4. Authentication and authorization

- Sign-up and sign-in: email plus password (argon2id), email code verification (existing 6-digit flow), Google
  sign-in through verifying Google ID tokens on the server.
- Tokens: short-lived access JWT (15 minutes, signed with an asymmetric key, `kid` for rotation) and a rotating
  refresh token (opaque, stored hashed in Redis with device id; reuse of an old refresh token revokes the family).
- Admin: separate role, mandatory second factor (TOTP) before v1; admin routes behind an IP allow-list option.
- Authorization: a single `PolicyService` with one function per action (`canBook`, `canReadContact`,
  `canMessage`, ...). Every controller calls it; a lint rule or test fails if an endpoint has no declared policy.
  The 20 `rules-tests` suites are converted into API tests that call the same scenarios (allowed and abuse case).
- Rate limits: Redis token buckets per user and per IP, same limits as today (30 assistant messages per 10 minutes,
  10 booking requests per hour, ...), returned with `Retry-After`.

## 5. Photos with Cloudinary

- The app asks the API for an upload signature (`POST /v1/uploads/photo`): the API checks the user is a landlord
  who is not blocked or suspended, and under the per-listing and per-hour limits, then signs parameters with
  a fixed folder, a size cap, allowed formats (no SVG) and an upload preset that applies moderation off by
  default.
- The app uploads directly to Cloudinary; a webhook (or the client confirming with `public_id`) records the photo in
  `property_photos` after the API verifies the signature.
- Delivery uses transformations in the URL (`f_auto,q_auto,w_<width>`) and the CDN, with three widths: 400
  (cards), 800 (details) and 1600 (full screen). This removes the largest cost item identified in the old cost
  review.
- Free plan limits are enough for the pilot (check Cloudinary's current free credits); set a usage alert at 70%.
- Deleting a listing or account deletes its Cloudinary assets in a queued job.

## 6. Flutter client changes

1. Add `unistay_api` package: HTTP client, token storage (secure storage), interceptor for refresh, WebSocket client,
   generated models.
2. Implement each repository interface from `unistay_domain` against the API (new file next to
   `firestore_repositories.dart`; do not delete the Firestore ones until cut-over). A build flag chooses the
   backend.
3. Replace `firebase_auth` flows (`session`, `email_code_screen`, Google sign-in) with API flows.
4. Keep `firebase_messaging` for push only; send the FCM token to `POST /v1/me/devices`.
5. Replace Firestore streams with WebSocket events plus a refetch on reconnect.
6. Admin dashboard: same API with admin routes; add TOTP sign-in.
7. Existing widget tests keep working because they use fake repositories: add API-backed integration tests on top.

## 7. Phases (about 12 weeks)

### Phase 0. Make the repo safe to change (week 0 to 1)
- Finish verification of every package (all analyze and test steps green), fix whatever fails.
- Run CI on GitHub for the first time; fix Android and iOS builds; fail release builds without a keystore.
- Branch protection on `main`; Dependabot; secret scanning.
- Write `docs/plans/data-inventory.md` (every personal data field and where it is stored).
- **Exit:** CI green on `main`.

### Phase 1. Foundation (weeks 1 to 2)
- Terraform for Oracle network and two VMs; hardening (SSH keys only, firewall, unattended upgrades, fail2ban,
  no public database port). Docker Compose for the services. Cloudflare in front.
- NestJS skeleton: config, logging (pino, JSON), health and readiness endpoints, OpenAPI, request ids,
  PostgreSQL and Redis connections, migrations, CI pipeline (lint, unit, integration with Testcontainers).
- Observability: Prometheus and Grafana (or Grafana Cloud free), uptime check, alerts to email.
- Backups: nightly `pg_dump` plus WAL archive, encrypted, copied to Oracle Object Storage; first restore drill.
- **Exit:** a deployed `/health` endpoint, a green pipeline, and a backup restored on a fresh VM.

### Phase 2. Identity and core data (weeks 3 to 4)
- Users, auth (password, email code, Google), refresh tokens, roles, blocks, suspensions, account deletion job.
- Properties, photos (Cloudinary), favorites, views, search (PostGIS distance, keyword, filters), price guide.
- Port the search parser and recommender fixtures into the API tests so Dart and TypeScript agree.
- **Exit:** policy tests ported from `rules-tests` for users, properties and storage pass.

### Phase 3. Transactions (weeks 5 to 7)
- Bookings and visits with capacity, stays, contacts and phone privacy, reviews and review reports, reports and
  moderation, verification with private bucket and daily upkeep, notifications and push, support tickets.
- Conversations and WebSocket chat with Redis pub/sub.
- Admin API and audit log.
- **Exit:** every old rules test scenario has an equivalent API test; load test at 500 concurrent users passes
  with p95 under 400 ms for reads.

### Phase 4. Apps on the new backend (weeks 8 to 10)
- `unistay_api` package, repositories, auth screens, WebSocket chat, uploads with Cloudinary.
- Admin dashboard port and TOTP.
- Data migration script (dry run first, then `--apply`) from Firestore export to Postgres, if any real data exists
  (none is deployed today, so this may be only the seed data).
- **Exit:** the full manual end-to-end checklist in `docs/TESTING.md` passes against the new backend on real
  Android and iOS devices.

### Phase 5. Hardening and beta (weeks 11 to 12)
- Security review against ASVS L2 (see 03), external dependency audit, pen-test checklist run.
- Load test at 2,000 concurrent connections and sustained 50 requests per second; tune.
- Closed beta with one university (about 100 users), feedback loop, crash and error dashboards.
- Store listings, privacy policy and terms reviewed by a lawyer, Arabic review.
- **Exit:** go or no-go checklist signed; rollback and restore documented and rehearsed.

### After v1 (not scheduled)
Featured listing purchases, payments, My Room port, roommate matching, web search pages for SEO, more universities.

## 8. Cut-over and rollback

- Nothing is live today, so there is no user migration, only a clean launch on the new stack. Keep the Firebase code
  in the repo behind a build flag until beta ends, then archive it in a tag.
- Release procedure: build apps, deploy API with Docker image tag, run migrations, smoke test, enable. Rollback:
  redeploy the previous image tag; migrations are written to be backwards compatible for one release.
- Database rollback is by restore, not by down-migrations.

## 9. Definition of done for every ticket

Code reviewed (self review checklist is fine for a solo developer), tests added (unit plus at least one
authorization abuse case for each endpoint), OpenAPI updated, translation keys in both languages, no new
personal data without an entry in the data inventory, CI green.
