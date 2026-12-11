# 🎓 UniStay – Student Housing Platform

<img width="1024" height="1024" alt="WhatsApp Image 2026-09-01 at 5 03 01 PM" src="https://github.com/user-attachments/assets/192dfc02-d746-4c2a-b9a7-4b9946ce456d" />

UniStay is a modular Flutter monorepo for a student housing marketplace, backed by Firebase: one app for
students and landlords, a separate landlord app, and a web dashboard for administrators.

## Status

Working version on Firebase (Auth, Firestore, Storage, Cloud Functions), tested on local emulators only; nothing is
deployed. Domain tests: 285 passing. The next stage is a move to Oracle Cloud (PostgreSQL + Redis + an API) with
Cloudinary for photos; the plan is kept in `docs/` as it is written. Run it locally with the emulators:
[`docs/TESTING.md`](docs/TESTING.md) (layer 8) and "Running against local emulators" below. Production plans: [`docs/plans/`](docs/plans/README.md).

## Screenshots

Captured from the web builds running on the local Firebase emulators with the demo data from `functions/scripts/seed-demo.js`
(names, prices and messages are sample data).

**Student and landlord app**

<table><tr><td align="center"><img src="docs/screenshots/01-welcome.png" width="230"><br><sub>Welcome</sub></td><td align="center"><img src="docs/screenshots/02-welcome-arabic-dark.png" width="230"><br><sub>Arabic, RTL and dark mode</sub></td><td align="center"><img src="docs/screenshots/03-sign-in.png" width="230"><br><sub>Sign in</sub></td></tr><tr><td align="center"><img src="docs/screenshots/04-home-recommendations.png" width="230"><br><sub>Smart Recommendations</sub></td><td align="center"><img src="docs/screenshots/05-search.png" width="230"><br><sub>Search and filters</sub></td><td align="center"><img src="docs/screenshots/06-property-details.png" width="230"><br><sub>Property details</sub></td></tr><tr><td align="center"><img src="docs/screenshots/07-campus-map.png" width="230"><br><sub>Campus map</sub></td><td align="center"><img src="docs/screenshots/08-saved.png" width="230"><br><sub>Saved and compare</sub></td><td align="center"><img src="docs/screenshots/09-chat.png" width="230"><br><sub>Chat with safety warning</sub></td></tr><tr><td align="center"><img src="docs/screenshots/10-profile.png" width="230"><br><sub>Profile</sub></td><td align="center"><img src="docs/screenshots/11-landlord-dashboard.png" width="230"><br><sub>Landlord dashboard</sub></td></tr></table>

**Admin dashboard**

<table><tr><td align="center"><img src="docs/screenshots/12-admin-overview.png" width="430"><br><sub>Admin overview</sub></td><td align="center"><img src="docs/screenshots/13-admin-verifications.png" width="430"><br><sub>Verification queue</sub></td></tr><tr><td align="center"><img src="docs/screenshots/14-admin-listings.png" width="430"><br><sub>Listings moderation</sub></td><td align="center"><img src="docs/screenshots/15-admin-reports.png" width="430"><br><sub>Reports</sub></td></tr></table>

## Vision

Every university student in Egypt should be able to find a safe, fairly priced place to live near campus in minutes,
in Arabic or English, without chasing social media groups or paying a broker. Every landlord should reach verified
students and build a reputation that follows their listings.

We build trust first: verified landlords and students, inspected listings, reviews only from real stays, private
contact details, and fast moderation. Growth follows trust, one campus at a time.

## Roadmap

| Stage | What we build | Status |
| --- | --- | --- |
| **Now** | Marketplace on Firebase: listings, search and map, bookings and visits, chat, reviews, verification, admin dashboard, My Room (roommate home) | Built and tested locally, not deployed |
| **Phase 0: stabilise** | Green CI, signed release builds only, data inventory, Dependabot | In progress |
| **Phase 1: foundation** | Oracle Cloud servers, NestJS API, PostgreSQL and Redis, backups and monitoring | Planned |
| **Phase 2: identity and data** | Own sign-in (JWT), listings and search on PostgreSQL, photos on Cloudinary | Planned |
| **Phase 3: transactions** | Bookings, chat over WebSocket, reviews, verification, notifications and the admin API | Planned |
| **Phase 4: apps on the new backend** | Flutter apps and admin dashboard moved off Firebase, real-device testing | Planned |
| **Phase 5: hardening and beta** | Security review (OWASP ASVS L2), load tests, closed beta at one university | Planned |
| **v1.0** | Public launch of the core marketplace | About 12 weeks of work |
| **v1.1** | Featured listings for landlords, referral codes, saved-search alerts, public web listing pages | Next |
| **v1.2** | My Room on the new backend, landlord response badge, neighbourhood guides | Later |
| **v2.0** | Roommate matching, in-app payments for deposits and rent, e-signature for tenancy agreements | Later |

