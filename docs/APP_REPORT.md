# UniStay: what the app does and what is in it

Report date: 1 December 2026

## In short

UniStay helps university students in Egypt find a place to live, and helps landlords rent to them. Students
search listings near their campus, compare them, ask to visit or book, chat with the landlord and leave reviews
after a visit. Administrators check accounts and listings and handle reports. Everything works in English and
Arabic.

## Who uses it

| App | Who | Platforms |
| --- | --- | --- |
| **UniStay** (`apps/student_mobile`) | Students and landlords: each account gets the screens for its role | Android, iOS, web |
| **UniStay Landlord** (`apps/landlord_mobile`) | Landlords only | Android, iOS, web |
| **UniStay Admin** (`apps/admin_web_dashboard`) | Administrators | Web |

Universities covered: Cairo University, 6th of October University, MSA University and Ain Shams University.
Prices are in Egyptian pounds.

## Features for students

**Finding a place**

- Home feed with recommendations that explain themselves ("matches your recent search", "fits your budget").
  Choosing a university filters the Home results too.
- Recommendations as a stack of cards, best match in front. Swiping a card away (or "Not interested") refuses
  it and lowers that kind of listing in later suggestions, with animated undo and redo. The buttons sit on the card itself.
- Learning recommendations: they adjust on the phone to what the student opens, saves, requests or refuses. They
  can be reset or switched off.
- Search by typing a sentence in English or Arabic, for example a budget, university, room type, facilities,
  walking time, or things to leave out ("without parking").
- Filters: university, distance from any campus, rent, room type, gender, furnished, rooms, facilities and nearby
  services. Active filters show as removable chips.
- Map of listings around campus (OpenStreetMap). Selecting a listing draws an animated walking route along the
  streets from the university, with its length and an approximate walking time. If no route can be fetched, a
  straight line is drawn and labelled as such.
- Saved places, comparison side by side, recently viewed and "Continue looking".

**Judging a listing**

- Photos, facilities, house rules, nearby services, map, distance and approximate walking time.
- "Verified landlord" and "Inspected" badges.
- Price guide: how the rent compares with similar listings.
- The landlord's usual reply time.
- Reviews with category scores, only from students who visited or stayed. Verified university students are marked.

**Renting**

- Visit and booking requests, rescheduling and cancelling, with limits on beds and visit times.
- Three ways to contact the landlord: chat, email and phone call. Chat is open from the start; email and call open
  after the landlord accepts a visit or move-in request.
- The chat has read marks, retry, and a warning when a message asks for a deposit.
- Draft tenancy agreement in English and Arabic from an accepted booking, with a move-in checklist and deposit
  receipt. It is a draft for a lawyer to check; nothing is signed in the app.
- In-app help assistant that answers questions and finds listings. It follows fixed rules and uses no outside AI
  service.

**My Room: after moving in**

- Once an accepted move-in has started, the Saved tab becomes **My Room**; Saved moves to Profile.
- A pixel-art home seen from above, with the student and the others living at the same listing. Each character
  walks to where their status puts them, and a tap on the floor walks your own.
- Statuses: at home, studying, sleeping, cooking, cleaning and away. Roommates see each other's first name and
  status, and nothing across a block.
- Shared fridge, drawn in pixel art: put in an item for everyone or just yours, and tap a drawing to share or take
  out your own or mark a shared one used up. Others' own items carry a lock.
- "Someone took my food!": an alarm for the roommates, then a game to find the imposter. Each votes in secret or
  presses "It was me". The one named by most, and by at least two, is shown as the suspect, marked as a guess.
- Task board, drawn in pixel art: pin a task, take it, say it is done, and the others vote whether it really was.
  Confirmed tasks give points, shown with a crown on the leader.

**Account**

- Sign up with email or Google. The email address is confirmed with a 6-digit code on an animated screen (a
  pasted code fills all the boxes), or with a link instead.
- Password reset by email.
- Animated logo while the app starts.
- Optional monthly budget, preferences, language and light or dark theme.
- Identity verification by uploading documents.
- Notifications with swipe to delete and Undo.
- Block and report people, listings, messages, reviews and requests.
- Help centre: chat with support, support tickets with their status, and email.
- Account deletion.

