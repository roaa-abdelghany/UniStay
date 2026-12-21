# Phase 13 report: support through the API, the data copy, and Phase 12's gaps

Branch `phase-13-support-copy`. Nothing is deployed. All switches are **off by default**.

## Support tickets (`UNISTAY_API_AREAS=support`)
`ApiSupportRepository`: opening, listing (own and, for administrators, all), reading with messages, answering and closing. Lists refresh every few seconds.

## Copying the data (Stages 2.2 and 2.3 of DEPLOY.md)
`api/scripts/copy-firestore.ts` now also copies requests, stays, reviews, saved places, messages (and builds the conversations from them), support tickets and their messages, and blocks. It only reads Firestore, keeps the old ids, and can be run again.
**Run it for an area before turning the area's switch on.** Afterwards it would overwrite what people did through the API.
Rehearsed on the emulator (`bash api/scripts/rehearse-copy.sh`): every document was read and written, none skipped.

## Phase 12 gaps, fixed
- A message sent again after a lost reply is stored and notified once (the app's message id is sent along).
- Messages read through the API carry both names and the listing title.
- A saved place students no longer see stays in the person's saved list (`GET /v1/favourites/ids`).
- **A bug found while checking:** with `chat` on, "report this message" would have failed, because Firestore only accepts a report for a message it holds. Message reports now go to the API, and administrators list and close them there (migration `006_message_reports.sql`).

## Still open
- The same weakness applies to reports on **reviews**, **requests** and (for listings made through the API) **listings**. Do not turn those areas on in production before Phase 14, which moves moderation.
- Deleting an account does not yet remove that person's data from the API's database. Needed before any area is switched on for real users.
- Billing and Paymob still on Firebase (Phase 15). Parity gaps from Phase 9 (map search, nearest, daily stats, featured, photo upload).
- Nothing is deployed; that stays your step.

## Checks
API tests (PostgreSQL cases run in CI), `flutter analyze packages apps`, `unistay_core` tests, and the end-to-end test against a real API process (stopped afterwards).