What we want to build next, in order of value:

1. **Move to our own backend** (Oracle, PostgreSQL, Redis, Cloudinary) so costs stay low and we are not tied to one vendor.
2. **Launch at one university** with 100 to 200 seeded, verified listings, then open the next campus.
3. **Landlord revenue:** free for students; landlords pay for featured listings and a verified badge.
4. **Safety features:** photo moderation, duplicate listing detection, scam warnings in chat, saved-search alerts.
5. **Roommate matching and payments,** once the marketplace is stable and the legal setup is ready.

The full plans are in [`docs/plans/`](docs/plans/README.md): the analysis of critical features and gaps, the production
implementation plan, enhancements and new features, the security and test plan, and costs and barriers to entry.

## Workspace

- `apps/student_mobile` — the main app, **UniStay**, for students and landlords: sign up as either, and each
  account gets the screens for its role. Students get a home feed with Smart Recommendations, search, filters,
  OpenStreetMap campus map, property details, reviews, saved & compare, recently viewed, booking / visit
  scheduling, chat and the help chat bot. Landlords get the screens of the landlord app, which this app includes.
- `apps/landlord_mobile` — **UniStay Landlord**, the landlord-only app: dashboard & analytics, listings (add /
  edit / mark full / delete, photo upload), booking & visit requests, chat
- `apps/admin_web_dashboard` — web dashboard for administrators (web only):
  - **Overview:** platform totals, items needing attention, breakdowns and recent activity
  - **Verifications:** open the documents accounts send, decide on them, and switch the approval requirement on
    or off (off by default). A student's approval ends on a 1 October; documents are deleted 30 days after a decision.
    An account whose phone number or document another account also has carries a warning that opens those accounts
  - **Users:** search accounts, see their activity, suspend or restore them. While a landlord is suspended, or
    their verification is revoked or expired, their listings are hidden from students
  - **Listings:** feature / unfeature, mark inspected (a date and a short note, shown on the listing) or remove the
    mark, delete. Owners cannot write the mark, and it is removed when they change the title, address, university or
    map pin
  - **Bookings:** all booking and visit requests, remove abusive ones
  - **Reviews:** delete
  - **Reports:** listing reports (resolve, or remove the listing), chat message reports (dismiss, or delete
    the message) and review reports (dismiss, or delete the review). Every open report can be reached; of the
    closed ones the newest 100 of each kind are listed
  - **Activity log:** actions taken through the dashboard

  Sign-in is email and password, and only accounts with an `admins/{uid}` document get past the gate.
- `packages/unistay_domain` — pure Dart models, filter/sort and recommendation logic, repository contracts
- `packages/unistay_core` — Firebase Auth / Firestore / Storage repositories, session & settings state,
  English/Arabic translations (`gen-l10n`), push, App Check and Crashlytics setup, sample data
- `packages/unistay_design_system` — colour tokens, light & dark themes, the UniStay logo, shared widgets
- `packages/unistay_shared_features` — screens used by the student and landlord apps (welcome, sign in / sign
  up, the email-link page, messages, chat, profile, edit profile, notifications, help, terms) and the app shell /
  routing helpers
- `functions` — Cloud Functions (Node 22): rate limits and upload limits, booking checks, notifications and push,
  cleanup after a deleted account or listing, and the help chat bot
- `rules-tests` — emulator tests for the security rules and Cloud Functions
- `docs` — [handover notes](docs/HANDOVER.md), [release steps](docs/RELEASE.md), [testing plan](docs/TESTING.md) and
  [`docs/implementation/`](docs/implementation/README.md), the implementation guide: ground rules, conventions
  and the roadmap's task cards, one file per phase

Booking, messaging, reviewing, reporting and publishing need a verified email. Students who verify a listed
university address get a **Verified Student** badge.

