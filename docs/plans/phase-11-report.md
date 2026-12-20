# Phase 11 report: notices from the API reach people

Branch `phase-11-notifications`. Nothing deployed. Off by default (`NOTIFY_VIA_FIRESTORE=0`: notices are only logged, as before).

## The problem

The Cloud Functions send every notice from a trigger on a Firestore write. A booking, chat message or payment saved by the API
lives in PostgreSQL, so no trigger runs and nobody is told. (Phase 10 said so.)

## What it does

The API writes a small document, `apiNotices/{eventId}` (who, which notice, the words to fill in), and a new Cloud Function,
`relayApiNotice`, hands it to the existing `notify()`. So the inbox entry, the push, the language, the user's "push off" setting, the
stale-device clean-up and the 90-day expiry are the ones every other notice already has. Nothing was copied into the API.

* `api/src/notify/firestore.notifier.ts`: `FirestoreNotifier` (best effort: a failure is logged and never fails the request, which is
  already saved; the same event twice writes once) and `firestoreSink`. Switched on with `NOTIFY_VIA_FIRESTORE=1` + `FIREBASE_PROJECT_ID`
  + Google credentials on the server; `firebase-admin` moved from dev to real dependencies for it.
* `functions/lib/api-notices.js` + trigger `relayApiNotice`: maps the API's codes to the apps' (`booking_request` becomes the visit or
  move-in wording; `booking_asked` is the student's "sent" notice), drops anything else (logged), then deletes the document.
  New texts, English and Arabic: `chat_message`, `support_reply`.
* A booking request now tells both sides (student: sent; landlord: arrived), and every booking notice carries the request id so a tap opens it.
* `firestore.rules`: `apiNotices` is closed to every app (a writer could send notices to anyone); tested.

## Verified

* API 207 tests, type-check clean. Functions 583 tests (new: mapping, both languages for every code). Rules 567 (new: outbox closed).
* **On the Firestore + Functions emulators**, `rules-tests/api-notices.test.js`: a request becomes the landlord's visit notice with its
  request id; a status change reaches the student once even when retried; an unknown code and a deleted account are dropped; and the
  whole chain through the API's own compiled notifier (written once, relayed, outbox removed). The last test needs `npm run build` in `api/`.

## Before it goes live (not done, nothing deployed)

1. Deploy the `relayApiNotice` function and the rules (they need the Blaze plan, already in the deploy plan).
2. A service account for server A that may write Firestore, in `GOOGLE_APPLICATION_CREDENTIALS`; then `NOTIFY_VIA_FIRESTORE=1`.
3. Real push to a phone is untested here (the emulator logs pushes instead of sending them), as before.

## Not done

* The API's chat messages are told as an inbox notice (`chat_message`); Firestore chat shows a push without an inbox entry. They will be
  aligned when chat itself moves (the next area).
* Blocks: the API already refuses requests across a block, so no extra check was added at the relay.
