# UniStay: what changed, what is open, what to add next (2026-12-01)

## Start here

**State on 2026-12-01.** All automated checks pass (see "Verification"). Nothing is deployed to the live Firebase
project. What the app does is described in [APP_REPORT.md](APP_REPORT.md).

**What is where.**

| Folder | What it holds |
|---|---|
| `apps/student_mobile` | The combined student and landlord app (Android, iOS, web) |
| `apps/landlord_mobile` | The landlord-only app |
| `apps/admin_web_dashboard` | The admin web app |
| `packages` | Shared logic, data access, design and screens |
| `functions` | Cloud Functions (Node.js 22) and the demo data script |
| `rules-tests` | Security rule and function tests, and the local emulator tools |
| `docs` | This handover, the report, testing and release guides, and the task cards in `implementation` |

**Set up a computer.** Install Flutter (built with 3.47.1), Node.js 22 and Java 21 or newer (a full JDK for Android
builds). Run `flutter pub get` in each app folder and `npm install` in `functions` and `rules-tests`.

**Run it locally.** Follow "Manual end-to-end checklist" in [TESTING.md](TESTING.md): start the emulators, load the
demo data (`functions/scripts/seed-demo.js`, which also lists the demo accounts), then start an app with
`--dart-define=USE_EMULATORS=true`.

**Check a change.** `bash docs/implementation/verify.sh` runs everything; add `quick` to skip the emulator suites.

**Open, waiting for the owner**, in the order of [RELEASE.md](RELEASE.md): a Git remote; the Firebase paid plan with
a budget alert and the database location; signing keys and hosting; a Gmail app password for the sign-up codes
(typed by the owner into their own terminal); legal and Arabic review; then deployment, indexes first.

**Not yet tried:** real phones, push delivery, Google sign-in, codes through a real Gmail account, iOS builds and the
live database. Roommate matching is postponed, the roommate home has no chess yet (see "My Room"), and payments
are a plan only.

## My Room (the roommate home)

A student whose accepted move-in has started gets **My Room** in place of the Saved tab (Saved opens from Profile).
It draws the home in pixel art with the students living at that listing; each chooses a status, and they share a
fridge.

- **Fridge alarm:** the callable `fridgeAlarm` (`functions/lib/fridge-alarm.js`, rules in `alarm-case.js`), one case a
  listing in `fridgeCases/{propertyId}`. One open case at a time, one an hour per person. Votes are secret and deleted
  when it closes: on a confession, when all have answered, when the reporter calls it off, or after a day. A suspect
  needs two votes and more than anyone else, so a home of two only ends by confession. The result shows for a day.
  Players get an inbox notice and push (`fridge_alarm`, `fridge_verdict`). The app reads the home when such a notice
  arrives and every 20 seconds while a case is open. The "alarm" is a flashing screen, vibration and the platform's
  alert sound where there is one; there is no siren recording.
- **Task board:** the callable `choreBoard` (`functions/lib/chores.js`, rules in `chore-board.js`), one document a
  listing, `choreBoards/{propertyId}`. A task is open, taken or being checked. More than half of the others saying yes
  confirms it (5, 10 or 15 points); once yes cannot reach that it goes back to whoever took it; after two days more
  yes than no confirms it. 30 tasks a board, 40 points a person a day. Points are per home and buy nothing yet.
  Notices `chore_check`, `chore_done`, `chore_refused` name nobody.
- **Server:** the callables `myHome`, `setHomeStatus` and `updateFridge` (`functions/lib/household.js`). Membership is
  not stored: it is worked out from bookings that are accepted, hold a bed and are running today. A status is
  `homeStatus/{uid}` and a fridge is one document, `fridges/{propertyId}`; only the functions read and write them, and
  deleting the account removes the status and the items. Members across a block are left out, with their items.
- **Fridge rules:** an item is for everyone or its owner's own. The owner shares or takes out; anyone may mark a
  shared item used up. 20 items a person, 200 a fridge. A suspended account can only take things out. Items of
  someone who moved out are hidden and dropped at the next change.
- **App:** `RoommateCubit` reads the home at sign in, when the app comes back to the front and on pull to refresh;
  drawing is in `apps/student_mobile/lib/home_game/`.
- **To deploy:** the functions (all five callables). No rule or index is added (the new records are closed to apps by
  default).
- **Demo:** `student4@asu.edu.eg` and `student5@msa.edu.eg` share a listing in the demo data, with four items in its
  fridge.
- **Limits:** a newly accepted move-in and a roommate's new status appear only at those reads, not live; characters
  can walk over some furniture; at most 12 people are shown; each sign in and return to the app calls `myHome` once
  for every student, moved in or not.
- **Not built:** chess and vouchers that were discussed. Nobody is notified of a fridge change,
  and there is no history of who took what.

## Support

The help centre now has "Chat with support", tickets with a status, and email; the admin app has a **Support** inbox.
Tickets are `supportTickets/{id}` with `messages` under each. The rules let an account read and write its own, and
administrators all; unverified and suspended accounts may write too. A message limit runs in
`onSupportMessageCreated`, and deleting an account removes its tickets.

- **To deploy:** the rules, the new index on `supportTickets`, and the functions.
- **Set your address:** the email button uses `support@unistay.app` unless the apps are built with
  `--dart-define=SUPPORT_EMAIL=...`.
- Nobody is notified of a new ticket or an answer: the inbox and the user's list show them.
- **Checked:** the automated checks (see "Verification"), and a chat with a reply on the local server.

## Where the code stands

Nothing has been pushed or deployed, and the repository has no remote. `feature/platform-upgrades` is committed up
to `b25eb7d`. **The work after it is not committed**: the safety gaps (review reports, hidden listings, approval
expiry, document deletion, reused phone and document warnings; cards in `docs/implementation/safety-gaps.md`) and
cards F1, F2 and F3 of `docs/implementation/finish.md` (reliability and safety, conversations, and search and
recommendations; see "Reliability and safety", "Conversations" and "What must be deployed together" below).

Card F7 (release readiness) is in the tree too, uncommitted: see "Release readiness" below and
[RELEASE.md](RELEASE.md).

So are the later cards, also uncommitted: F4, F5 and F8 of `finish.md` (screens and accessibility, trust tools,
learning recommendations) and F10 to F14 (the swipe deck, the email code, the map line, running costs and the
animated start; one card file each).

## Verification