Accounts can send identity documents from **Profile → Verification** (students: proof of enrolment or a student
ID; landlords: a national ID and proof of the right to rent), which only administrators can open. When an
administrator turns the requirement on, publishing a listing, booking, messaging and reviewing also need an
approved verification. A student's approval ends on the next 1 October at least 60 days away, after which new
documents can be sent; a daily function marks it expired and deletes identity documents 30 days after a decision.

The student and landlord apps support English ⇄ Arabic (RTL) and light ⇄ dark mode from the welcome and profile
screens.

## Getting started

Requirements: Flutter 3.47 or newer (Dart 3.13; CI uses 3.47.1) and a Firebase project. Cloud Functions need
Node 22, and the local emulators need Java 21 or newer.

The platform folders are already committed (`android/`, `ios/` and `web/` for the student and landlord apps,
`web/` for the admin dashboard), so there is no need to run `flutter create`.

```bash
dart pub global activate flutterfire_cli
npm install -g firebase-tools   # for deploying security rules

# 1. Fetch dependencies (the local packages are linked by path).
for dir in packages/* apps/*; do (cd "$dir" && flutter pub get); done

# 2. Connect each app to your Firebase project (overwrites lib/firebase_options.dart).
cd apps/student_mobile      && flutterfire configure --project=<your-project-id> && cd ../..
cd apps/landlord_mobile     && flutterfire configure --project=<your-project-id> && cd ../..
cd apps/admin_web_dashboard && flutterfire configure --project=<your-project-id> && cd ../..

# 3. Deploy the indexes first, and wait until the Firebase console shows them as built:
#    the message and booking request lists fail without them.
firebase deploy --only firestore:indexes --project <your-project-id>

#    Then deploy the rules and Cloud Functions (functions need the Blaze plan). For a project that
#    already has users or data, follow the deployment order in docs/RELEASE.md.
cd functions && npm install && cd ..
firebase deploy --only firestore:rules,storage,functions --project <your-project-id>

# 4. Run (each from the repository root, in its own terminal).
cd apps/student_mobile      && flutter run
cd apps/landlord_mobile     && flutter run
cd apps/admin_web_dashboard && flutter run -d chrome
```

### Firebase console setup

1. **Authentication → Sign-in method:** enable **Email/Password** and **Google**.
   For Google on Android, add your debug/release SHA-1 fingerprints to the Android app in
   project settings, then re-run `flutterfire configure`. For iOS, add the `REVERSED_CLIENT_ID`
   URL scheme from `GoogleService-Info.plist` to `ios/Runner/Info.plist`.
2. **Firestore Database:** create a database (production mode), then deploy `firestore.rules`.
3. **Storage:** enable it, then deploy `storage.rules` (used for listing photos and verification documents). The
   admin dashboard downloads documents in the browser, so the bucket also needs a CORS setting that allows the
   dashboard's address (see [`docs/HANDOVER.md`](docs/HANDOVER.md)).
4. **Image picker:** no extra setup. Both iOS `Info.plist` files already have
   `NSPhotoLibraryUsageDescription`.

Optional build settings, passed as `--dart-define`: `RECAPTCHA_SITE_KEY` (App Check on web),
`FCM_VAPID_KEY` (web push), `SUPPORT_EMAIL` (help screen) and `SHARE_BASE_URL` (public address of the student web
app, added to shared listings). Follow [`docs/RELEASE.md`](docs/RELEASE.md) for the first deployment and release.

**Deploy the rules and the app update together.** The current `firestore.rules` and `storage.rules`
reject some writes that older builds make (for example, a review saved under a random id instead of
`propertyId__userId`, or a listing created with non-zero counters). Ship the new rules with the new app builds.

These go out in the same release:

- **Rules:** `firestore.rules`, `storage.rules` (after `firestore.indexes.json`).
- **New functions:** `onBookingDeleted`, `onBlockCreated`, `onProfileRenamed`, `onStudentProfileWritten`,
  `onVerificationWritten`, `onListingUpdated`, `onListingViewed`, `onListingSaved`, `onListingDeleted`,
  `onMessageReportCreated`, `onReviewReportCreated`, `onReviewDeleted`, `onAccountDeleted`, `onPhotoUploaded`,
  `assistantChat`, `onSuspensionWritten`, `onProfilePhoneWritten`, `dailyVerificationUpkeep`, `onMessageWritten`,
  with the others in `functions/index.js`.
- **Conversations:** run `backfill-conversations.js` from `functions/` after the deploy and **before the new apps
  are released**: their conversation list shows only the records it and `onMessageWritten` write.
