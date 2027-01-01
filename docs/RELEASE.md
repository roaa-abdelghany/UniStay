# Releasing UniStay

The steps only you can take, in order, each with how to check that it worked. Commands run from `unistay/` unless
a step says otherwise; replace the names in `<angle brackets>`. What changed, what is open and why parts must go
out together is in [HANDOVER.md](HANDOVER.md).

**Nothing here has been tried on a real Firebase project, store or device.** Do the whole sequence on a separate
test project first. Some checks need the apps to be running and say "after step 10".

## 1. Git remote and CI

1. Look through `git status`, then commit the work. Secret files (`key.properties`, keystores, service accounts,
   `.env`) are ignored by Git; make sure none is listed.
2. Create an empty repository, then add it and push:

   ```powershell
   git remote add origin <repository-url>
   ```

   ```powershell
   git push -u origin main feature/platform-upgrades
   ```

3. Open a pull request. `.github/workflows/ci.yml` runs the analysis, tests, web builds, security rules and
   function tests, an Android debug build of both mobile apps and an unsigned iOS debug build of both on macOS
   (on a private repository macOS minutes cost more).

**Check:** every job is green. **CI has never run**, and the Android and iOS jobs build things that have never been
built, so expect to fix something on the first run.

## 2. Firebase project and platforms

1. Put the project on the **Blaze** plan (Cloud Functions need it).
2. **Authentication → Sign-in method:** enable **Email/Password** and **Google**.
3. Create the **Firestore** database (production mode) and enable **Storage**.
4. Configured today: the student app on web and Android, the landlord and admin apps on web. Run
   `flutterfire configure --project=<project-id>` in `apps/student_mobile` (adds iOS) and in
   `apps/landlord_mobile` (adds Android and iOS, and rewrites its hand-made `lib/firebase_options.dart`). Until then
   those builds show a setup screen. It also sets up Crashlytics for them.
5. If the project is not `unistay-196e7`, run it in all three apps, and copy the new web values into
   `web/firebase-messaging-sw.js` of the student and landlord apps.
6. Google sign-in on phones: add the SHA-1 fingerprints of your debug, upload and Play app signing keys to each
   Android app in the project settings, then run `flutterfire configure` again (the current `google-services.json`
   has no OAuth client). For iOS, add the `REVERSED_CLIENT_ID` of `GoogleService-Info.plist` as a URL scheme in each
   `ios/Runner/Info.plist`.
