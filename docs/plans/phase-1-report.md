# Phase 1 report: Sama's landlord UI, and the first quality checks

Branch `phase-1-landlord-ui`. Nothing here touches the live Firebase project or any paid service.

## What was integrated (from Sama's work, kept in `contrib/` of the other repository)

| Area | What came in |
|---|---|
| Landlord app | New dashboard (requests by month, recent activity, current tenants, listings row, performance card), listing overview page (`/properties/:id`), new listing form with photo and video upload, full-screen map picker with place search and pasted map links |
| Shared | Messages screen with unread filter and search, profile and edit-profile with picture upload, auth and navigation shell changes, university picker |
| Student app | Home, filters and details changes; recommendations now weigh how many of the student's filters a listing meets |
| Data | 111 Egyptian universities and institutes (4 kinds) with Arabic names and positions, more nearby-place types (hospital, cafe, bank, mosque, gym, laundry, restaurant, other), extra facilities |

## What was added so that it works

`PlacesService` (OpenStreetMap Nominatim, replaceable), `BrandHeader` and `HeaderPill`, avatar and video upload (`MediaUploader`: Firebase Storage by default, Cloudinary when its two `--dart-define` values are set), `LandlordRoutes.overview`, `Catalog.kindOf / arabicNameOf / extraAmenityArabic`, Arabic labels, storage rules for `avatars/` and `property_videos/`, and the missing screens `BookingRequestsScreen` and `HelpCenterScreen`, which Sama's files had dropped, in files of their own.

## Decisions to know about

* **No AI key in the app.** Sama's version shipped a Gemini key setting in `app_config.dart` and an `llm_assistant_repository`. A key inside an app is public, so it was left out. The assistant stays on the server (`assistantChat`).
* **Share link has no default host.** Her default pointed to her own Firebase Hosting site; here `SHARE_BASE_URL` stays empty until we have a domain.
* **The splash screen is ours, not hers.** Her version changed the timing and her test failed against it. Cosmetic: can be revisited.
* **Security rules.** Student mail domains are now the 44 in `universities_data.dart` (they are assumed from the universities' websites: the owner should confirm them). The distance check of a listing is exact for the first four campuses and a sanity range for the others, because rules may evaluate only 1000 expressions per request and a 111-entry map does not fit.
* **Legacy listings without a pin stay editable**, as before. Her form required a pin for every save.

## Changes to old tests, and why

* Landlord tests now provide `LandlordBookingsCubit` (the new dashboard reads it).
* Listing form: the two tests for typing a photo or video link are gone (photos and videos are uploaded now); the map test pastes a position instead of tapping an inline map; "Add another place" starts as type Other.
* Dashboard test: the performance card is checked through its rows; favourites are no longer a stat card.
* Student home test: the ranking is compared with the filters the screen uses.
* Two real layout bugs found by the old accessibility tests were fixed in her screens (overflow of the listing card, legend, activity row and "add photos" tile at large text; missing label on the map preview).

## First quality checks (server)

* **Real file check.** `onPhotoUploaded` now reads the first bytes of every photo, profile picture and video and deletes a file that is not what its folder holds (a script named `x.jpg`). If the bytes cannot be read the file is kept.
* **Duplicate listings.** A new listing with the same address and university, and about the same rent, as an older one gets `duplicateOf` (server-only). Nothing is hidden or deleted because of it yet; the field is for the admin dashboard and for ranking.
* **Smaller pictures.** `ImageUrl.thumbnail` asks Cloudinary for a card-sized copy. Other links are untouched, so it is safe before Cloudinary exists.

## Not done in this phase (and where it goes)

* Photo content moderation (needs an external service; the real-file check is the first step).
* Saved-search alerts: needs a saved-search model and notification wording; goes with Phase 5 (growth).
* Showing `duplicateOf` in the admin dashboard.
