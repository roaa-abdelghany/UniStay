# 06. Master plan: phases, steps, tests and exit criteria

Date: 13 December 2026. Turns the findings of [05-deep-analysis.md](05-deep-analysis.md) into work that can be
planned, built, tested and signed off. The Firebase-to-Oracle migration in
[01-production-implementation.md](01-production-implementation.md) keeps its own phases; this plan calls its phases
**M0 to M6** so the two are never confused. Graphs use Mermaid and render on GitHub.

## 1. Decisions recorded (owner, 13 December 2026)

| Topic | Decision | Consequence |
| --- | --- | --- |
| Bed release when a stay ends | **Planned, not now.** Goes into this plan as phase M3 | No lease-end job is built until M3 starts |
| Visit privileges | **Keep as is.** An accepted visit still unlocks reviews, the phone number and the email | Finding L6 is closed as "accepted behaviour"; document it in `docs/HANDOVER.md` |
| Gender-separated listings | **Stay a filter**, not enforced | Finding L4 is closed; no gender check in booking |
| Backend rewrite | **Adjust backend and configuration for Oracle, but do not deploy.** Firebase stays the live backend | Phase M6 prepares code and config only; nothing is applied to any cloud account |

Standing rules for every phase: nothing is deployed; everything runs on the local emulators (`demo-unistay`); no
change is committed or pushed without the owner asking; commits use the identity already set in git.

## 2. Roadmap

```mermaid
gantt
    title Master plan (estimates for one developer, in weeks from 14 Dec 2026)
    dateFormat  YYYY-MM-DD
    axisFormat  %d %b
    section Foundation
    M0 Land availableFrom, CI, docs fixes     :m0, 2026-12-14, 7d
    section Quick wins
    M1 Performance quick wins                 :m1, after m0, 14d
    section Integrity
    M2 Data integrity and rules               :m2, after m0, 14d
    section Lifecycle (later)
    M3 Stay lifecycle and bed release         :m3, after m2, 21d
    section Cost shape
    M4 Query and function cost                :m4, after m1, 21d
    section Market
    M5 Market features                        :m5, after m3, 28d
    section Oracle readiness
    M6 Oracle config prepared, not deployed   :m6, after m2, 28d
```

```mermaid
flowchart LR
    M0[M0 Foundation] --> M1[M1 Performance quick wins]
    M0 --> M2[M2 Data integrity]
    M2 --> M3[M3 Stay lifecycle and bed release]
    M1 --> M4[M4 Query and function cost]
    M3 --> M5[M5 Market features]
    M2 --> M6[M6 Oracle readiness]
    M4 --> M6
    M6 -. "never deployed in this plan" .-> X((Deploy decision))
```

M1 and M2 can run side by side. M3 waits for M2 because it needs the bed counters of step M2.2. M6 only prepares: its
exit criteria stop short of any cloud apply.

## 3. Phases

Each phase lists its **requirements**, **steps** (how it is done), **tests**, and **exit criteria**. A phase is done
only when every exit criterion holds. Sizes: S under a week, M one to three weeks, L more than three.

### M0. Foundation (S)

**Requirements**
- The availability feature (`availableFrom`) is reviewed and ready to land.
- Tests can run on Windows without path-length failures.
- Docs agree with each other and with the code.

**Steps**
1. Add rules and functions tests for `availableFrom` (rules accept a valid day or null and reject `2027-02-31`,
   `soon`, a number; `overLimits` flags the same). Run them on the emulators.
2. Commit the feature branch `feat/available-from-date` (owner asks first); keep `pubspec.lock` files out.
3. Write a short `docs/WINDOWS.md`: enable long paths, keep the repo under a short path such as `C:\r`.
4. Fix the contradictions listed in 05 section 4 (email provider, Android signing wording, index count, test counts,
   remote status, `data-inventory.md` gaps, My Room scope).
5. Replace the placeholder `firebase_options.dart` workflow with a documented `flutterfire configure` step and a
   `firebase_options.emulator.dart` option so a clone can run on emulators without editing tracked files.

**Tests:** `cd rules-tests && npm test`; `cd functions && npm test`; all Dart suites green from a short path.

**Exit criteria:** rules and functions tests for the new field pass; docs checked against the code by a second reader;
a fresh clone runs on the emulators following only the docs.

### M1. Performance quick wins (M)

**Requirements:** lower data download and rebuild cost with no behaviour change.

**Steps**
1. **Thumbnails and cache (P8).** Generate 400 px and 1000 px variants, store `thumbUrl`, use it on cards, add a disk
   cache (`cached_network_image`). Measure bytes per 20-card page before and after.