## Features for landlords

- Dashboard with views, saves and waiting requests.
- Add and edit listings with photos and a map pin, mark them full, delete them.
- Accept, reject or cancel requests, grouped into booking and visit requests.
- Chat, and a limited profile of students who made contact.
- Analytics for all listings and for each one, with daily figures and reply time.
- A clear notice when listings are hidden, and why.
- Tenancy agreement draft for accepted bookings.

## Features for administrators

- Overview with totals and items needing attention.
- Verification queue: open documents, approve, ask for new ones, reject or revoke; switch the requirement on or
  off. Warnings when a phone number or document is used by more than one account.
- Users: search, view activity, suspend and restore.
- Listings: feature, mark inspected, delete.
- Bookings and reviews moderation.
- Reports about listings, messages, reviews and requests.
- Support inbox: read and answer users' tickets and chats, close and reopen them.
- Activity log of administrator actions.

## Trust, safety and privacy

- Server rules decide who can read and change each record; a phone number is shown to a student only after an
  accepted visit or stay.
- A suspended landlord, or one whose approval is withdrawn or expired, has their listings hidden.
- Student approvals end each academic year. Identity documents are deleted 30 days after a decision.
- Blocking works in both directions.
- Limits on how fast messages, requests, reviews, reports and uploads can be sent.
- Signing out removes the account's data from the device.

## Running costs

The app is written to read as little from Firebase as it can: results are loaded in small pages and reused for a
while, and the server rules limit how much one request may ask for. A rough estimate for 10,000 monthly students
is in [RELEASE.md](RELEASE.md). It is calculated from the code, not measured on a live project.

## How it is built

| Part | Technology |
| --- | --- |
| Apps | Flutter (Dart), shared packages for logic, design and screens |
| Sign-in, database, files | Firebase Authentication, Firestore and Storage |
| Server logic | Cloud Functions (Node.js 22) |
| Access control | Firestore and Storage security rules, tested on emulators |
| Maps | OpenStreetMap; walking routes from the free routing.openstreetmap.de service |

## Your requests and where they stand

| Request | Status |
| --- | --- |
| Admin pages | Done |
| Help chat bot and smart recommendations without an AI provider key | Done |
| Chat, notifications, recently viewed, verification, analytics, animations, sign in without choosing a role | Done |
| Recommendation cards: swipe to refuse, undo and redo, buttons on the card | Done |
| University filter changes the results | Done |
| 6-digit email code with animated screen and paste | Done; sending real email needs your Gmail app password |
| Password reset | Done, checked on the local server |
| Walking route from the university with time and distance | Done, along streets |
| Animated logo at start | Done |
| Contact a landlord by chat, email or call | Done; email and call open after an accepted visit |
| Help centre: tickets, chat with support, email | Done; set your support email address |
| Lower Firebase cost | Done; the saving is estimated, not measured |
| Payments | Plan only, as asked |
| Roommate home with pixel art | Done: the home, statuses and the shared fridge |
| Pixel-art fridge, food alarm and imposter game | Done: secret vote or confession |
| Task board with votes and points | Done |
| Online chess, vouchers for points | Planned, not built |
| Roommate matching (finding roommates) | Postponed, as asked |

## Not included

- **Payments:** planned only.
- **Roommate matching** (finding people to share with): postponed.
- **Chess and vouchers** in the roommate home: planned only.
- **SMS phone codes and automatic reading of ID numbers.**
- **Any external AI service.**

## State of the project

- Tested with automated tests and on local Firebase emulators with demo data.
- Nothing is deployed to the live Firebase project.
- Not yet tried: real phones, push notification delivery, Google sign-in, sending codes through a real Gmail
  account, iOS builds (they need a Mac) and the live database.
- Needed before release: Firebase setup and paid plan, a Gmail app password for sending codes, deployment in the
  right order, app signing keys, hosting, and legal and Arabic language review. The steps are in [RELEASE.md](RELEASE.md).

## Running it on your computer

1. Start the Firebase emulators and load the demo data (see [TESTING.md](TESTING.md)).
2. In an app folder, run `flutter run -d chrome --dart-define=USE_EMULATORS=true`.
3. Demo accounts are listed in `functions/scripts/seed-demo.js`.