- **Scripts, run once each from `functions/` afterwards** (they only report until given `--apply`):
  `backfill-roles.js`, `backfill-reviewers.js`, `backfill-contacts.js`, `backfill-stays.js`,
  `backfill-student-cards.js`, `backfill-visibility.js`, `backfill-keywords.js`, `check-listings.js`, `backfill-request-counts.js`.

The order is step 10 of [`docs/RELEASE.md`](docs/RELEASE.md); why they go together is in
[`docs/HANDOVER.md`](docs/HANDOVER.md#what-must-be-deployed-together).

### Granting admin access

The admin dashboard lets a user in only if a document `admins/<uid>` exists. Clients can never
create it, so grant access by hand:

1. In the Firebase console, **Authentication → Users**, copy the user's **User UID**. Create the account
   yourself first, or confirm that the existing account's email is verified and belongs to you. Never grant
   admin to an account that someone else registered with that address: anyone can sign up with any email.
2. **Firestore Database → Start collection** (or **Add document** if `admins` already exists):
   collection ID `admins`, document ID = the UID from step 1. The document can be empty; its presence is the grant.
3. Sign in to the admin dashboard with that account. To revoke access, delete the document.

### Trying it out

1. Open the **landlord app** (or the main app), create a landlord account, verify its email, and add a
   listing with **Add New Property**. In debug and emulator builds, a landlord with no listings can also tap
   **Load sample listings** on the dashboard (publishes the five sample properties from the design, without photos,
   under your account).
2. Open the **main app**, create a student account, and browse, save, compare, book a visit or
   message the landlord. The landlord sees requests and messages live.

An account has one role, fixed when it is created. The main app accepts both roles; the landlord app accepts
landlord accounts only.

## Data model (Firestore)

```
users/{uid}                        profile (role, university, budget, language, favorites, recent searches and views…)
users/{uid}/notifications/{id}     in-app notifications, written by Cloud Functions only
users/{uid}/devices/{token}        push tokens
users/{uid}/blocked/{otherUid}     people this user blocked: no messages or booking requests either way
roles/{uid}                        write-once copy of the account's role
studentCards/{uid}                 name, picture, university, member since and verified: what a landlord a student has contacted sees (unless either blocked the other), written by Cloud Functions only
rateLimits/{uid}                   write counters and temporary blocks, written by Cloud Functions only
rateLimits/{uid}/events/{eventId}  what Cloud Functions already did for an event, so a retry does not repeat it
properties/{id}                    listings (landlordId, lat, lng, keywords, inspection mark written by admins, hidden written by Cloud Functions); no phone number
properties/{id}/private/contact    the landlord's phone number: for the owner, admins and students with a stay there
properties/{id}/viewedBy/{uid}     one view per user
properties/{id}/favoritedBy/{uid}  marker that a student saved a listing (keeps favoritesCount honest)
properties/{id}/reviewers/{key}    marker that an email address reviewed the listing (key = hash of the address)
properties/{id}/dailyStats/{day}   views, saves, requests and accepted requests of a Cairo day (yyyymmdd), for the owner and admins; collected from its release on, written by Cloud Functions only
listingRequesters/{propertyId__uid} a student counted in a listing's requestsCount; Cloud Functions only
propertyIds/{id}                   write-once registry of listing ids (landlordId); a deleted id cannot be reused
reviews/{propertyId}__{userId}     reviews — one per student per listing; adding one updates the listing's rating
bookings/{id}                      bookings & visits (studentId, landlordId)
stays/{propertyId}__{studentId}    an accepted visit or stay, from a day; needed to review or see the phone, written by Cloud Functions only
messages/{id}                      chat messages (threadId, participants[])
conversations/{threadId}           a conversation's names, listing, newest message and unread counts, for its two participants, written by Cloud Functions only
contacts/{landlordId}__{studentId} a student has messaged or booked this landlord, who may then message them (names of both), written by Cloud Functions only
reports/{propertyId}__{userId}     a user's report on a listing (status open | resolved), read by admins
messageReports/{messageId}__{uid}  a receiver's report on a chat message, read by admins
reviewReports/{reviewId}__{uid}    a report on someone else's review, read by admins; removed with the review or listing
admins/{uid}                       presence = admin access (created by hand, see above)
verifications/{uid}                an account's verification: documents it sent and an admin's decision
config/verification                {enforced}: approval needed to publish, book, message and review (admins write)
identityKeys/{key}                 fingerprint of a phone number or verification document, with the accounts that have it (a document's stays after the file, until the account is deleted); Cloud Functions only
verificationFlags/{uid}            other accounts with the same phone number or document, read by admins, written by Cloud Functions only
suspensions/{uid}                  presence = account suspended, with the reason (admins only)
adminLog/{id}                      activity log of dashboard actions (append-only)
deletedAccounts/{uid}              record of a deleted account, written by Cloud Functions only
assistantUsage/{uid}               chat bot message count for its limit, written by Cloud Functions only
```

Storage holds listing photos in `property_photos/{landlordId}/` and verification documents in
`verification_docs/{uid}/` (written once by their owner, read by admins only, deleted 30 days after a decision,
or 30 days after upload when no pending request names them, and with the account).

## Smart Recommendations

The Home screen ranks listings with a small content-based recommender that runs on the device, with no AI model or
outside service (`computeRecommendations` in
[`recommendation_engine.dart`](packages/unistay_domain/lib/src/logic/recommendation_engine.dart)). It learns from
the listings a student has viewed, saved and asked to visit or book, matches their recent searches, and combines
that with their budget (optional, asked at sign-up), university, distance to campus, roommate and property type
preferences, ratings and popularity. Each recommendation shows its reasons. Edit Profile → Monthly Budget changes the
results. Besides the pages the home screen shows, a bounded set of listings by campus and budget is read to choose
from.

They show as a deck of cards, the best match in front. Swiping the front card to either side, or the button under the
deck, marks it "Not interested" and reveals the next. Undo and redo under the deck bring cards back and send them
away again, taking back or reapplying what was learned; that history lasts while the app runs. The refusals themselves
are remembered on the device for the account, and "Show them again" resets them. On the web the focused card also
answers the arrow keys, Delete, Ctrl+Z and Ctrl+Y.

The university chosen under the home screen's search box, which Search, Map and Filters share, rules the whole home
screen: with one chosen, every section holds only its listings, scored and measured from its campus; with all
universities, listings of every university show, measured from the student's own campus.

## Distances and walking time

Search can ask for listings "within N km of" any university, or a walking time ("10 minutes walk from MSA"),
whichever university a listing is listed for; the distance is measured from the listing's map pin. A nearest-first
order is measured from one campus. Walking times are estimates, shown as "about": 4.8 km/h over a way 1.3 times the
straight line.

## Chat bot

The help chat bot in the main app (student screens) is the `assistantChat` Cloud Function, with its logic in
[`functions/lib/assistant.js`](functions/lib/assistant.js). It is rule-based, with no AI provider or API key: it
reads an English or Arabic message and either searches the listings or answers a question about the app. It is
sent only the message and the app language; the function also reads the caller's university, to measure a "nearest"
that names no university from it. It stores nothing about the conversation, and limits each account to 30 messages
in 10 minutes.

## Running against local emulators

Set `--dart-define=USE_EMULATORS=true` to point an app at the local Auth (9099), Firestore (8080), Storage
(9199) and Functions (5101) emulators instead of the live project. Such a build uses the project id `demo-unistay`,
under which nothing can reach a real project, so start the emulators with `--project demo-unistay`. A web emulator
build keeps no session, so a reload signs you out. Use the web for emulator builds, or a debug build of the main app
on an Android phone connected by USB (`adb reverse` for the four ports). Other Android builds refuse to start while
`google-services.json` names a real project. The steps are in [`docs/TESTING.md`](docs/TESTING.md) (layer 8). For the
admin dashboard:

```bash
cd apps/admin_web_dashboard && flutter run -d chrome --dart-define=USE_EMULATORS=true
```

The emulator UI is turned off in `firebase.json`, so write the `admins/<uid>` document to the Firestore
emulator (port 8080) another way, and never create it by hand in the live project for testing.

## Useful commands

```bash
flutter analyze packages apps                       # analyze every package and app
cd packages/unistay_domain && dart test             # domain logic tests
cd packages/unistay_core && flutter test            # same in the other packages and in each app
cd functions && npm install && npm test             # Cloud Functions unit tests
cd rules-tests && npm install && npm test           # security rules tests (needs Java and the emulators)
cd rules-tests && npm run test:functions            # Cloud Functions against the emulators
cd packages/unistay_design_system && flutter test tool/generate_icons.dart   # redraw app and notification icons
```
