# Safety gaps: moderation and verification

Read [README.md](README.md) first. The tree was clean at commit `b25eb7d` when this started, so
`git diff` and `git status` show the work of these cards. The rule about not committing, restoring
or stashing still applies.

Cards are done in order: S1, S2, S3, S4. Each leaves every check passing.

## Shared rules

- A message create already uses all 10 document lookups, and listing rules are close to the 1000
  expression limit. Add no `get` or `exists` to message rules. Run the whole rules suite after any
  rules change.
- New server logic goes in `functions/lib/` as functions that take `db` (and `bucket`), with
  `node:test` unit tests and an emulator test where a trigger is involved, as the existing modules
  do. `index.js` only wires them.
- Triggers may be delivered twice or late. Compute the wanted state from the current documents
  rather than from the event, so that a repeat or a late run cannot undo newer state.
- New admin actions get an `AdminAction` value, a log entry and a translated label.
- Demo data in `functions/scripts/seed-demo.js` shows each new feature. Update `docs/HANDOVER.md`
  for new functions, indexes, scripts and anything that must be deployed together.

## S1. Review reports, and no report left out of sight

**Review reports**

1. Collection `reviewReports/{reviewId__reporterId}`: `reviewId`, `propertyId`, `authorId`,
   `reporterId`, `text` (the review's comment), `reason`, `status` (`open`/`resolved`),
   `createdAt`. Follow `messageReports` in the rules: verified, not blocked, one per reporter per
   review, `authorId`, `propertyId` and `text` equal to the stored review, reporter is not the
   author, recent `createdAt`; only admins read, resolve (status only) and delete.
2. Domain model, repository methods, `firebase/collections.dart`, rate limit in `index.js` like
   message reports, and cleanup: a report goes when its review or listing is removed, and account
   deletion treats the person's id and copied text the way message reports are treated.
3. A "Report" action on a review wherever students and the listing's owner read reviews, hidden on
   one's own review, with the same reason picker and "already reported" handling as other reports.
4. Admin: the Reports screen shows open review reports with the review text, listing and reporter,
   with **Delete review** (reuse the existing admin delete, which fixes the rating; resolve the
   report) and **Dismiss**. Include them in the overview's open-report counts and attention list.

**Reports beyond the first 200**

5. The admin app currently streams the newest 200 reports of a kind, so an older open report can
   disappear. For each of the three kinds, load **open** reports in their own query, newest first,
   with "Load more" until all are reachable; resolved reports are a separate, capped list. Add the
   indexes to `firestore.indexes.json`. Overview counts must stay exact (count queries).

Done when: rules tests cover each refusal; widget tests cover reporting a review, the admin acting
on it, and an open report older than 200 newer resolved ones still being reachable.

## S2. Hide the listings of a revoked or suspended landlord

A landlord's listings are hidden from students while the landlord is suspended, or their
verification is `revoked` (S3 adds `expired` to this list). Never having been verified does **not**
hide listings. Lifting the cause shows them again.

1. Server-written boolean `hidden` on `properties/{id}`. No client writes it, owner and admin
   included. It is not part of `Property.toMap`, so owner edits keep working on a hidden listing
   (test this: edit, availability change, photo change).
2. `functions/lib/visibility.js`: given a landlord id, read the suspension and verification and set
   `hidden` on all their listings, in a way that is safe to repeat and to race. Run it from
   verification writes (extend `onVerificationWritten`), a new trigger on `suspensions/{uid}`, and
   when a listing is created (`onListingCreated`, also when the listing is over a limit check that
   it does no harm).
3. Rules: a booking or visit request for a hidden listing is refused. Do this inside the existing
   listing lookup (`matchesListing`), with no extra lookup. A student's reschedule of an existing
   request for a hidden listing, and a landlord accepting one, must not succeed: follow how
   `functions/lib/capacity.js` and the reschedule check undo changes, and tell the people affected
   with the existing notification mechanism (translated, English and Arabic).
4. Apps: hidden listings leave every place students browse (home, recommendations, search, map,
   featured, nearest, recently viewed rail, compare, assistant results in
   `functions/lib/assistant.js`). Reuse and rename the blocked-landlord filter so there is one
   "what a student may browse" function. Saved and history entries, and the details page, show the
   listing as "Not available right now" without booking, call or new-chat actions. Existing
   conversations and accepted bookings stay.
5. The owner sees a clear "Hidden from students" mark on their listing cards and listing page, in
   both landlord front ends, saying whether it is because of a suspension or a withdrawn approval
   (they may read their own suspension and verification). The admin listings screen and user detail
   show the mark. Update the admin suspend dialog text, which says existing content stays.
6. `functions/scripts/backfill-visibility.js` (dry run by default, `--apply`), for accounts already
   suspended or revoked.

Done when: tests cover hide and restore for both causes, both together (restored only when neither
holds), a new listing by a revoked landlord, the refused booking, an owner or admin being unable to
write `hidden`, and the student and landlord screens.

## S3. Approvals expire, and identity documents are deleted

**Expiry**

1. `expiresAt` (milliseconds, 0 or absent = never) on `verifications/{uid}` and a new status
   `expired`. When an admin approves a **student**, it is the next 1 October (Cairo) that is at
   least 60 days away. A landlord's approval does not expire. Put the date rule in the domain
   package with tests. Show the date to the account and the admin.
2. Rules: admins may write `expiresAt` (an int, in the future when approving, 0 allowed);
   `approvedIfEnforced` refuses an approval whose `expiresAt` has passed, even before the daily job
   runs, without an extra lookup; an `expired` account may submit documents again. A submission by
   the account cannot carry `expiresAt`.
3. A daily scheduled function turns due approvals into `expired` (`reviewedBy: 'system'`), safe to
   repeat and unable to overwrite a newer decision (transaction per record), and notifies the
   account once. Avoid a composite index if a single-field query is enough.
4. `expired` appears in the apps' banner and verification screen, the admin filters and user detail,
   counts as a reason to hide listings (S2), and can be approved again.

**Document retention**

5. The same daily job deletes identity documents 30 days after a decision (`approved`, `rejected`,
   `resubmit`, `revoked`, `expired`): every file in `verification_docs/{uid}/` created before
   `reviewedAt`, then the paths from the record's `documents`. Files uploaded after the decision (a
   new submission in progress) and `pending` records are never touched. An expiry must not restart
   the 30 days for documents that were already due. Add no new field that would make a later admin
   write fail the rules.
