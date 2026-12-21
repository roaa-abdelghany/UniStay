# Phase 12 report: chat and saved places through the API

Branch `phase-12-chat-favourites`. Nothing is deployed. Both areas are **off by default**.

## What changed

**Switches.** `--dart-define=UNISTAY_API_AREAS=chat,favourites` (together with `UNISTAY_API_URL`) moves each area on its own. Going back is one build without the word.

**Chat (`ApiChatRepository`).** Messages, the conversation list, unread messages, the "has this student been in touch" record, blocks and the admin's message removal come from the API.
- The screens keep their thread ids (`property__uidA__uidB`); the API's are `property__student`. The class translates both ways, so no screen changed.
- The API has no push channel yet, so lists look again every few seconds (open thread 4 s, list 10 s, blocks 30 s). A message can show a few seconds late. Notices still reach the phone (Phase 11).
- Reading a thread marks it read, as before. The unread list does not.

**Saved places (`ApiUserRepository`).** Saving and removing go to the API; the profile shows the API's list in place of its own. The rest of the profile (name, language, history, suspension) stays where it is.

**API additions.**
- `GET /v1/contacts?landlordId&studentId`: the record that the student has written or asked. 404 when there is none.
- `GET /v1/messages/unread?limit`: waiting messages, with names and listing title, without marking them read.
- A threads list now says who wrote last (`lastSenderId`).
- An owner can answer a student who sent a **request** (not only one who wrote first), as Firestore always allowed.

## Checks
- API: 210 tests (up from 207), `tsc` clean.
- `flutter analyze packages apps`: clean.
- `unistay_core`: 337 pass (15 new for chat, saved places and the flag names).
- Real API process on its own port: the new end-to-end test (write, answer, unread without reading, blocking, saved places) passed; the process was stopped afterwards.

## Not done / gaps
- A message that is sent again after a lost reply could appear twice (the API does not take the app's message id yet).
- A saved place that is no longer shown to students drops out of the profile list.
- The sender's own name is empty on messages read through the API unless the list was loaded first (the other person's is always there).
- Firestore-side tools still read Firestore: chat reports to admins, the contact record the Firestore functions keep, and push for Firestore chat.
- Not run against PostgreSQL locally (CI does).
- Parity gaps from earlier phases remain (map search, nearest, candidates, daily stats, moderation page, featured, photo upload).