2. **Rebuild scope (P7).** `BlocSelector` for the inputs of Home, Search, Map and Details; memoise the ranking on a
   key; one sort instead of a sort per pick; precompute word sets.
3. **Startup (P11).** `runApp` first with a splash; `Future.wait` for independent init; defer Crashlytics.
4. **Unread and paging (P9).** Per-conversation `unread` counter read from `conversations`; `startAfterDocument` paging
   in `UserListCubit` instead of raising a limit.
5. **Search list (M3 of the analysis).** `ListView.builder` straight over items with `ValueKey(id)`.

**Tests:** a widget test that opening a listing does not rebuild Home (count builds with a probe); a unit test that
ranking is not recomputed for an unchanged key; a golden or size test that a card requests the thumbnail URL;
a paging test (no duplicates, no gaps) on the emulator.

**Exit criteria:** bytes per 20-card page down by at least 70 percent; Home rebuilds on a profile write drop to the
changed inputs only; cold start to first frame measured with `flutter run --profile` and recorded in `docs/`.

### M2. Data integrity and rules (M)

**Requirements:** the database cannot reach states the app should never show.

**Steps**
1. **Hidden listings (L3).** Backfill `hidden:false` on every listing (script with `--apply`), then require
   `hidden == false || isOwner() || isAdmin()` in `get` and `list`; the app queries `where('hidden','==',false)`.
2. **Bed counters (L2).** Owner-set `bedsTotal` and function-set `bedsHeld`; `availableBeds = bedsTotal - bedsHeld`
   kept by the functions; rules bound `bedsTotal` to 0..200 and stop owners writing `bedsHeld`. Backfill with a script.
3. **Validation (L12).** Enums for `availability`, `type`, `gender`; `(kind=='visit') == (timeSlot!='Move-in')`; booking
   dates within about 18 months; `validateBooking` checks `availableBeds == 0`; phone format on `private/contact`.
4. **Counters (L14).** `viewAdded`, `reviewAdded` and `viewedBy` require `isVerified()`.
5. **Rate limits (L11).** Block only the offending kind; sliding window.
6. **Review removal (L13).** `onReviewDeleted` recomputes the rating and removes the marker, once per event.
7. **Legacy phones (L15).** Migration script to `private/contact`, then remove the field.
8. **Lookup headroom (P12).** A function-written `pairBlocks` marker frees two lookups on message rules.

**Tests:** one new rules test per step (allow and refuse cases); functions tests for the counters and the review
recompute (replay the same event twice, expect one effect); a migration script test with the dry run default.

**Exit criteria:** all rules suites green; a hidden listing is unreadable by a student through a direct query; owner
edit cannot change `bedsHeld`; migration scripts report zero remaining legacy documents.

### M3. Stay lifecycle and bed release (L), scheduled for later

This is the item the owner asked to keep in the plan and start later. Start only after M2.

**Requirements**
- A move-in stay ends and the bed returns without anyone remembering to do it.
- A booking never stays Pending forever.
- A student who reschedules is warned, and a confirmed spot is not lost silently.

```mermaid
stateDiagram-v2
    [*] --> Pending
    Pending --> Accepted: landlord accepts
    Pending --> Rejected: landlord rejects or slot or bed lost
    Pending --> Cancelled: student cancels
    Pending --> Expired: no answer in N days or date passed (new)
    Accepted --> Cancelled: student or landlord cancels
    Accepted --> Completed: end day passed (new)
    Accepted --> Pending: reschedule (warn first)
    Completed --> [*]
    Expired --> [*]
    Rejected --> [*]
    Cancelled --> [*]
```

```mermaid
flowchart TD
    J[Daily job, Cairo time] --> Q[Query Accepted move-ins with endDay before today and bedTaken true]
    Q --> T{Transaction per booking}
    T --> B[withBedReturned on bedsHeld]
    T --> S[status = Completed]
    T --> N[notify landlord and student]
    B --> V[Listing availability recomputed, manual Fully Booked kept]
```

**Steps**
1. Store `endDay` (yyyymmdd) on a move-in at accept time; index `status`, `kind`, `endDay`.
2. Daily scheduled function with paged queries (batches of 200) and a per-booking transaction, idempotent through the
   event marker already used in `capacity.js`.
3. New terminal statuses `Completed` and `Expired`; accept them in rules, `validateBooking`, the apps' labels (English
   and Arabic) and the admin views.
4. Separate the landlord's manual "Fully Booked" mark from the computed one (L10).
5. Expiry sweep for Pending requests (default 7 days, configurable) with a notification and a "similar listings" action.
6. Reschedule sheet warns that the request returns to pending; optional: landlord approves a reschedule while the old
   slot stays held.
