# UniStay testing plan

## What can go wrong, and where it is caught

| Layer | Risk | How it is tested | Command (from `unistay/`) |
|---|---|---|---|
| 1. Static analysis | type errors, dead code, deprecated APIs | `flutter analyze` on every package and app | `flutter analyze packages apps` |
| 2. Domain logic | wrong search/filter results, wrong recommendations, crashes on bad documents, wrong rating maths | pure Dart unit tests | `cd packages/unistay_domain; dart test` |
| 3. Use cases and session | double bookings, past dates, favourites out of sync, stuck loading screen, wrong-role access | unit tests with in-memory fake repositories | `cd packages/unistay_core; flutter test` |
| 4. Screens | form validation, fake or missing data, admin gate | widget tests with fake services | `flutter test` in `packages/unistay_shared_features` and each app |
| 5. Security rules | one user reading or changing another user's data | emulator tests, one allowed and one abuse case per rule | `cd rules-tests; npm install; npm test` |
| 6. Cloud Functions | wrong rate limits, booking checks or notifications | node unit tests, then emulator integration tests | `cd functions; npm install; npm test` and `cd rules-tests; npm run test:functions` |
| 7. Builds | a build that does not compile | web builds of the three apps; Android debug and unsigned iOS debug builds of the two mobile apps (in CI) | `flutter build web` in each app folder; see `.github/workflows/ci.yml` for the others |
| 8. End to end | flows that only break against a real backend | apps run against local emulators, never the live project | see below |

`.github/workflows/ci.yml` runs layers 1–7 on every push and pull request. It first ran on GitHub in December 2026 (the
repository had no remote before).

## Security rule guarantees (layer 5)

- A user reads only their own profile; nobody can change their role.
- Only landlords publish listings; counters, rating and "featured" cannot be edited by the owner.
- A rating changes only together with that student's single review.
- A student cannot accept their own booking; a landlord cannot create bookings for a student.
- Chat messages are visible to the two participants only, and so is a conversation's record, which no client writes.
- No client can write a notification; Cloud Functions do.
- Booking, messaging, reviewing and publishing need a verified email; the Verified Student flag cannot be forged.
- A phone number cannot be read without a stay, a landlord cannot message a student who never made contact, no
  client writes a contact, and a message or booking cannot carry a made-up title, name, photo, rent or phone.
- A student's card is read by the student, admins and a landlord they have contacted, never through a block either
  way; nobody lists the cards and no client writes one.
- Reports are write-once for users and readable by admins only.
- Admin rights come from `admins/{uid}`, which no client can write.
- Photo uploads are images (no SVG), under 8 MB, in the landlord's own folder, from a landlord who is not blocked.
- Only the receiver of a message can report it; only an admin reads reports or deletes messages.
- Nobody can report their own review, and a review report must copy the stored review.
- No client, owners and admins included, can hide or show a listing, and a hidden one takes no booking or visit
  request. Its owner can still edit it.
- A deleted account cannot recreate its profile.

## Manual end-to-end checklist (layer 8)

Start the emulators (needs Java 21+, Node, and `npm install` in `functions` and `rules-tests`), then run an app
against them. Everything local uses the project id `demo-unistay`: the Firebase tool and SDKs never reach a real
project under a `demo-` id, and an emulator build (`USE_EMULATORS=true`) names that project and no other. Emulators
started under another id must be restarted: the apps, the functions and the seed script would not see each other's
data. Emulator test accounts are `landlord@example.test`, `student@cu.edu.eg` (a university address, for
the Verified Student badge) and `admin@example.test` (emulator only; the password is whatever you type at sign-up).

Signing up shows the six-digit code screen. With the Functions emulator running no email is sent: the screen shows
the code in a box marked **Test mode only** (in `USE_EMULATORS` builds, against a `demo-` project, and nowhere
else). To verify an account's email by link instead ("Send me a link instead"), open this address and follow the
`oobLink` it lists for that account:
<http://127.0.0.1:9099/emulator/v1/projects/demo-unistay/oobCodes>

The admin account also needs a verified email and an `admins/{uid}` document in the emulator Firestore. With the
account's UID in place of `ADMIN_UID`:

```powershell
Invoke-RestMethod -Method Patch -Uri "http://127.0.0.1:8080/v1/projects/demo-unistay/databases/(default)/documents/admins/ADMIN_UID" -Headers @{ Authorization = "Bearer owner" } -ContentType "application/json" -Body '{"fields":{}}'
```

The emulators keep running, so start the app from a second terminal. Both terminals begin in `unistay/`.

```powershell
cd rules-tests
```

```powershell
npx firebase emulators:start --config ../firebase.json --project demo-unistay --only auth,firestore,storage,functions
```

```powershell
cd apps/student_mobile
```

```powershell
flutter run -d chrome --dart-define=USE_EMULATORS=true
```