Run on 2026-12-01 on the whole tree, with support, My Room, the pixel fridge, the food alarm and the task board in
it (`bash docs/implementation/verify.sh` with `JAVA_HOME` set). One step failed, a student app test of the new task
form; the form's scrolling was fixed and the student app's analysis and tests were run again and passed. Every other
step passed.

| Check | Original code | Now |
|---|---|---|
| `flutter analyze` (packages and apps) | no issues | no issues |
| Dart tests | 5 | 1771 pass (domain 285, core 285, shared 468, design system 66, student 438, landlord 137, admin 92) |
| Security rule tests (emulator) | none | 534 pass |
| Cloud Functions tests | none | 529 unit and 105 emulator integration pass |
| Web builds (student, landlord, admin) | not run | built on 2026-12-01 (emulator test builds) |
| CI (`.github/workflows/ci.yml`) | none | written, never run (needs a push to GitHub) |
| Android builds of the combined app | not run | debug and release (debug-signed) APKs built on 2026-12-01; not run on a device |
| iOS builds | not run | not run |

Cards F2 and F3 were checked by tests only, not on screen; the F3 Firestore queries ran against a stand-in in their
tests. A temporary emulator run of F2, since removed, wrote 120 messages of one conversation at once and marked them
read at once: all 280 function runs ended and the record was right. The F13 read counts are worked out from the code
and checked with test stand-ins, not measured on a real project.

**Password reset** was checked on screen on the emulator (2026-11-30): request, the "Choose a new password" page,
signing in with the new password, and a used link refused.

**Browser checks of 2026-12-01** (web, local emulators, a phone-sized window): the animated start of all three apps
reaching its first screen (the pane drew frames only for screenshots, so smoothness was not judged); student sign-up,
the code screen in test mode, the last three digits entered in one insertion as a paste would be, and the account
verified; a recommendation card swiped away and brought back with Undo; the university picker changing the Home
cards; the line from a university to a listing on the map; Home in Arabic. Later the same day: the walking route
along streets on the map and on a listing's page (fetched from the real routing service by the local function), the
three contact buttons locked and unlocked, and Email asking for a message to the landlord.

**My Room** (student web app, local emulators, a phone-sized window): the home with three students, choosing a
status, and a character walking through a door to its new place. One save failed with "Your status was not saved"
while the busy local server could not start the function; the next one saved.