7. Suspended-user screen from `suspensions/{uid}` with reason and a link to support (L8).

**Tests:** a clock-injected functions test for the job (end day yesterday, today, tomorrow; repeated run changes
nothing; many bookings across batches); a rules test for the new statuses; a widget test for the reschedule warning and
the suspended screen in English and Arabic; an emulator end-to-end: accept, advance the clock, expect `Completed`,
bed back, listing available again.

**Exit criteria:** zero Accepted bookings with a past `endDay` after a job run; listing never shows "Fully Booked" with
free beds unless the landlord marked it; the job survives 5,000 bookings in a test within its time limit.

### M4. Query and function cost (L)

**Requirements:** cost and latency do not grow with the catalog.

**Steps**
1. **Other-campus search (P1).** Add a grid or geohash cell field; query `whereIn` on at most 30 cells; lower the cap
   to about 100 when a distance limit is set; return partial pages. Decide with the owner whether to keep the feature
   (see questions).
2. **Pushed-down filters (P2).** Move gender, furnished, rooms and availability into the query with composite indexes;
   show a "refine your filters" hint after two near-empty pages. Audit which `keywords` indexes the app really uses.
3. **Landlord analytics (P3).** Per-landlord rollup document written by a function, or one collection-group query on
   `dailyStats`; cache five minutes.
4. **Chat cost (P4).** Update `conversations` incrementally in one transaction; mark read with one write.
5. **Profile writes (P5).** Move `favorites`, `recentlyViewed`, `recentSearches` to `users/{uid}/prefs/state`.
6. **Hot listing document (P6).** Read `landlordId` outside the transaction; aggregate `views` from `dailyStats`.
7. **Storage and jobs (P13, P14).** Delete photos on listing delete or edit; spread student approval expiry or batch
   the pushes; replace the assistant's 2,000-document read with a summary document.

**Tests:** read-count assertions on the emulator (count documents read per search at 2,000 and 20,000 seeded
listings); function invocation counts per chat message; an index audit script that fails when a query has no index.

**Exit criteria:** reads per search page under 150 at 20,000 listings; at most 5 function invocations and 10
reads/writes per chat message; analytics screen under 20 reads for a landlord with 40 listings.

### M5. Market features (L)

Order by value; each is a vertical slice (domain, rules, functions, apps, English and Arabic, tests).

1. **Per-bed and per-room pricing (units).** `units: [{label, price, gender, beds}]`; booking form picks a unit; capacity
   decrements per unit. Migrates old listings to one unit.
2. **WhatsApp contact** (`wa.me`, `01xxxxxxxxx` to `+20`) behind the existing phone gate.
3. **Notification preferences** per type and quiet hours, enforced in `functions/lib/notify.js`.
4. **Saved-search alerts**, including "a bed opens for September" using `availableFrom`.
5. **Landlord visit slots and blackout days**; show taken slots.
6. **Landlord reply promise** on the booking form; alternatives on rejection.
7. **Booking edits** while Pending (duration, notes) and an optional cancel reason (L9).
8. **Accessibility and RTL pass** with a native Arabic reviewer.

**Tests:** per slice: domain unit tests, rules tests, one emulator end-to-end, widget tests at 360 px, text x2.0, Arabic
and dark; the existing accessibility suite must stay green.

**Exit criteria:** each slice passes its tests and the full student, landlord and shared suites; no new
accessibility failures; Arabic strings reviewed.

### M6. Oracle readiness: prepared, never deployed (L)

**Requirements:** the backend and its configuration can be brought up on Oracle later with one reviewed decision,
without touching Firebase now.

```mermaid
flowchart LR
    A[Apps and admin] --> R[Repository interfaces in unistay_domain]
    R --> F[Firebase implementation: live]
    R -. prepared .-> H[HTTP API implementation: local only]
    H --> API[NestJS API in containers]
    API --> PG[(PostgreSQL)]
    API --> RD[(Redis)]
    API --> C[Cloudinary or object storage]
    IaC[Infrastructure as code for Oracle] -. validate only, never apply .-> Cloud((Oracle cloud))
```

**Steps**
1. Complete `data-inventory.md` and write the Postgres schema as migration files from the Firestore data model
   (README "Data model").
2. Port rules into authorization tests first: each rules test case becomes an API test that must fail against an empty
   API (the rules are the specification).
3. Containerised local stack (`docker compose`): API, PostgreSQL, Redis; no cloud credentials anywhere.
4. Infrastructure as code for Oracle (networking, two VMs, object storage) checked with `validate` and `plan` only;
   no `apply`. Secrets come from environment variables; none are committed.