Run emulator builds on the web, or the combined app on an Android phone (see "On an Android phone" below). Other
mobile builds do not work with the emulators: a release or profile Android build is configured from
`google-services.json` before Dart starts and stops at a "cannot start" screen, and iOS and the landlord app have no
mobile Firebase configuration here.

For demo data, from a third terminal in `functions/` (the script refuses any project that is not `demo-`):

```powershell
$env:FIRESTORE_EMULATOR_HOST="127.0.0.1:8080"; $env:FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:9099"; $env:FIREBASE_STORAGE_EMULATOR_HOST="127.0.0.1:9199"; node scripts/seed-demo.js
```

1. Sign up as a landlord. Confirm publishing is refused, verify the email, then publish a listing with two photos
   and a map location, and load the sample listings.
2. Sign up as a student and verify: search by keyword, filter, open the map, save, compare, open details.
3. Book a visit; confirm a past date and a second request for the same listing are refused.
4. Sign in as the landlord: accept the request, reply in chat, and open the student's profile from the request card
   and from the chat header (no email, phone, budget or preferences on it).
5. As the student: see the server notification, write one review, confirm a second one is blocked, report a listing.
6. Create `admins/<uid>` in the emulator, open the admin app: resolve the report, feature a listing, delete a review.
7. Switch to Arabic and dark mode; check layout on a narrow window and on a wide one (a rail replaces the bottom
   bar), and with the system's text size at its largest.
8. Delete the student account; confirm its bookings are cancelled and its name is gone from reviews and chats.
10. Report a received chat message (long press, then Report message), then delete it from the admin app.
11. Open a verification link as `http://localhost:<port>/?mode=verifyEmail&oobCode=<code>`: a wrong password must
    verify nothing.
9. With more than 20 listings, confirm "Load more" in search and in the admin listings page.
12. As a student and as a landlord, send documents from Profile → Verification. In the admin app, open them, ask
    one account to resubmit and approve the other. Turn **Require verification** on: the account without an
    approval sees a banner and cannot publish, book, message or review. Turn it off again.
13. As a student, report another student's review; as the landlord, report one from the listing's analytics page.
    In the admin app, dismiss one report, delete the review of the other, and check the listing's rating.
14. Save a landlord's listing as a student, then suspend that landlord in the admin app (Functions emulator running).
    The listing leaves home, search and the map, shows "Not available right now" under Saved and on its page, and
    the landlord sees why it is hidden. Restore the account and check that it returns. Repeat by revoking their
    verification.
15. Approve a student and check the end date on the card, on the account's detail page and on the student's
    Verification screen. The Functions emulator does not run scheduled functions, so to see expiry and deletion run
    the daily job by hand from `functions/`, with the emulator variables of the seed script set and the clock moved
    ahead (here 400 days). It changes every record in the emulator that would be due by then:
    `node -e "const a=require('firebase-admin/app');a.initializeApp({projectId:'demo-unistay'});require('./lib/verification').dailyUpkeep(require('firebase-admin/firestore').getFirestore(),require('firebase-admin/storage').getStorage().bucket('demo-unistay.appspot.com'),Date.now()+400*864e5).then(console.log)"`
    The student gets a notice, sees "Expired" and can send documents again, and the documents they sent through the
    app are gone, which both screens say. The seeded records keep their placeholder files: the seed uploads them after
    the past dates it gives its decisions, and only older files are deleted. `student4@asu.edu.eg` and
    `student5@msa.edu.eg` show deleted documents without running anything.
16. With the seeded data, open Verifications in the admin app: Youssef Ali and Mariam Khaled (filter "Resubmit")
    show "Same phone as another account", and Nour Adel shows "Same document as another account", which Tarek Samir
    shows too. Open a warning and then the account it lists. With the Functions emulator running, give one student
    another phone number in the app: the phone warning leaves both. Send the same photo from two accounts: both are
    warned. Delete one of them: the other's warning goes.
17. With the Functions emulator running: suspend a landlord, then write to one of their listings as a student who never
    contacted them (from a chat opened before it was hidden). The message disappears and the student gets a "Message
    not sent" notice; a student who had written before can go on.
18. Sign out: the page starts afresh on the welcome screen, and signing in again works. Do the same after deleting an
    account. While suspended, or after more than ten booking requests in an hour, the refused action says which. Tap
    "Resend email" and watch the countdown.
19. Open `http://localhost:<port>/#/open?kind=booking&uid=<your uid>&id=<a booking id>` (what a tapped web
    notification opens): signed out it opens after sign-in; with another account's uid it opens nothing.
20. With the Functions emulator running (without it the conversation list stays as seeded): send a message and check
    that both lists show it, with the unread mark on the receiver's side until the conversation is opened; rename one
    account and check the other's list; delete the newest message from the admin app. With the seeded data, Mariam
    Khaled and Nour Adel have a conversation about a removed listing, which takes no new message.