**Task board** (student web app, local emulators, the browser pane's phone size): walking to the board in the picture,
taking a task, marking it done, the points and crown after the two other demo accounts voted by direct calls, and the
new task form. Not tried on screen: voting yes or no there, giving up, removing, pinning (covered by tests), Arabic,
dark mode and a phone.

**Pixel fridge and food alarm** (student web app, local emulators, the browser pane's phone size): the drawn shelves,
choosing an item, raising the alarm, the alarm screen, voting, waiting, and the imposter shown after the two other
demo accounts voted by direct calls. Not tried on screen: a confession, calling it off, the notification a roommate
receives, vibration and sound, Arabic for the alarm, dark mode and a phone.

**Shared fridge, first version** (student web app, local emulators, a hidden browser at phone size): opening it from the card and by
tapping the drawn fridge (the character walks there first), adding an item for everyone, a roommate's item marked
used up after the question, own and locked items, and the sheet in Arabic. Not tried on screen: taking out and
sharing an item (covered by tests), the on-screen keyboard, dark mode and a phone.

**Browser check of card F1** (web, local emulators with Functions, a temporary test page driving the apps' own
repositories, not the screens): sign out, deletion of an account by deleting only the login, signing up and in again,
a refused wrong-role sign-in, and that no draft, filter or cached document of an earlier account could be read
afterwards. The F1 screens themselves were checked by widget tests only.

**Browser checks of the safety gaps** (local emulators, Cloud Functions running, English): review reports in the
admin app and one sent by a student; both reuse warnings and opening a document; approving a student, with the end
date; suspending and restoring a landlord, with their listings marked hidden and then cleared; a hidden listing in a
student's Saved list and on its page; the revoked landlord's own dashboard. Not checked on screen: expiry and
document deletion by the daily job (the emulator does not run schedules), and Arabic. The mark on the admin account
dialog updates only when the dialog is opened again.

**Browser checks of the third round** (local emulators, Cloud Functions not running): the email-link page (wrong
password verifies nothing, correct password verifies); a shared listing link opening after sign-in; "Smart
Recommendations"; long reviewer names and visit time buttons on a narrow screen; reporting a chat message and
deleting it from the admin app; blocking a landlord (pending request cancelled, accepted one kept); a landlord
cancelling an accepted request.

**Earlier browser checks:** sign-up for both roles, email verification, Arabic layout, sample listings, map picker,
publishing, search, booking and acceptance, chat, favorites, reviews, listing reports, server notifications, admin
moderation, repeat-review refusal, paging, block and unblock, password change.

**Never checked on screen or on real services:** push on a device or browser (tapping it included), the share menu,
real Firebase email links, email recovery on the email-link page, the account deletion button,
Google sign-in, offline logout, the cache clearing on Android and iOS,
"Load more" in search and admin listings and reviews, the map zoom buttons, dark mode in the later rounds.

## Fixed

**Security (original code).** Users could change their own role, accept their own booking, set any listing's rating,
read every profile, notify anyone, and owners could not delete photos. The rules were rewritten.

**Bad logic.** Fake "report submitted" and "link copied"; invented review statistics and listing data; filters hiding
listings above EGP 10,000 or 10 km; 0.8 km distance on every listing; favorites overwritten by stale profile data;
past visits staying "upcoming"; move-in reschedule turned into a visit slot; endless loading without a profile;
photo upload forced to JPEG; stale sign-up screen after landlord logout; saved property type preference ignored.

**Found in walkthroughs.** A web emulator build could send sign-ins to the live project (see below); "Load sample
listings" gave a generic error to an unverified landlord; the map credit was hidden behind the listing card; a
university name stayed English in My Properties; the block button squeezed Accept and Reject.

**Completed features.** Admin moderation dashboard, listing reports, password reset, multiple photos, roommate and
property type preferences, per-category review stars.

**Added on request.** Cloud Functions (rate limits, booking checks, server-written notifications, push), App Check
activation, email and university-email verification, server-side search with paging, OpenStreetMap maps with real
coordinates, full Arabic translation, Crashlytics (student app on Android), Git repository and CI.

**Reliability and safety (card F1).**

- A tapped push opens its conversation, request or screen, after sign-in when needed, from ids only. Android and iOS
  taps and web push itself have never been tried: no push has been delivered by this project.
- When a session ends (sign out, deletion, or the server ending it), the saved drafts and filters go, and so does
  the database cache (`session_cache.dart`). Android and iOS delete it from disk. A web build keeps nothing of
  Firestore on disk but holds in memory every document it has read, also after sign-out, so **the page starts afresh**
  at the app's first address (in every open tab, admin app included; the "Logged out" message shows only briefly).
  Logging out with changes that never reached the server asks first, because they are lost. The web behaviour was
  run against the emulators; **the clearing on a real phone is untested** (no device or emulator was available), see
  `docs/TESTING.md`.
- Account deletion: the app deletes only the login; `onAccountDeleted` does everything else and tells the other party
  of each cancelled request.
- A refused write says "suspended", "try again in an hour" or "needs approval" when that is the account's own state.
  Otherwise the message is the old general one, which never says anyone blocked anyone.
- A new conversation about a hidden listing is taken back by the server, and the sender told.
- Search sentences understand "without", "no", "not", "non", "بدون", "من غير", "غير", "مش" and "بلا".
- Verification emails wait 60 seconds between sends; the admin verification list is paged with exact counts; the
  account dialog's hidden marks update while it is open; a landlord is told which listings kept old contact details.
- Emulator builds and scripts use the project `demo-unistay`. Production builds get their options unchanged (tested).
- No placeholder image or sample video is loaded from elsewhere: listings without photos show the app's own
  placeholder, and the sample listings have no photos or video.

**Conversations (card F2).**

- The conversation list reads one record per conversation, `conversations/{threadId}`, newest first, 50 at a time with
  "Load more", so no conversation drops out however many messages there are. The functions write the records from the
  messages (`functions/lib/conversations.js`); each of the two people reads theirs and no client writes one.
- A record holds the two ids and names, the listing id and title, the first 200 characters of the newest message with
  its sender and time, each person's unread count, and whether the listing is removed. It follows messages sent, read
  and removed by an administrator, renames, account deletion and removed listings.
- A conversation about a removed listing says so, and the chat has no message box (the rules refused such messages
  already). A new message fades in, unless reduced motion is asked for.
- **The updated apps show only conversations that have a record**: `backfill-conversations.js` is part of the deploy
  (step 10.4 of [RELEASE.md](RELEASE.md)).

**Interface and accessibility (card F4).** Nothing new to deploy: no function, rule, index, script or stored field.

- The student home header collapses on scroll (the search box stays); the Featured and "Continue looking" rows show
  only with two listings or more. From 720 px wide the student and landlord apps use a rail at the side instead of the
  bottom bar and grow to 840 px (the admin app already had a sidebar).
- The listing page shows every amenity, labelled beds and rooms and a landlord card; the profile is grouped; the
  landlord's property cards show views and requests ("N+" while older requests are unread) with Delete in a menu.
- A list that cannot be read shows an error with a retry, not an empty state.
- Touch targets of 48 px, text of 12 px or more (14 px for body text), darker text colours, and layouts that hold at
  360 px wide and twice the text size in English and Arabic. `accessibility_test.dart` in the two mobile apps and
  `unistay_shared_features`, and the "accessibility" group of the admin tests, check this with Flutter's guidelines.
  They use the test font: **not yet checked on screen**, on a device or with a screen reader.

**Trust and tools (card F5).** Checked by tests only, not on screen.

- A "Verified landlord" badge on the student's listing cards (the recommendation cards included, not the assistant's
  results), the compare table, the map preview and the listing page's landlord card. It is the listing field `landlordVerified`, which
  only the functions write: true while the landlord's verification is `approved` as a landlord, its end (if any) has
  not come, and they are not suspended. It says that an administrator approved the **account**; the name shown on the
  listing is still the one the owner wrote there.
- Either party of a visit or move-in request can report it (`bookingReports`); the admin Reports screen has a
  "Request reports" tab to remove the request or dismiss the report, and the activity log records both. A report
  keeps its copy of the request's notes when the student deletes their account, as message and review reports keep
  their text: it is the evidence. The privacy text says so (to be checked with the privacy policy).
- Typical reply time (`functions/lib/reply-times.js`): the middle value of a landlord's newest 50 waits, shown on
  their listing pages and in their analytics only from 5 on. A wait is from a student's first unanswered message to
  the landlord's next one (at most one per conversation and day), or from a request to the landlord's first accept,
  reject or cancel. What is never answered does not count, and counting starts at the deploy (no backfill).
- Price guide on the listing page: the rent against the middle rent of at least 5 other shown listings of the same
  type in the same area, else of the same type for the same university, with the number compared. It reads at most
  100 listings for each, so with more than that the comparison is of a part of them.
- Tenancy agreement draft, from an accepted move-in (not a visit), for either party: agreement, move-in checklist and
  deposit receipt, in English and Arabic, to copy or share. Rent, months and start date come from the booking;
  deposit, address, costs and house rules from the listing **as it is now**. Nothing is stored; ID numbers, payment
  terms, the amount received and signatures are blanks to fill in on paper. **The wording was written for the app and
  has not been checked by a lawyer in either language.**

**Learning recommendations (card F8).** Checked by tests only, not on screen.

- On the device, per account, each factor of the recommendations has a weight that moves between half and twice its
  starting value as the student opens, saves and requests listings, or passes over and rejects them. Nothing moves
  before 5 actions. Compared with the other listings loaded, a factor the listing scores high on goes up with an
  action and one it scores low on goes a little the other way. A recommendation shown on 3 days and never opened or
  saved counts as passed over.
- With learning on, popularity is read from each listing's save and request rates (requests count far more), and one
  of the three places goes to a listing under 14 days old, when one fits at least half as well as the best.
- "Why these?" has the switch and the reset. Switched off, the rules are those from before this card.

**Swipe deck and the home screen's university (card F10).** Nothing new to deploy: no function, rule, index, script or
stored field. Checked by widget tests and test-rendered pictures only, **not run in a browser or on a phone**.

- The recommendations are a deck: swiping the front card, or its button, marks it "Not interested"; undo and redo
  take back and reapply what was learned (history while the app runs only). "Show them again" brings every card back
  and clears that history; what the refusals taught stays until "Reset what was learned". New listings keep one place
  in every three cards.
- The university chosen on the home screen (the filter Search, Map and Filters share) now rules the home feed too.
  With one chosen, the feed is three searches by that university and the budget candidates, on existing indexes.

**Release readiness (card F7).** Nothing new to deploy: no function, rule, index, script or stored field.

- App icons of all three apps, drawn from the logo by
  `packages/unistay_design_system/tool/generate_icons.dart`: students blue on white, landlords white on blue, the
  admin app white on dark slate. Web manifests and theme colours match. The launch screens are those colours (see
  "Animated start" below).
- CI also builds the Android debug apps, and the iOS apps without signing on macOS. **Unrun**, like the rest of CI.
- [RELEASE.md](RELEASE.md) lists your release steps.
- An Android debug build of the combined app can use the emulators from a phone on USB (`docs/TESTING.md`). Its debug
  manifest removes `FirebaseInitProvider`, allows plain HTTP to `localhost` and turns off Crashlytics collection and
  messaging auto-start, and emulator builds no longer swap `localhost` for `10.0.2.2` (an Android virtual device
  needs `adb reverse` too). Release builds are configured as before. **Never run on an Android device**, and the new
  icons and launch screens have not been seen on a device.

**Animated start (card F14).** Nothing new to deploy: no function, rule, index, script or stored field. One new
translation key (`adminSplashTagline`). Checked by tests and in a web browser, **not on a phone**, so its smoothness
and the native hand-over are unseen. A notification tapped in the same moment as the sign-in used to open the home
screen instead of its page; fixed (`app_root.dart`).

- On a cold start (and a web reload) all three apps build the logo from its parts in 2.1 s (`LaunchSplash` in the
  design system), then the logo travels to the welcome screen's, or the splash fades into any other first screen. A
  tap skips it; reduced motion shows the finished logo briefly. A start on a shared listing or a notification address
  has none, and a notification tapped while it plays ends it as soon as the app is ready.
- The Android, iOS and web launch screens are now the plain brand colour, with no picture (Android 12 included).
  The `launch_image.png` files and the iOS `LaunchImage` set are no longer used and can be deleted.
- The native launch screen cannot know the app's own dark switch: with it on, the start fades from the light colour
  to the dark one in the first quarter second.
- On the web, signing out reloads the page to clear its cache, so the animation plays again there.

**Added by the second audit's fixes.** Blocking another user, paged message and request lists, size limits on
listings and profiles, and two maintenance scripts in `functions/scripts`.

**Third round (the open issues list).**

- Accounts: deleting an account removes the person's name, phone and notes (reviews, bookings, chats), their
  favorites, photos, listings and profile; a deleted account cannot recreate its profile.
- Email links: our own page applies a verification only after the account password; email-change links are refused.
- Moderation: users report chat messages and admins delete them; blocking cancels or rejects pending requests;
  landlords can cancel requests.
- Limits: photo uploads are limited (120 an hour, 600 a day, 700 files, 1 GiB per landlord); removing a listing
  removes its reviews and favorites.
- Behaviour: the push switch reflects the device permission; favorites saved before verification are counted after it;
  shared links open after sign-in; the share menu replaces copy-only sharing; clearer "not sent" messages; the map in
  the listing form no longer captures the mouse wheel; narrow screens fixed; "AI Smart Recommendations" renamed to
  "Smart Recommendations"; fuller terms and privacy texts.
- Setup: iOS push entitlement and background mode; unconfigured platforms show a setup message instead of crashing;
  secret files ignored by Git; "Load sample listings" only in debug and emulator builds.

**Performance.** Lazy lists, smaller image decoding, narrower chat read query, capped and paged queries.

**Dead code.** Admin stubs, an unused use-case interface and repository method, the drawn street map, unused
packages and strings.

## Contact with your live Firebase project

- A web emulator build used to leave sign-in pointed at the live project after a reload. Four sign-in attempts for
  the throwaway account `landlord@example.test` reached it and were rejected, and a saved emulator session was
  probably sent to it once. Whether an earlier session created any test account there could not be checked. In the
  Firebase console, open **Authentication → Users** and delete any `@example.test` account or test account you do
  not recognise. Emulator web builds now use a placeholder API key and keep no session, so a reload signs you out.
- Starting the local emulators with Functions under the real project ID made the Firebase tool report it was unable
  to fetch the project's configuration, which indicates it tried to reach the live project without being signed in.
  This probably happened in earlier runs too. Since card F1 the automated tests, the manual steps in
  `docs/TESTING.md`, the seed script and emulator builds all use `demo-unistay`. **Emulators that were started under
  the real ID must be restarted** with `--project demo-unistay` before an emulator build can work with them.

- On 2026-11-30, while card F1 was checked, a temporary test page (not part of the apps, since deleted) did not turn
  off the saved sign-in session as the apps' emulator builds do. After a reload the Firebase web SDK sent a sign-in
  request to Google's live Auth service with the placeholder API key and the project `demo-unistay`, and probably one
  to restore the saved emulator session. Google refused it (`api-key-not-valid`). It carried a made-up
  `@example.test` address and test password. Your project and its key were not used.

## Security audits

Neither audit had a sandbox, so neither marks anything "confirmed": every lead is "needs validation". Each report
describes the code **before** its own fixes. The second audit's fixes had a focused review in the third round (below),
not a new full audit.

### First audit (original app)

`C:\Users\seifb\security-audit-skill\unistay\run-1\REPORT.md`: 13 leads, 1 rejected. Fixed after it: another
landlord's photos removed by an admin delete, a forged report pointing the admin at the wrong listing, bad
timestamps breaking screens, reuse of a deleted listing id, favorite counter replay, chat with a false name or an
unrelated listing, booking date moved while accepting, forged review scores, free-text notifications, and
unverified email. The second audit found five remaining leads in narrower form; they are covered below.

### Second audit (server features)

`C:\Users\seifb\security-audit-skill\unistay\run-2\REPORT.md`: 16 leads, all fixed.

| Lead | Problem | Fix |
|---|---|---|
| 1 | Push kept arriving after a session ended | Token deleted when the session ends; server drops records of disabled, deleted or revoked sign-ins |
| 2 | Unlimited booking edits notified the other side | Edits need a verified email and no block (cancel stays allowed); 10 an hour |
| 3 | A message preview could remove push registrations | Cut by whole characters; devices removed only on clear errors |
| 4 | A repeated server event was processed twice | Each event recorded once; decisions stored |
| 5 | Push registration on someone else's address | Only verified accounts register a device |
| 6 | Offline logout could leave the user signed in | Waits at most 3 seconds, then signs out |
| 7 | A recreated account could review again | Marker keyed by a hash of the email |
| 8 | Backdated reviews left the admin list | Dates over an hour old refused; admin "Load more" |
| 9 | A landlord could take the nearest list | Distance checked against pin and campus; 2 places per landlord |
| 10 | Rescheduling bypassed date checks | Past dates refused |
| 11 | A listing could hide from the admin | Unfiltered admin list; rooms 1 to 50 |
| 12 | Sender chose the text in booking notices | Real title, profile name and offered times required |
| 13 | A push read unlimited device records | Only the newest 20 |
| 14 | Messages and bookings piled up | Paged lists, blocking, admin delete |
| 15 | Listing fields had no size limits | Allowed fields only, each limited |
| 16 | Over-limit writes could survive a failure | Rate-limited triggers retried until they succeed |

### Focused review of the third round

Three independent reviewers read the code of the second and third rounds (rules, functions, app). They found one
serious problem (an email-change link could verify someone else's address on the new page) and about thirty smaller
ones. They were fixed and tested. **Those fixes were not reviewed again**, no reviewer ran code, and no new full audit
was run.

Reported and left as they are:

- After an admin deletes a message, a sender who reuses its id cannot be reported by the same person again.
- Rate-limit time windows use processing time, so a backlog after an outage could count against a user.
- `receiverName` and `propertyTitle` on messages, and a listing's landlord contact fields, are free text.
- Unverified accounts can each add one listing view. A landlord can date a new listing so it sorts last in the
  admin list.

### Limits of the protections

- Rate limits and the 50-listing cap act just **after** a write: the extra document is removed and, for most limits,
  the account is blocked for an hour (report and welcome limits do not block). Per account: 30 messages a minute and
  500 a day, 10 bookings and 10 booking edits an hour, 10 reports and 10 reviews a day, 20 new listings a day. A new
  account starts fresh, also after being blocked. App Check is the practical protection and does nothing until
  registered and enforced.
- A listing allows at most 3 nearby places. The largest allowed listing is close to the rules engine's work limit, so
  new listing checks must stay small.
- Conversation records follow their messages by a few seconds. Until then a conversation just started is not in the
  list, and an older one shows its earlier preview; a message waiting to be sent (offline, say) shows in the open
  conversation but not in the list. A row's unread mark clears at once on the device that read the messages.
  - Every write to a message runs `onMessageWritten`, so marking many messages read runs it once for each. Runs that
    change nothing write nothing.
  - The title is the one the newest message was sent with: renaming a listing shows after the next message.
  - A message removed by the rate limit, or because it opened a conversation about a hidden listing, may show in the
    receiver's list for a few seconds.
  - A conversation opened from a notification does not know that its listing is gone: sending there is refused with
    the general message.
- Account deletion is done by the server after the app deletes the login. Until `onAccountDeleted` has run (it is
  retried for days if it fails), the person's records are still there; set the alert of release step 10.5.
- A refused write is explained from what the account can read about itself. A report over the daily limit and a write
  removed by a limit after the fact are not refused at the time, so nothing explains them.
- What this device keeps after a session ends: the language and dark mode choices (also the language last taken from
  a profile), pictures the browser or the image library cached, and photos picked for upload that the phone's image
  picker copied into the app's cache (identity documents among them). If clearing the Firestore cache fails, it is
  tried again at the next sign-in or start; a cache left by a version of the app from before this release is cleared
  at the next sign-out, or at the first start if nobody is signed in. On the web, a sign-in that is refused at once
  (the wrong app for its role, a cancelled Google sign-up) does not restart the page, so that the reason stays; that
  account's own profile stays in memory until the page is closed.
- What account deletion keeps: ratings, review and message text (also the preview on a conversation record, whose
  copy of the name is blanked), booking history, a hashed email that prevents a
  second review, message and review reports (with the account ids and the copied text), request reports (with the account ids; a
  deleted student's copied notes are blanked), the role and rate-limit
  records, and the deletion record. Bulk deletion with the Admin SDK `deleteUsers()` does not run the cleanup.
- Review reports: any verified account that is not blocked may report another's review. The apps offer it on the
  student's reviews screen and, for an owner, under the reviews on a listing's own analytics page. A report is
  removed with its review or listing, so the admin's resolved list holds only dismissed ones; the activity log
  keeps the deletions.
- The admin Reports screen shows every open report, 50 at a time with "Load more", and only the newest 100 closed
  ones of each kind.
- Hidden listings: while a landlord is suspended, or their verification is `revoked` or `expired`, the functions set
  `hidden` on their listings, and lifting the cause clears it. Never having been verified hides nothing. This follows
  the change by a few seconds; until then the listing is shown and takes requests.
  - The rules refuse a new visit or move-in request for a hidden listing, and let no client write `hidden`. The
    functions cancel a student's reschedule and reject a landlord's accept, and tell both. A reschedule of an
    **accepted** request cancels it too, so the updated apps do not send one.
  - An accept is judged when its function runs: one made just before the listing was hidden, and handled after, is
    rejected.
  - Hiding is not secrecy. Signed-in users can still read the listing document, its reviews, and (with a stay) its
    phone number; the apps leave it out of browsing. Apps from before this release still show it.
  - Existing conversations stay. A new one (a student with no earlier contact with that landlord) is removed by
    `onMessageCreated` a few seconds after it is written, and the student is told; the rules cannot refuse it (a
    message create has no document lookup to spare), and the landlord may glimpse it meanwhile. A first message sent
    just before the listing was hidden, and handled after, is removed too. A student who has contacted that landlord
    before, about any listing, is not stopped. "Contact" means the `contacts` record, so run `backfill-stays.js`
    (release step 10.7) soon after deploying: until then an older conversation without a record counts as new.
  - Pending requests made before stay pending. Lists already on a student's screen follow at their next load. A
    landlord with very many hidden listings can leave the featured list shorter.
- Approvals that end: a student's approval ends at the start of the next 1 October (Cairo) that is at least 60 days
  after it; a landlord's does not end. The rules refuse a lapsed approval at once, and the apps show it as expired.
  The daily job (03:00 Cairo) marks it `expired` and writes the notice, so until then the student's card still says
  verified and new documents cannot be sent. An `expired` landlord's listings are hidden, but sending new documents
  makes the record `pending`, which hides nothing. That needs an end on a landlord, which the apps never write.
- Identity documents: the same job deletes them once a decision is 30 days old. It deletes the files in
  `verification_docs/{uid}/` created before the decision and takes them off the record. It never touches a `pending`
  record's files or a file uploaded since the decision.
  - Files that no decision will cover (never sent, or uploaded since the last decision) are deleted by the same job
    30 days after they were uploaded, unless a `pending` record names them.
  - `onPhotoUploaded` limits each account to 20 identity files an hour, 60 a day and 40 files or 200 MiB in its
    folder, and deletes the excess, except a file a `pending` record names.
  - The job reads Storage account by account and page by page: at most 30 s on one account, and each of its two
    file jobs stops after a set time. What is left is found again the next day (the log says when time ran out).
  - The decision time is `reviewedAt`, which the administrator's device writes, taken as no later than the server's
    time of that write. A device clock that runs **behind** can make a file sent shortly before the decision count
    as newer than it, so that it stays.
  - A new decision (a revocation after an approval, say) starts the 30 days again for what is still stored. An
    expiry does not.
  - A submission that names a file older than the last decision, sent while that file is being removed, finds it
    gone. The apps upload new files.
  - Cloud Storage may keep deleted files longer (soft delete, or object versioning): see step 8 of [RELEASE.md](RELEASE.md).
- Reused phone numbers and documents: the admin app warns on a verification card and on an account's page when
  another account has the same phone number or sent the same file. The warning blocks nothing.
  - The functions keep fingerprints in `identityKeys` (no client reads them) and the warnings in `verificationFlags`
    (administrators only; the account does not see its own). A fingerprint is a SHA-256 of the normalised phone
    number, or the MD5 Storage keeps of a file. No number or file is stored in it, but a phone number's hash can be
    found again by trying numbers, so treat both collections as personal data.
  - **A document's fingerprint outlives the file**: it is kept after the 30 days, so that a file sent again is still
    noticed, until the account is deleted. The privacy text says so (to be checked with the privacy policy).
  - A phone fingerprint is held by an account with a verification record, for the number its profile gives now. The
    number is whatever the account typed (there is no SMS check), so someone can type another person's number and
    put a warning on both. `010...`, `+20 10...`, `0020 10...` and Arabic digits are one number; other countries'
    numbers match when written with their country code.
  - A file is the same only if its bytes are. A new photo of the same paper, or a picture edited or saved again, is
    not noticed. Files that were uploaded and never named in a submission are not recorded, and neither are those of
    a submission replaced before the function handled it (that takes a decision and a new submission in between).
  - A warning names 20 accounts at most, those that came to the number or file first, and says when there are more.
    One run of a trigger rechecks 100 accounts at most; when more name an account that no longer shares anything
    with them, the trigger fails on purpose and its retries carry on (the log shows these errors). A deletion finishes
    in one run. Writing the same number another way does nothing. After many accounts leave, a "there are more" mark
    can outlast the extra accounts until the warning is next rechecked.
  - The admin verification list listens to one warning record for each card it shows.
  - Warnings follow a change by a few seconds.
- The second audit report's remaining hardening notes that are accepted for now: per-account limits only, search
  keywords chosen by the landlord, image links chosen by users, App Check errors ignored by the app.

## Before you deploy

Your steps, in order and each with its check, are in [RELEASE.md](RELEASE.md): the project and platform setup,
signing, hosting, email links, App Check, push keys, Storage CORS, the reviews, the deploy order with its backfill
scripts, and the switches. What follows is why the parts go out together.

### What must be deployed together

None of this works half deployed: the apps, rules and functions expect each other's writes.

- **Rules:** `firestore.rules` and `storage.rules`, after the indexes and TTL setting of `firestore.indexes.json`.
- **Functions added since commit `e08ebe0`:** `onBookingDeleted`, `onBlockCreated`, `onProfileWritten` (named
  `onProfileRenamed`, `onStudentProfileWritten` and `onProfilePhoneWritten` below, which it replaces: see "Running
  costs"), `onVerificationWritten`, `onListingUpdated`, `onListingViewed`, `onListingSaved`,
  `onListingDeleted`, `onMessageReportCreated`, `onAccountDeleted`, `onPhotoUploaded`, `assistantChat`.
  `onListingUpdated` removes the featured and inspected marks when an owner changes a listing's title or place, so
  without it a mark survives a rewrite.
- **Reliability and safety (F1):** new indexes (`status`, `submittedAt`, both orders) on `verifications`: the admin
  Verifications page fails without them. `onAccountDeleted`, `onMessageCreated` and every function that sends a notice
  change. **Deploy the functions before, or with, the new apps:** a new app only deletes the login, so with the old
  function the other party of a cancelled request is not told, and a profile without a role record gets none. Old apps
  keep working with the new functions. New search sentences are read the same way by `assistantChat` and the apps.
  Web push clicks need the new `firebase-messaging-sw.js` and `index.html` hosted with each web app.
- **Review reports:** new functions `onReviewReportCreated` (the report limit) and `onReviewDeleted` (removes a
  review's reports), and `onListingDeleted` changes with them. New indexes (`status`, `createdAt`) on `reports` and
  `reviewReports`: the admin Reports screen fails without them. The rules, these functions and the new apps go out
  together: without the rules a report is refused, and without `onReviewDeleted` reports stay behind their removed
  reviews.
- **Hidden listings:** new function `onSuspensionWritten`; `onVerificationWritten`, `onListingCreated`,
  `onBookingUpdated` and `assistantChat` change with it. No new index. The rules, these functions and the new apps
  go out together: without the functions nothing is hidden, without the rules a hidden listing still takes requests,
  and old apps keep showing it. Then run `backfill-visibility.js` (release step 10.7) for the accounts already suspended or
  revoked.
- **Expiry and document retention:** new scheduled function `dailyVerificationUpkeep` (it needs the Cloud Scheduler
  API, which the deploy offers to enable); `onVerificationWritten`, `onSuspensionWritten` and `onListingCreated` now
  hide for `expired` too. No new index. The rules, functions and new apps go out together: without the rules a
  lapsed approval still passes and an administrator cannot save an end; an older admin app gives approvals no end;
  older student and landlord apps show `expired` as "Not submitted". **Its first run deletes, for good, every
  identity document of a decision more than 30 days old.** Download anything you still need before deploying. Then
  run `backfill-visibility.js` (release step 10.7) to give existing approved students an end.
- **Reused phone numbers and documents:** new function `onProfilePhoneWritten`; `onVerificationWritten`,
  `onPhotoUploaded` and `onAccountDeleted` change with it. No new index (the single-field array indexes it uses are
  automatic). Deploy the rules, these functions and the new admin app together: without the rules the dashboard
  cannot read the warnings, and without the functions none are written. Then run `backfill-visibility.js` (release step 10.7)
  for the existing records. The daily job also fingerprints a document before deleting it.
- **Conversations (F2):** new function `onMessageWritten`; `onProfileRenamed`, `onAccountDeleted` and
  `onListingDeleted` change with it. New indexes on `conversations` (`participants`, `updatedAt` newest first) and on
  `messages` (`threadId`, `createdAt` newest first): without the second, `onMessageWritten` and the script fail.
  Deploy the indexes, then the rules and functions, then run `backfill-conversations.js`, and **release the new student
  and landlord apps only after it** (release step 10.4): their list shows nothing without the records, and without the rules it
  cannot be read. Old apps keep working, since they read the messages.
- **Search and recommendations (F3):** `assistantChat` changes (it reads walking times, reads each listing's position
  and says which campus a distance is from). No new function, index or backfill. Deploy it with or before the new
  apps: until then the chat bot ignores a walking time. An older app shows a distance from the campus asked about as
  if it were the listing's own. Searches and the "nearest" list measured from a campus read listings by `lat`, so
  keep the automatic single-field index on it; they also use the existing `university` + `distanceKm` and
  `university` + `monthlyRent` indexes.
- **Chat bot in production:** `assistantChat` runs in `us-central1`, the apps' default region, and works only once
  the functions are deployed (Blaze plan). Each running instance keeps the listings it searches for 10 minutes
  (`lib/assistant-listings.js`), so a change can take that long to reach its answers, and it searches at most 2000
  listings: past that it logs a warning and needs a search that filters in the database. The first answer after a
  quiet spell is slower (the apps wait 20 seconds). It runs on at most 2 instances and answers each account 100
  messages a day. App Check is not enforced on this function unless switched on (release step 6).
- **Running costs (F13):** `onProfileRenamed`, `onStudentProfileWritten` and `onProfilePhoneWritten` are replaced by
  one `onProfileWritten`. **The deploy asks to delete the three old functions: accept.** Until it has finished, both
  may run, which is harmless (each follows the records as they are). New indexes: `bookings` (`studentId`,
  `createdAt` newest first), `reviews` (`propertyId`, `createdAt` newest first) and `verifications` (`status`,
  `expiresAt`), and the expiry (TTL) setting on `notifications.expireAt`. Without the first two a student's requests
  and a listing's reviews fail to load; without the third the daily job cannot expire approvals. **Deploy and build
  the indexes first.** The new rules refuse a query without a limit and a profile with an unknown or oversized field,
  so older apps are refused their own bookings list, a listing's reviews and some lists: release the new apps with the
  rules. Reply-time waits are now kept in one document, `replyTimes/{id}/samples/recent`. Every function now runs on at
  most 5 instances (the daily job 1, the chat bot 2).
- **Learning recommendations (F8):** `onBookingCreated` changes: it also raises the listing's `requestsCount`, a
  new field that no client can write, once for each student. Who was counted is kept in `listingRequesters` (no
  client access, a new rules block; no index change), removed with the listing or the account by `onListingDeleted`
  and `onAccountDeleted`. Deploy the rules and functions, then run `backfill-request-counts.js` (release step 10.7):
  it counts distinct students, leaves out requests the system cancelled, and records who it counted. An older app
  ignores the field.
- **Trust and tools (F5):** new function `onBookingReportCreated` (the report limit); `onVerificationWritten` (it
  now also follows a changed end), `onSuspensionWritten`, `onListingCreated`, `onMessageWritten`,
  `onBookingUpdated` and `onAccountDeleted` change. New index on `bookingReports` (`status`, `createdAt` newest
  first): without it the admin Reports screen's request tab fails. The price guide uses equality filters only. The
  indexes, rules, functions and new apps go out together: without the rules a request cannot be reported, no reply
  time can be read, and the new admin overview fails. Then run `backfill-visibility.js` (release step 10.7), which
  puts the badge on the listings of landlords approved before. Older apps ignore the new fields.
- **Review fixes:** `onPhotoUploaded` (identity upload limits), `dailyVerificationUpkeep` (**its first run also
  deletes, for good, every identity file older than 30 days that no pending record names** and no recent decision
  covers), `onMessageWritten`, `onBookingUpdated`, `onProfilePhoneWritten`, `onVerificationWritten`, the student card
  triggers (a lapsed approval is no longer verified) and `assistantChat` (it reads the caller's university, to measure
  a "nearest" without a university from it) change. The Android notification icons ship with the next app builds.
- **Six-digit email code (F11):** new callables `sendEmailCode` and `confirmEmailCode`; `onAccountDeleted` and
  `dailyVerificationUpkeep` (it now also removes ended codes and old send limits) change. New rules blocks that
  refuse every client on `emailCodes` and `emailCodeLimits`; no index and no backfill. `sendEmailCode` binds the
  secret `GMAIL_APP_PASSWORD`, which **must exist before the functions are deployed** (set it to `unset` to deploy
  without codes), and reads `GMAIL_USER` from `functions/.env.<project-id>` (release step 5). Deploy the rules and
  functions with or before the new apps. A new app against old functions, or with no sender set up, falls back to the
  emailed link; older apps ignore the functions and keep sending the link.
  How it works: `functions/lib/email-code.js` keeps a salted hash of one code per account (10 minutes, 5 wrong
  tries), sends at most one a minute, 5 an hour and 10 a day per account and per address, and 450 a day for the
  project (`EMAIL_DAILY_CAP`); `lib/smtp.js` sends through Gmail. Only the Functions emulator running a `demo-`
  project sends nothing and answers with the code, which the apps show in emulator builds only.
- **Earlier functions, several changed:** `onMessageCreated`, `onBookingCreated`, `onBookingUpdated`,
  `onProfileCreated`, `onListingCreated`, `onReportCreated`, `onReviewCreated`.
- **Apps:** new builds of all three, the admin dashboard included.
- **Scripts, once:** `backfill-conversations.js` before the apps are released (release step 10.4); afterwards (release step 10.7)
  `backfill-roles.js`, `backfill-reviewers.js`, `backfill-contacts.js`,
  `backfill-stays.js`, `backfill-student-cards.js`, `backfill-visibility.js`, `backfill-keywords.js`,
  `check-listings.js`, `backfill-request-counts.js`.

The order of the commands is step 10 of [RELEASE.md](RELEASE.md). The 59 composite indexes in
`firestore.indexes.json` are untested, because the emulator does not require indexes. The committed version of that
file (`e08ebe0`) used `ASC`/`DESC`, which the Firebase tool rejects; the uncommitted version corrects it.

### What existing users will notice

- Old app versions are refused, including when posting reviews, and cannot register for push. Existing device
  records are removed at the first push and return when the updated app starts.
- A phone clock more than an hour slow cannot post reviews or report messages; more than a day slow cannot send
  messages; more than an hour fast cannot block someone.
- Chats about deleted listings cannot continue, and old favorites can leave a counter one too high.
- A landlord's phone number appears to a student only after an accepted visit or stay. A landlord can message only a
  student who has messaged them or sent a request; the first reply may need a few seconds.
- Such a landlord can open the student's profile from a request or a conversation: name, picture, university, member
  since and whether the account is verified. Nothing else of the profile is shared.
- Booking, messaging, reviewing, reporting and publishing need a verified email.

## Known small issues

- Email codes: **no real email has been sent**; the mail client was tested against a fake server only, and not
  against Gmail. That marking an address verified keeps the person signed in was seen on the emulator only. Pasting
  was tested as the platforms deliver it to Flutter, not on a real phone or browser; a browser may ask permission
  for the Paste button, and its right-click menu has not been seen.
- Email codes are not protected by App Check. Someone who registers another person's address can have it sent up to
  10 codes a day, and has 50 guesses a day at them (1 chance in 20,000). Many made-up accounts can use up the day's
  450 emails; everyone then gets the link instead.
- A blocked sender is told the message was not sent, without saying why.
- Blocking does not stop the same person using a new account.
- Share adds a link only when `SHARE_BASE_URL` is set; the link opens the web app, not an installed phone app.
- "Smart Recommendations" are scoring rules on the device. With learning on (the default, switched off or reset
  under "Why these?"), each factor's weight moves between half and twice its starting value from what the student
  opens, saves, requests, passes over and rejects; popularity becomes the listing's save and request rates, and a
  place is kept for a listing under 14 days old. The step size and thresholds are untested on real students
  (`recommendation_learning.dart`, `recommendation_engine.dart`).
- What was learned, and the learning switch, are kept on the device only and are forgotten at sign out: the switch
  is on again afterwards.
- A listing's `requestsCount` can be read by any signed-in user, like its views and favourites. It counts students,
  and is not lowered when a request is cancelled or erased; a student who deletes the account and asks again with a
  new one counts again.
- Walking times on cards and in search are estimates from the straight-line distance (4.8 km/h over a way 1.3
  times as long, `geo.dart` and `functions/lib/campus.js`), not routes: a river, a ring road or a missing crossing
  is not seen. The route drawn on a map has its own length along the streets, so the two can differ.
- The line on the map and on a listing's page follows the streets: the `walkingRoute` function asks
  routing.openstreetmap.de once per listing and university and keeps the answer in `routeCache` (see "Walking
  routes" in [RELEASE.md](RELEASE.md), **including its usage limits**). Without a route the straight line is drawn
  and said to be one. The campus end is the approximate position in `catalog.dart`, which should be confirmed. Not
  seen on a phone.
- Contact: chat is always offered; email (the `landlordEmail` function, read from Firebase Auth) and phone call open
  with a stay, as the phone number did before. Both new functions must be deployed. Landlords have no setting to
  hide their email from students they accepted; the privacy text says it is shown. Email is student to landlord only.
- The recommendation deck's Undo, "Not interested" and Redo buttons and its counter lie over the lower edge of the
  front card's photo (the owner asked for the cards only, with nothing under them).
- A search measured from a chosen campus reads the listings around it and orders them on the device, outwards from
  the campus's latitude. Nearest first without a distance limit reads 40 per query at first (`nearestPageSize`), then
  more only where needed; within a distance it reads 500 per query at a time (`aroundReadCap`). A circle with more is
  read on, and a page may then be short or empty with "Load more". A listing without a map pin counts only for its own
  campus. Revisit the cost before one band of latitude holds thousands of listings.
- Cost savings with a visible side (F13):
  - The home screen shows the listings it loaded for up to 30 minutes, also after the app was closed; a new, changed
    or newly hidden listing appears or goes at pull to refresh or when that time is over (opening one shows it as it
    is now). It reads fewer candidates while at least 10 listings suit the student, so the pool recommendations draw
    from is smaller.
  - The price guide and the chat bot's listings are remembered (the app's run; ten minutes), so they can be that old.
  - The badge on the inbox counts unread entries among those loaded (30, more after "Load more"). Inbox entries
    written before F13 have no `expireAt` and are never deleted.
  - A listing's reviews load 30 at a time; beyond that the star bars are server counts and the category averages say
    they cover the newest ones. A student's requests load 50 at a time.
  - The rules cap what one query may ask for (`atMost`, `QueryCaps`): 2000 for requests, messages, conversations and
    reviews, 1000 for the inbox. "Load more" stops there.
  - A landlord's analytics still read every request and review of their listings, so that totals stay exact.
  - Listing photos are decoded at about the size shown only where the size is known, and phones keep no copy of them
    between runs (the cache headers help browsers).
  - The daily job looks at a settled verification record again only for 14 days after its documents fell due, and
    once on the first of each month.
- "Not interested" is kept on the device only and is forgotten at sign out, like everything else of an account.
- A Google account created from the sign-in screen is asked for its budget in the terms dialog; every student can
  also skip it and set it in Edit Profile.
- Mobile emulator work is limited to Android debug builds of the combined app (`docs/TESTING.md`). A release or
  profile Android build with `USE_EMULATORS=true` stops at a "cannot start" screen while `google-services.json` names
  the real project; iOS and the landlord app have no mobile Firebase configuration. An Android debug build without
  `USE_EMULATORS` uses the live project, and starts Firebase only when the app's own code runs, so a push that
  arrives while such a build is closed may not be handled.
- Search sentences: "and" does not carry a negation on ("without parking and wifi" still asks for Wi-Fi), and a
  sentence that only rules things out shows everything, since there is no "exclude" filter.

## Ideas, not implemented

| Idea | Benefit to you |
|---|---|
| Block-user action in the admin dashboard | Act on abuse without opening the Firebase console |
| Report a booking request to the admin | Handle abusive requests without looking up IDs in the console |