6. The admin and account screens say documents were deleted after 30 days when none are left. State
   the retention in the verification screen and privacy text, English and Arabic.
7. Extend `backfill-visibility.js` (rename to `backfill-verification.js` if clearer) to give
   existing approved students an expiry date. It must report before writing.

Done when: unit and emulator tests cover expiry, the race with a newer decision, the rules refusing
a lapsed approval, and retention keeping new uploads and pending submissions.

## S4. Warn the reviewer about a reused phone number or document

1. When a submission becomes `pending`, the server records two kinds of key in
   `identityKeys/{key}` (server only): a SHA-256 of the account's normalised phone number
   (Egyptian forms such as `010…`, `+20 10…` and `0020 10…` are one number; Arabic digits count),
   and the storage MD5 of each submitted file. No number, file or readable value is stored in it.
2. `verificationFlags/{uid}` (server written, admin read only): `samePhone` and `sameDocument`,
   lists of other account ids, kept correct on **both** sides, and removed when empty.
3. A changed phone number of an account with a verification record updates its phone key and the
   flags.
4. Account deletion removes the account from every key and flag. Keys outlive the documents, so a
   reused file is still noticed after retention; say so in the privacy text and HANDOVER.
5. Admin: the verification queue card and user detail show "Same phone as another account" and
   "Same document as another account", each opening those accounts. The flag informs; it blocks
   nothing.
6. Extend the backfill script for existing records.

Not part of this card: SMS phone codes (needs Firebase phone sign-in and costs per message) and
reading ID numbers from documents (sensitive data, needs legal advice).

Done when: rules tests show only admins read flags and no client reads or writes keys; tests cover
normalisation, both-sided flags, phone change and account deletion.