21. Email code, with the Functions emulator running. Sign up (or sign in with the seeded `student3@gmail.com` and
    tap **Enter a code** on the banner). Copy the test code, type three wrong digits, then paste (long press, the
    **Paste code** button, and Ctrl+V on the web): all six boxes fill from the first. Paste only the last three digits
    after typing three. Paste `Your code is 123 456`. Use backspace, tap a box to correct it, enter a wrong code five
    times, wait out the countdown and resend. Check "Send me a link instead", "Do this later", the check mark on
    success, Arabic (boxes still left to right), dark mode, the largest text size and reduced motion. On a phone,
    also check the keyboard's clipboard suggestion and that the number keyboard opens.
22. My Room (Functions emulator running): sign in as `student4@asu.edu.eg`, who has moved in at Bright Future
    Hostel: the third tab is the home, and Saved opens from Profile. Choose a status and tap the floor. Sign in as
    `student5@msa.edu.eg`, at the same listing: the first student is there with that status. Other students still see
    Saved.
23. Shared fridge: open it from the **Shared fridge** card or by tapping the drawn fridge. Put one item in for
    everyone and one of your own, tap a drawing, share and unshare yours, and take one out. As the roommate: tap the
    shared one and mark it **Used up** (it asks first); your roommate's own item shows a lock. Check Arabic, dark
    mode and the keyboard over the sheet.
24. Fridge alarm (needs at least three at one listing to name a suspect): press **Someone took my food!**, choose what
    is missing and sound it. The red alarm shows, and a roommate gets a notification and the alarm. Each roommate
    picks a suspect, presses **I don't know** or **It was me**. Check a confession, a result with two votes for one
    person, a tie, **Found it, call it off**, a second alarm within the hour (refused), and on a phone the vibration.
25. Task board: open it from the **Task board** card or by tapping the board in the picture. Pin a task from a
    suggestion with how heavy it is; take it, mark it done; as the roommates answer yes or no and watch the points and
    the notices. Check a refusal (it returns to whoever took it), giving a task up, removing one you pinned, the
    40-point daily limit and Arabic.

### On an Android phone

A **debug** build of `apps/student_mobile` (the combined student and landlord app) works against the emulators on a
phone connected by USB. Its debug manifest removes `FirebaseInitProvider`, so Dart starts Firebase with the
`demo-unistay` options and `google-services.json` is not used to start it, and its network security config allows
plain HTTP to `localhost` only. `adb reverse` makes the phone's `localhost` ports reach the computer. Release and
profile builds are not changed.

You need the Android SDK (its `platform-tools` hold `adb`) and a phone with USB debugging turned on. The first build
downloads Gradle and the Android libraries. Start the emulators and, if wanted, load the demo data as above. Then,
from `unistay/`, check that the phone is listed:

```powershell
adb devices
```

Forward the four emulator ports:

```powershell
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8080 tcp:8080
adb reverse tcp:9199 tcp:9199
adb reverse tcp:5101 tcp:5101
```

Run the app (`flutter devices` lists the device ids):

```powershell
cd apps/student_mobile
```

```powershell
flutter run -d <device-id> --dart-define=USE_EMULATORS=true
```

Or build an APK and install it:

```powershell
flutter build apk --debug --dart-define=USE_EMULATORS=true
```

```powershell
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

- **Always pass `--dart-define=USE_EMULATORS=true`.** A debug build without it uses the live project named in
  `lib/firebase_options.dart`.
- The ports are forwarded only while the phone stays connected. Run the four `adb reverse` commands again after
  reconnecting it or restarting `adb`; `adb reverse --list` shows them. With several devices, add `-s <device-id>`
  after `adb`.
- The phone keeps the sign-in and a database cache. After restarting the emulators, whose data is then gone, clear
  them: `adb shell pm clear app.unistay.student_mobile`.
- Sign in with email and password. Push is off in emulator builds. Email verification links are opened on the
  computer, as above. The map needs the phone's own internet connection.

## Not covered by automated tests

- Google sign-in (needs OAuth client and SHA-1 setup in the Firebase console).
- Android and iOS builds (the Android phone steps above included), Android release signing, iOS push entitlement.
- The app icons, launch screens and animated start on real devices and browsers.
- The share menu on real devices, and real Firebase email links.
- Sending an email code through Gmail (the mail client is tested against a fake server), and pasting or autofilling
  the code on real phones and browsers.
- Push delivery and tapping a real notification (Android, iOS or web), App Check enforcement, Crashlytics reports.
- Clearing the Firestore cache on a real Android or iOS device: the tests use a stand-in that behaves as the
  plugins' code does. Check it there: sign in, go offline, sign out, sign in as another account, and look that
  nothing of the first account shows.
- Composite indexes: the emulator does not enforce them.
- Load and cost behaviour of Firestore at scale.
