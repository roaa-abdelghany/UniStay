# Phase 0: stabilise

Not in these cards because they need the owner: pushing to a git remote, release signing keys,
Firebase platform configuration, app icons.

## P0-1 Remove the Nigerian university

UniStay serves Egyptian universities. `FUTA, Akure` is prototype leftover.

1. Remove it from `unistay_domain/lib/src/catalog.dart` (names, coordinates, email domain, doc
   comments), `firestore.rules` (`campuses()` and the `isUniversityEmail` pattern),
   `functions/lib/campus.js`, the `universityFuta` key in both ARB files and its case in
   `l10n_labels.dart`.
2. The sample listing "Campus View Studio" (`unistay_core/lib/src/seed/sample_data.dart`) and its
   copy `demo-l05` in `functions/scripts/seed-demo.js` move to `Ain Shams University`: address
   `El-Khalifa El-Maamoun St, Heliopolis`, area `Heliopolis`, cost text without borehole water,
   description without "North Gate", services renamed to plausible Heliopolis ones. Keep its
   offsets within 2 km. In the seed script also remove `FUTA, Akure` from the campus table.
3. Update tests that use FUTA so they keep testing the same thing with another university or
   domain. A `futa.edu.ng` address must no longer count as a university address; keep or add a
   test asserting that.
4. Do not edit anything under `docs/` or `README.md`.

Done when: no `FUTA`/`futa` remains outside docs and negative tests; domain, core, landlord,
functions and rules suites pass.

## P0-2 Interface fixes

1. **Listing performance shows at most 4** (`apps/landlord_mobile/lib/screens/dashboard_screens.dart`,
   the "Listing Performance" card): sort a copy by views then favourites, take 4. The totals above
   still count every listing. The bar stays relative to the highest of the four. Keep the header
   action that opens all properties.
2. **No raw ISO dates.** Add `String isoDateText(AppLocalizations l, String iso)` beside `dateText`
   in `unistay_core/lib/src/l10n/l10n_labels.dart` (same output style as `dateText`; return the
   input unchanged when it does not parse). Use it wherever a booking date is shown: student
   bookings, landlord requests, admin bookings and user detail, and notification text
   (`unistay_shared_features`, the code that renders notification arguments; the `date`
   argument). Stored data does not change.
3. **Booking card label.** Cards say "Apartment visit" for any listing type. Make the visit label
   type-neutral ("Visit request" / "Booking request"), in both languages.
4. **"Nearest: See all"** on the student home must also set the search university to the signed-in
   student's university, besides sorting by distance.
5. **Recently viewed saves offline.** In `UniStayActions.recordView`, write the history first and
   do not let the view-counter write block or cancel it.
6. **Beds and rooms.** The property details tile reading like "2 / 3 Rooms" becomes two clear
   values: available beds, and rooms. Use plurals correctly in both languages.
7. **Landlord email placeholder.** The auth screen's `name@university.edu` hint shows only for
   students; landlords get `name@example.com`.

Add a test for 1, 2 (the helper) and 5.

## P0-3 Branding and documentation

1. Replace template text in `apps/student_mobile/web` and `apps/landlord_mobile/web`
   (`index.html`, `manifest.json`): names "UniStay" and "UniStay Landlord", a one-sentence real
   description. Do the same for the apps' `README.md` files.
2. iOS display names in both `Info.plist` files: "UniStay" and "UniStay Landlord". Android labels
   likewise if they still show a package name. Change no bundle or application id.
3. Bring `README.md` in line with the code: the student app also serves landlords (see
   `apps/student_mobile/lib/app.dart` and `router.dart`); required Flutter version (see
   `apps/student_mobile/pubspec.lock`); platform folders are already committed; the data model
   also has `users/{uid}/blocked`, `properties/{id}/reviewers`, `messageReports`,
   `deletedAccounts`, `verifications`, `suspensions`, `adminLog`, `assistantUsage`; the admin
   dashboard now has overview, verifications, users, listings, bookings, reviews, reports and
   activity log; recommendations learn from views, saves, requests and searches on the device
   (`recommendation_engine.dart`); the chat bot is a rule-based function (`functions/lib/assistant.js`)
   with no AI provider.
4. Mention `docs/implementation/` in the README. Edit no Dart, JavaScript or rules files.