5. An HTTP repository implementation behind the existing interfaces, selected by a build flag; Firebase stays default.
6. A one-module spike: bookings and capacity on the new stack, checked against the same test cases as M3.
7. Keep auth hybrid for now: Firebase ID tokens verified by the API; own-JWT auth stays a separate decision.

**Tests:** the ported authorization suite; the bookings spike passes the capacity and slot tests; `terraform validate`
and `docker compose config` pass in CI; a script that fails the build if any file contains a cloud credential.

**Exit criteria:** the local stack runs the bookings module against the shared test cases; infrastructure code
validates; a written go or no-go note with measured numbers. **No cloud resource exists.**

## 4. Test strategy

```mermaid
flowchart TB
    U[Unit: domain logic, parsers, recommenders - fast, many] --> W[Widget: screens at 360 px, text x2, Arabic, dark]
    W --> R[Rules tests on the emulator: who may do what]
    R --> F[Functions tests: idempotent events, clock injected]
    F --> E[End-to-end on emulators: sign up to review]
    E --> P[Profile runs: bytes, reads, rebuilds, start time]
```

| Requirement area | Primary test | Where |
| --- | --- | --- |
| Rules and data integrity | emulator rules suites, allow and refuse | `rules-tests/` |
| Functions and lifecycle | `node:test` with injected time and repeated events | `functions/test/` |
| Domain logic | `dart test` | `packages/unistay_domain/test/` |
| Screens | `flutter test` at 360 px, x2 text, Arabic, dark | `apps/*/test/`, `packages/*/test/` |
| Cost and speed | read-count and byte-count scripts, `--profile` runs | `docs/` results page |
| Migration readiness | ported authorization suite, container smoke | `infra/` (new) |

Rules for all tests: never delete or weaken a test to make it pass; a rule or behaviour change comes with a test that
fails before the change; run Flutter tests from a short path on Windows.

## 5. Definition of done (every step)

1. A requirement and a test that fails without the change.
2. English and Arabic strings for anything a user reads.
3. `flutter analyze` clean for errors and warnings; domain, shared, student, landlord and admin suites green.
4. Rules and functions suites green on the emulators.
5. Docs updated: this plan's status line, `docs/HANDOVER.md`, and `data-inventory.md` if data changed.
6. Nothing deployed; no secrets in the diff.

## 6. Risks

| Risk | Mitigation |
| --- | --- |
| Rules and function changes break older app builds (the README already warns about this) | Ship rules, functions and apps together; follow the order in `docs/RELEASE.md`; backfill scripts default to dry run |
| Backfills touch every listing | Run on emulators first; `--apply` only after a reviewed report |
| One developer, many phases | Do M0 to M2 first; M3 to M6 are separable and can slip without blocking the pilot |
| Estimates are guesses | Re-estimate at the end of each phase using measured times |
| Oracle work tempts an early deploy | M6 exit criteria forbid any cloud apply; deployment needs a new decision |

## 7. Questions still open

Answers change the size of M4, M5 and M6. Do not start those steps until they are answered.

1. Target listings per university and in total (5,000? 50,000?) and the real page sizes wanted.
2. Is "within N km of another campus" a headline feature, or can it be limited to the student's own campus?
3. How many listings does a typical landlord have, and how long is their history?
4. Is adding Cloud Functions (thumbnails, rollups, counters) acceptable?
5. Which email sender replaces the Gmail app password, and is a business address available?
6. Is a Mac or an Apple Developer account available for iOS?
7. Final bundle ids, support email and domain.
8. Legal entity and data controller; data residency for ID documents; who reviews the legal text and Arabic.
9. Does the pending-request default of 7 days suit landlords, or should it be shorter?
10. Should My Room ship in v1 or be switched off?

## 8. Status

| Phase | Status |
| --- | --- |
| M0 Foundation | In progress: feature built; rules (537) and functions (73) tests pass; Windows doc, doc fixes and the commit pending |
| M1 Performance quick wins | In progress, backend-independent parts: faster recommendation picking (same order, golden test), heart rebuild scope, parallel start-up done. Left: thumbnails and unread counters (need the backend decision), Home ranking memoisation, search list builder |
| M2 Data integrity | Not started |
| M3 Stay lifecycle and bed release | Planned for later (owner decision, 13 Dec 2026) |
| M4 Query and function cost | Not started, needs answers 1 to 4 |
| M5 Market features | Not started |
| M6 Oracle readiness | Not started; configuration only, never deployed |
