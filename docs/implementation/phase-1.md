# Phase 1: trust and safety

Cards run in order; later ones build on earlier ones. Every card ends with the rules, functions
and affected Flutter suites passing, plus new tests for each abuse case it closes.

## P1-1 Blocking works both ways

1. Rules: a booking cannot be created when **the caller** blocked the landlord
   (`users/{me}/blocked/{landlordId}`), and a message cannot be sent when the sender blocked the
   receiver. The existing "receiver blocked me" checks stay.
2. Function `onBlockCreated` (`users/{uid}/blocked/{other}`): every `Pending` booking between the
   two, in either direction, ends: `Rejected` when the blocker is its landlord, `Cancelled` when
   the blocker is its student, `updatedBy: 'system'`. No notification to the blocked person.
   Running twice changes nothing. The client's own best-effort step stays.
3. Student app: listings of a blocked landlord are left out of home, recommendations, search
   results, saved and map. Their details page (reachable by link) shows "You blocked this
   landlord" with Unblock, and hides Book/Visit, Message and Call. Filter in one helper.
4. Student can block a landlord from the details page (overflow menu, with the existing confirm
   dialog from `confirmBlock`).
5. A "Blocked people" screen in shared features, opened from Profile in both apps, lists blocked
   people with Unblock and an empty state.

## P1-2 Booking lifecycle and capacity

1. Domain (`models/booking.dart`): an **accepted move-in** stays upcoming until its start date
   plus `durationMonths` (12 when absent). Add that end date as a getter. A pending request whose
   date passed is history; screens label it "Expired" (display only, no new stored status). Both
   apps' request lists and the pending counter use this.
2. New `functions/lib/capacity.js`, called from the booking update trigger when the landlord
   accepts. In one transaction, reading current data:
   - visit: if another **already accepted** visit has the same listing, date and slot, set this
     one `Rejected` by `system`, reason `slot`;
   - move-in: if the listing has no free bed, `Rejected`, reason `full`; otherwise take one bed
     (`availableBeds - 1`; 0 beds → `Fully Booked`, 1 → `Few spaces left`) and mark the booking
     `bedTaken: true`.
   When a booking with `bedTaken` leaves `Accepted` (cancelled, rejected, or rescheduled back to
   pending), give the bed back once, clear the mark, and move the listing off `Fully Booked`.
   Every step is safe to repeat.
3. A student's reschedule is validated like a new request (past, full, duplicate); invalid →
   cancelled by `system` with a notice.
4. A visit slot earlier today (Cairo time) counts as past, on create and on reschedule.
5. When a listing is removed, its pending and accepted bookings become `Cancelled` by `system`
   and each student gets a notice with reason `removed`.
6. New reasons `slot` and `removed` get English and Arabic text in `functions/lib/messages.js`
   and in the app's notification rendering.
7. UI: landlord Reject asks for confirmation. "Mark available" on a listing with 0 beds sets 1.

## P1-3 Only real visitors review; reviews cannot be laundered

1. `stays/{propertyId}__{studentId}` `{propertyId, studentId, landlordId, fromDay}` (`fromDay` is
   the integer yyyymmdd of the visit or move-in date), written only by functions: created when
   capacity accepts a booking (keep the earliest `fromDay`), deleted when no accepted booking
   remains **and** `fromDay` is in the future.
2. Rules: read by that student, that landlord or an admin; never written by clients. Creating a
   review needs the stay to exist with `fromDay` not after today (Cairo, as the booking rules
   compute it). Run the whole rules suite: watch the lookup limit.
3. App: `ReviewRepository.canReview(propertyId, userId)`; the reviews screen disables writing and
   explains "You can review after an accepted visit or stay".
4. Rules: an owner may delete a listing only while `reviewCount == 0` (admins always). The
   landlord app explains this and offers "Mark full" instead. Account deletion (server) is
   unchanged.
5. Function: when an owner changes title, address, university or location of a featured listing,
   `featured` becomes false.
6. Seed script: add stays for the demo reviews and accepted bookings.
7. Follow-up from P1-2: the listing edit form must not write back a stale `availableBeds` or
   `availability` when the owner did not change them (a bed may have been taken while the form
   was open). Send those fields only when edited, or re-read before saving.

## P1-4 Contact privacy

1. Listing phone moves to `properties/{id}/private/contact` `{phone}`: written by the owner,
   read by the owner, an admin, or a student with a stay for that listing. Listing documents
   store `landlordPhone: ''` (rules require it on create and on change). Add repository methods to
   read and write it; the landlord form and the profile's contact sync use them; the details page
   shows Call only when the phone is readable, otherwise "Phone appears after an accepted visit".
   Add `functions/scripts/backfill-contacts.js` (dry run by default, `--apply` to write).
2. `contacts/{landlordId}__{studentId}`, written only by functions when a student sends a message
   or a booking to that landlord. Readable by the two and admins.
3. Rules: a listing's owner may message a student only when that contact exists.
4. Rules: a message's `propertyTitle` equals the listing's title and `receiverName` the
   receiver's profile name; a booking's `propertyPhoto` and `propertyRent` match the listing, and
   `studentPhone` is empty or the student's profile phone.
5. Erase contacts and the private contact with the account or listing. Update seed data.
6. Follow-up from P1-3: add `functions/scripts/backfill-stays.js` (dry run by default,
   `--apply` to write) creating stays for already accepted bookings; the same script may create
   the contacts. List `stays` and `contacts` in the README data model.

## P1-5 Verification submission and enforcement

The admin side exists (`apps/admin_web_dashboard`, `verifications/{uid}`, `Verification` model).

1. Storage rules: `verification_docs/{uid}/{file}` — create by that verified user, images only,
   under 8 MB, no overwrite; read by admins only; no client delete. Never call `getDownloadURL`.
2. Firestore rules: an owner may create or replace their record only when none exists or the
   status is `resubmit` or `rejected`: `status: 'pending'`, empty `note` and `reviewedBy`,
   `reviewedAt: 0`, `role` matching `roles/{uid}`, `fullName` equal to the profile name, 1 to 4
   document paths all under their own folder.
3. Shared features: a Verification screen from Profile in both apps showing status and the admin's
   note, choosing images (students: enrolment proof or student ID; landlords: national ID and
   proof of right to rent), uploading, submitting. Plain notice of who sees the files and why.
4. Enforcement switch `config/verification {enforced: bool}`: readable when signed in, written by
   admins (switch on the admin Verifications page, with confirmation). When on, creating a
   listing, booking, message or review requires an `approved` record. Off by default, so nothing
   changes until an admin enables it. The apps show a banner and a clear message on blocked
   actions.
5. Admin: open each document in a dialog, read with the Storage SDK's `getData`.
6. Account erasure deletes the files.
7. Follow-ups from P1-4: the private contact read rule must also refuse a student whom the
   landlord blocked (with a rules test). The rules log already reports "maximum of 1000
   expressions" on some listing updates: measure before adding approval checks to listing rules,
   and keep the largest legitimate listing create and edit passing.

