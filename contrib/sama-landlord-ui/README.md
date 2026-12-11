# Sama's landlord UI work, kept for integration

These are the files from the `sama/landlord-dashboard-properties-profile` work (commits d6c54da to 8dc6cbb) as they
were on `main` on 4 December 2026: the landlord dashboard and My Properties screens, the property form, location
picker and property overview, the profile and settings screens, the messages header, the university picker and
filter-fit logic, and the matching Firebase config for project `unistay-196e7`.

They are **not wired into the build** because that work depends on code that is not in any branch of this
repository, so the files do not compile on their own:

| Missing piece | Used by |
| --- | --- |
| `PlacesService`, `PlaceSuggestion` (`apps/landlord_mobile/lib/services/places_service.dart`) | location picker, property form |
| `BrandHeader`, `HeaderPill` widgets | messages screen |
| `UniStayActions.uploadAvatar`, `uploadVideo`, `clearAvatarUrl`; `media_upload.dart`, `llm_assistant_repository.dart` (exported from `unistay_core.dart`) | profile screens, property form |
| `Catalog.kindOf`, `universityKinds`, `universityKindLabel`, `extraAmenityArabic` | university picker, property form |
| More `NearbyServiceType` values (mosque, gym, cafe, bank, laundry, hospital, restaurant, other) | property form |
| `LandlordRoutes.overview`, exports of `UniversityField` and `pickUniversity` | dashboard, filters |
| Translation keys for the "matches your filters" recommendation reason | recommendation engine |

Their versions also removed `BookingRequestsScreen` and `HelpCenterScreen`, which the rest of the app and its tests
still use. To integrate: commit the missing files from the machine that has them, then move each file from here to its
path, run `flutter analyze` and the tests, and fix what the tests show. Nothing here was changed or deleted: it is the
exact content of the branch.