7. In **Authentication → Users**, delete any `@example.test` or test account you do not recognise (see "Contact with
   your live Firebase project" in HANDOVER).

**Check:** each `lib/firebase_options.dart` names your project for every platform you ship. After step 10, sign up
with email and with Google on each platform.

## 3. App identifiers and signing

1. Decide the final identifiers **before the first store upload**; they cannot be changed afterwards. Now:
   `app.unistay.student_mobile` and `app.unistay.landlord_mobile` (`android/app/build.gradle.kts`),
   `app.unistay.studentMobile` and `app.unistay.landlordMobile` (Xcode). After changing one, repeat step 2.4.
2. Android: create an upload key for each app (keep it and its passwords backed up, outside the repository) and
   `android/key.properties` in both apps:

   ```properties
   storeFile=<full path to the keystore, with forward slashes>
   storePassword=<password>
   keyAlias=<alias>
   keyPassword=<password>
   ```

   Without this file a release build is signed with the debug key, which no store accepts.
3. iOS (on a Mac, with an Apple developer account): open `ios/Runner.xcworkspace` of each app, choose your team, and
   check that the signing profile has the **Push Notifications** capability. The entitlement files are in the
   repository.
4. Raise `version:` in the app's `pubspec.yaml` for every upload.

**Check:** `flutter build appbundle --release` in each mobile app, then
`keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab` shows your upload certificate, not
`CN=Android Debug`. On the Mac, `flutter build ipa` finishes. Neither build has ever been run.

## 4. Hosting the web apps

Three sites are needed: student, landlord and admin. `firebase.json` has no hosting section yet.

1. Create the sites and name them:

   ```powershell
   firebase hosting:sites:create <student-site> --project <project-id>
   ```

   ```powershell
   firebase target:apply hosting student <student-site> --project <project-id>
   ```

   Do the same for `landlord` and `admin`.
2. Add to `firebase.json`:

   ```json
   "hosting": [
     { "target": "student", "public": "apps/student_mobile/build/web" },
     { "target": "landlord", "public": "apps/landlord_mobile/build/web" },
     { "target": "admin", "public": "apps/admin_web_dashboard/build/web" }
   ]
   ```

3. Add the three addresses under **Authentication → Settings → Authorized domains** (Google sign-in on the web and
   email links need it). Keep the student address for `SHARE_BASE_URL` (step 10).

**Check:** after step 10, each address shows its own icon, tab title and launch screen, and the app starts. Web
push clicks need each app's current `index.html` and `firebase-messaging-sw.js`, which the build includes.

## 5. Verification emails: links and codes

1. In **Authentication → Templates**, set the **action URL** to the root of the student web app (for example
   `https://<student-host>/`). Do not point it at the admin app. Until then Firebase's default page is used and a
   verification click needs no password.
2. Confirm that you own the sender address and the support address (`SUPPORT_EMAIL`, default `support@unistay.app`).

**Check (after step 10):** verification, password reset and email recovery each open the student app. On the
verification page a wrong password verifies nothing. None of this has been tried with real emails.

### Six-digit codes, sent with Gmail

After sign up the apps ask for a six-digit code that UniStay emails from a Gmail account of yours. Until it is set
up the apps send the link above instead, so you can release without it. Type the password only into your own
terminal and Google's pages: never into a file, a chat or a message.

1. Create a **new Gmail account used only for this** (for example `unistay.codes@gmail.com`). Its address is what
   people see as the sender.
2. Signed in to that account, turn on **2-Step Verification** (<https://myaccount.google.com/security>). App
   passwords do not exist without it.
3. Create an **app password** at <https://myaccount.google.com/apppasswords> (name it `UniStay`). Google shows 16
   characters once. Keep the page open for the next step.
4. From `unistay/`, store it as a secret and paste it when asked (the spaces Google shows may stay):

   ```powershell
   firebase functions:secrets:set GMAIL_APP_PASSWORD --project <project-id>
   ```

5. Create the file `functions/.env.<project-id>` (Git ignores it) with the account's address, which is not a secret:

   ```text
   GMAIL_USER=<the new address>
   ```

   The project sends at most 450 emails a day, under the 500 Gmail is reported to allow; add
   `EMAIL_DAILY_CAP=<number>` to change that.
6. Deploy, with the rest of step 10 or alone (the functions need the Blaze plan):

   ```powershell
   firebase deploy --only firestore:rules,functions --project <project-id>
   ```

**The secret must exist before any deploy of the functions.** To deploy without codes, give step 4 the word `unset`
and leave `GMAIL_USER` out.

**Check (after step 10):** in a released build, sign up with an address you own. The code arrives within a minute
(look in spam too), the right code shows a check mark, **you stay signed in**, and the "verify your email" banner is
gone. Try Arabic as well. The new Gmail account's **Sent** folder lists the message, and
`firebase functions:log --only sendEmailCode --project <project-id>` shows no `email code: not sent`. A `reply: 535`
there means the app password or address is wrong: repeat steps 3 to 6. Changing that account's Google password
revokes its app passwords, and a new secret takes effect only after another deploy. Gmail may hold back an account
that suddenly sends much mail: read its security notices in the first days. **No email has ever been sent by this
code.**

## 6. App Check

App Check is the practical protection against scripted abuse, and does nothing until it is registered and enforced.

1. Create a **reCAPTCHA Enterprise** key for the three web hosts, register each web app with it under **App Check**,
   and keep the site key for `RECAPTCHA_SITE_KEY` (step 10).
2. Android: register **Play Integrity** for each app (link the Play project, add the SHA-256 fingerprint of the Play
   app signing key).
3. iOS: register **App Attest** (with Device Check as fallback) and add the App Attest capability in Xcode, set to
   production for release builds.
4. Debug builds use the debug provider: register the token they print if they must reach this project.

**Do not enforce yet** (step 11). **Check (after step 10):** the App Check metrics show verified requests from every
app. The help chat function (`assistantChat`) and the email code functions (`sendEmailCode`, `confirmEmailCode`) do
not require App Check unless you switch it on (step 11).

## 7. Push keys

1. Web: **Project settings → Cloud Messaging → Web push certificates**, generate a key pair, and keep the public key
   for `FCM_VAPID_KEY` (step 10). Without it web push stays off.
2. iOS: upload an **APNs authentication key** on the same page.
3. Android needs nothing more than step 2. No notification icon is set: check how the status bar shows the
   launcher icon, and add a one-colour `com.google.firebase.messaging.default_notification_icon` if it is a blank
   shape.

**Check (after step 10):** on a browser, an Android phone and an iPhone, turn notifications on in Profile, send a
message from another account, and tap the notification with the app closed, in the background and open: it opens
that conversation. **No push has ever been delivered by this project.**

## 8. Private R2 files, CORS and retention

1. Keep the R2 bucket private. Set `R2_ENDPOINT`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` and `R2_BUCKET` in the
   API server's `.env` only. Do not put R2 credentials in Flutter build arguments, app configuration or browser code.
   The API uploads files and returns 60-second signed GET URLs only after checking the caller and the database record.
   Verification images must be JPG, PNG, WebP or GIF and smaller than 8 MiB; billing receipts must be JPG, PNG or WebP
   and smaller than 5 MiB.

2. In Cloudflare Dashboard → R2 → the private bucket → **Settings → CORS Policy**, set this exact rule for the admin
   dashboard at `https://unistay-admin.duckdns.org`:

   ```json
   [
     {
       "AllowedOrigins": ["https://unistay-admin.duckdns.org"],
       "AllowedMethods": ["GET"],
       "AllowedHeaders": ["Content-Type"],
       "ExposeHeaders": ["Content-Type", "ETag"],
       "MaxAgeSeconds": 3600
     }
   ]
   ```

   The browser downloads signed URLs with GET; uploads go to the authenticated API, not directly to R2. CORS does not
   make the bucket public. Do not add `PUT`, wildcard origins or public-read access.

3. Set `API_CORS_ORIGINS` to a comma-separated list of every deployed web app origin that calls the API. The default
   includes only the admin host above; native mobile apps do not need an API CORS origin.

4. Verification documents are deleted 30 days after a decision (unsubmitted files 30 days after upload). Receipt
   images are deleted 90 days after a billing decision. If R2 object versioning or retention rules are enabled, ensure
   historical versions follow the same privacy policy; API deletion removes the current object.

**Check:** the R2 CORS policy lists only the admin origin, and the API can upload an image and open it in the admin
dashboard. The R2 secret access key remains on the API server. Standard S3 signed URLs contain the access-key ID
inside `X-Amz-Credential`; it is not the secret key. Only the short-lived signed URL is used for the download.

## 9. Legal, Arabic and data review

Finish this before the apps reach the public; a change of text means a new build.

1. A lawyer checks the terms and the privacy text in the apps (including document retention and the fingerprints of
   phone numbers and documents that outlive the files), and you publish the privacy policy at a public address for
   the store listings.
2. A native speaker reviews the Arabic text (`packages/unistay_core/lib/src/l10n/app_ar.arb`) on screen.
3. Confirm the university data in `packages/unistay_domain/lib/src/catalog.dart`: coordinates are approximate and
   student mail domains assumed. The positions are repeated in `firestore.rules` and `functions/lib/campus.js` (a
   test fails if they differ), the domains in `firestore.rules`. Sources consulted:
   [Cairo University](https://latitude.to/articles-by-country/eg/egypt/8539/cairo-university),
   [6th of October University](https://www.wikipedia.org/wiki/October_6_University),
   [MSA University](https://en.wikipedia.org/wiki/MSA_University),
   [Ain Shams University](https://en.wikipedia.com/wiki/Ain_Shams_University),
   [WHED](https://whed.net/institutions/IAU-001883). Check the walking times against real walks.
4. Check the current store rules for the listings, among them what each store asks about account deletion, the
   data-safety forms, and Apple's rule on offering another sign-in option beside Google (the apps offer email and
   Google).

**Check:** each reviewer has signed off the build you will release.

## 10. Deploy, backfill and release

None of this works half deployed: the apps, rules and functions expect each other's writes (see "What must be
deployed together" in HANDOVER). Install the function packages first:

```powershell
cd functions; npm install; cd ..
```

1. Check where your Storage bucket is. The photo trigger `onPhotoUploaded` defaults to region `us-central1`; if the
   bucket is elsewhere, set the function's `region` to match before deploying.
2. Deploy the **indexes first** and wait until they are built. Message, request and report lists fail without them.

   ```powershell
   firebase deploy --only firestore:indexes --project <project-id>
   ```

   **Check:** the console lists every index as enabled.
3. **For a project with data:** the first run of the daily job deletes, for good, every identity document of a
   decision more than 30 days old, and every identity file older than 30 days that no pending record names. Download
   anything you still need. Then deploy rules, storage rules and functions.
   Accept the prompt that lets Storage rules read Firestore (uploads fail without it), the one about functions that
   retry, and the offer to enable the Cloud Scheduler API. The secret `GMAIL_APP_PASSWORD` of step 5 must exist
   first.

   ```powershell
   firebase deploy --only firestore:rules,storage,functions --project <project-id>
   ```

   **Check:** the command ends without errors.
4. At once, from `functions/`, write the records of the existing conversations. The scripts use your application
   default credentials. Without `--apply` this one only reports how many messages and conversations it found and how
   many records it would create, update, remove and leave (`skipped` counts conversations it cannot record: look into
   any). Then run it with `--apply`. It is safe to run again.

   ```powershell
   node scripts/backfill-conversations.js --project <project-id>
   ```

   **Check:** a second run without `--apply` would create and update nothing.
5. Check that the expiry (time-to-live) policy on `events` became active and that all functions deployed (account
   cleanup, `onAccountDeleted`, is a first-generation function), and set an alert for function errors that keep
   repeating.
6. **Straight after 10.4**, build without `USE_EMULATORS` and release the apps: all three, the admin dashboard
   included. Web, in each app folder, then deploy from `unistay/`:

   ```powershell
   flutter build web --release --dart-define=RECAPTCHA_SITE_KEY=<key> --dart-define=FCM_VAPID_KEY=<key> --dart-define=SUPPORT_EMAIL=<address> --dart-define=SHARE_BASE_URL=https://<student-host>
   ```

   ```powershell
   firebase deploy --only hosting --project <project-id>
   ```

   Android (`flutter build appbundle --release`) and iOS (`flutter build ipa --release`), in the two mobile app
   folders, with the `SUPPORT_EMAIL` and `SHARE_BASE_URL` settings; upload to the stores' test tracks first. Store
   review takes time, so plan for the old apps to be refused some writes until the new ones are out.

   **Check:** on every build, the checklist in [TESTING.md](TESTING.md) (layer 8) against the test project.
7. From `functions/`, run the other eight scripts. They only report until you add `--apply`. Review each report
   first, then apply it. `backfill-contacts.js` moves listing phone numbers to the private record (and copies each
   landlord's profile name onto their listings); until `backfill-stays.js` has run, landlords cannot message students
   from before this release, and those students cannot review or see phone numbers.

   ```powershell
   node scripts/backfill-roles.js --project <project-id>
   ```

   ```powershell
   node scripts/backfill-reviewers.js --project <project-id>
   ```

   ```powershell
   node scripts/backfill-contacts.js --project <project-id>
   ```

   ```powershell
   node scripts/backfill-stays.js --project <project-id>
   ```

   `backfill-student-cards.js` writes the card a landlord sees of each existing student; until it has run, those
   students have no profile to show.

   ```powershell
   node scripts/backfill-student-cards.js --project <project-id>
   ```

   `backfill-visibility.js` gives every approved student without an end the one an approval given that day would get,
   hides the listings of landlords who were suspended, revoked or expired before this release, and shows any marked
   hidden whose owner is none of these. It also puts the "Verified landlord" badge on the listings of
   approved landlords, and takes it off any other. It reports first, also with `--apply`: how many approvals it would date, how
   many accounts it looked at, and how many listings it would hide, show, give the badge,
   take it from, and leave. Run it once: a later run would
   also date a student's approval that someone left without an end on purpose. It also fingerprints the phone number
   and the stored documents of every account with a verification record, and writes the warnings for those that share
   one. It reads the files from `<project-id>.firebasestorage.app`: add `--bucket <name>` if yours is named otherwise.

   ```powershell
   node scripts/backfill-visibility.js --project <project-id>
   ```

   `backfill-keywords.js` rewrites the search keywords of stored listings, so that Arabic words are found however they
   are spelled and listings saved without keywords appear in text search. Until it has run, those listings are found
   only by the words as their landlord typed them.

   ```powershell
   node scripts/backfill-keywords.js --project <project-id>
   ```

   `backfill-request-counts.js` sets each listing's count of students who asked, from the stored bookings, and
   records who was counted; recommendations weigh it against the listing's views. Until it has run, a listing with requests made before the release is
   ranked as one with fewer.

   ```powershell
   node scripts/backfill-request-counts.js --project <project-id>
   ```

   `check-listings.js` reports listings that break today's limits, and inspection marks that no administrator action
   accounts for (the original rules let an owner write any field); `--apply` corrects distances and removes those
   marks. Run it with `--apply` before an administrator marks the first listing.

   ```powershell
   node scripts/check-listings.js --project <project-id>
   ```

8. Re-save old listings so they appear on the map. Correct by hand any listing `check-listings.js` reports as over a
   limit or with rooms outside 1 to 50: its owner cannot edit it until then. Run it again if a campus position
   changes.

**Check, on the test project:** the 59 composite indexes are untested (the emulator needs none), so try every search
filter and sort and the message, request and report lists. Upload a photo as a landlord who has been rate-limited
before (the Storage rules read two Firestore documents, which production limits and the emulator may not). Send
verification documents, open them in the dashboard, turn the requirement on, and publish, book, review and reply to
a message (a request may look up only 10 documents, and a landlord's reply uses all 10; counted on the emulator
only).

## 11. Administrator account and switches

1. Create an account yourself, verify its email, then add the document `admins/<uid>` in the Firebase console. Before
   granting it to an existing account, reset its password and delete its `devices` records.
   **Check:** it gets into the admin dashboard, and another account is refused.
2. **Require verification** (admin dashboard → Verifications) is off. Turn it on only after the updated apps are
   released and the queue has been worked: every account without an approval is refused at once.
   **Check:** an account without an approval sees the banner and cannot publish, book, message or review.
3. **App Check enforcement** (console → App Check) for Firestore and Storage, once the metrics of step 6 show that
   real traffic is verified. Installed apps without App Check are refused from then on.
   **Check:** every app still works, and the metrics show no rejected requests from your own builds.
4. **App Check for the functions the apps call** (help chat and email codes), after item 3 has held: add
   `ENFORCE_APP_CHECK=true` to `functions/.env.<project-id>` and deploy the functions again. Remove the line and
   deploy to switch it off.
   **Check:** the help chat answers and a code arrives, on every app.

## 12. Running costs

Do the first three before the apps are public.

1. **Budget alerts:** Google Cloud console → **Billing → Budgets & alerts**, a monthly budget for the project with
   alerts at 50, 90 and 100 per cent. An alert only tells you: nothing stops spending.
2. **Error alerts:** Cloud Monitoring → **Alerting**, an e-mail when function error logs keep arriving (a retried
   function that keeps failing is billed each time), and one on a sudden rise in Firestore reads.
3. **App Check** (steps 6 and 11): without it anyone with an account can script reads. The rules cap what one query
   may read, not how often it is asked.
4. **Region, before the database exists.** A Firestore database's location and a bucket's location are permanent. A
   single region such as `europe-west1` or `me-central1` costs less than a multi-region one and is closer to Egypt
   (a multi-region one survives the loss of a region). Check the current price page. The functions run in
   `us-central1` unless told otherwise: with a database or bucket elsewhere, set the region of the functions
   (`setGlobalOptions` in `functions/index.js`), and of the callables in the apps, before deploying.
5. **Old function images:** every deploy leaves container images in Artifact Registry, which are billed by size.

   ```powershell
   firebase functions:artifacts:setpolicy --project <project-id>
   ```

   **Check:** the repository `gcf-artifacts` lists a clean-up policy.

**The estimate, and what it assumes.** A reading of the code before F13 gave, for 10,000 students a month, about 570
million document reads and 3 TB of downloads a month. The figures below are worked out from the code too: **nothing
has been measured**, so compare them with the console's usage page in the first weeks.

| Per app start (assumed) | Reads, about |
| --- | --- |
| Home screen, half of the starts served from the copy of the last 30 minutes (a full load: 80 to 250) | 80 |
| Three search pages (20 each; nearest first about 120) | 100 |
| Four listing pages, the price guide included | 80 |
| Messages, requests, inbox (30), profile and the like | 60 |

With 15 starts per student a month that is about **50 million reads**; allow **50 to 80 million** with the chat bot
(at most 2 instances reading every listing once in ten minutes), the functions and landlords. At roughly 0.03 to 0.06
US dollars per 100,000 reads this is some tens of dollars. **Downloads are now the larger cost and are hardly
reduced:** at roughly 0.12 US dollars a GB, 3 TB is some hundreds of dollars. Listing photos are uploaded at 1600 px
wide at most and are now cacheable for a year, which helps browsers, but the phone apps keep no copy between runs.
The next step would be thumbnails made on upload, or a disk cache in the apps (a new package).

## 13. Support inbox

Deploy the rules, indexes and functions together. Build the apps with `--dart-define=SUPPORT_EMAIL=<your address>`.
Administrators answer under **Support** in the admin app; look at it regularly, since nothing notifies you.

## 14. Walking routes and landlord contact

Two callables go out with the other functions (step 10): `walkingRoute` and `landlordEmail`. Nothing has to be set up
for them, and no index or rule is added (`routeCache` is read and written by the functions only).

**The routing service is a free, shared one.** By default `walkingRoute` asks `routing.openstreetmap.de`, which is run
by the German OpenStreetMap association (FOSSGIS). Its rules include: at most one request a second, a valid user
agent, no heavy use, the OpenStreetMap credit and a "fix the map" link, and no promise that it is available. The app
keeps to the rate (one function instance, spaced requests), asks once per listing and university, shows the credit and
the link, and falls back to the straight line when there is no answer.

Before the apps are public:

1. Read its current terms (linked from <https://routing.openstreetmap.de/about.html>) and confirm that your use,
   commercial use included, is allowed; these notes have not verified that.
2. To use another OSRM service (your own server, or a paid one), set `ROUTING_URL=https://...` in
   `functions/.env.<project-id>` and deploy; `ROUTING_URL=off` draws straight lines only. Delete the `routeCache`
   collection to fetch the routes again.

**Check:** choosing a listing on the map draws a line along the streets, and after an accepted visit the Email button
opens a message to the landlord.

## 15. My Room (roommate home)

Five callables go out with the other functions (step 10): `myHome`, `setHomeStatus`, `updateFridge`,
`fridgeAlarm` and `choreBoard`. No rule, index or setting is added. An app built with My Room against older functions keeps showing
Saved. Each student's sign in and return to the app calls `myHome` once, and so does opening the fridge; each fridge
change calls `updateFridge`, and each step of an alarm `fridgeAlarm` and each change of the task board `choreBoard`. An open alarm also reads the home every 20
seconds in each app that is in front. Count them with the other function calls.

**Check:** a student whose accepted move-in has started sees **My Room** as the third tab.
