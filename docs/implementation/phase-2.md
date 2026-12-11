# Phase 2: experience

Run in order. Every screen must work in English and Arabic, light and dark, at 360 px width.

## P2-1 Sign in, sign up, language

1. The role tabs appear on **sign up only**. Sign in has none; each app keeps passing its own
   required role to the repository as today. The Google button on sign in has no role in its label.
2. Combined app, first-time Google account: ask for the role before the profile is created
   (a dialog with the two choices; cancelling signs out and creates nothing).
3. A language toggle at the top end of the sign-in/up screen and the admin sign-in screen. Typed
   form values survive the switch, and a shown error follows the new language.
4. A device with no saved language adopts the profile's language after sign in; an explicit
   choice on the device wins.
5. Back arrows point correctly in Arabic (check for a double mirror).
6. Sign up gains "Confirm password" and a required terms checkbox linking to the legal screen.

## P2-2 Deleting notifications

1. `NotificationRepository.delete(uid, id)` and `deleteAllBefore(uid, millis)` (batches of 450).
   Rules already allow the owner to delete.
2. Swipe toward the start edge removes a card with a red background, slide and height collapse.
3. "Clear all" asks for confirmation (`showConfirmDialog`, danger), then cards leave in a short
   stagger.
4. Both show an Undo snack bar for 5 seconds. The delete is sent only when it expires; the cubit
   holds pending ids and hides them from the list and the badge, so leaving the screen keeps it
   working. Confirmation text: "Notification deleted" / "Notifications cleared".
5. Day headers, an icon per type, tap marks read and opens the related bookings screen when there
   is a `bookingId`. Animated empty state.

## P2-3 Booking and visit requests in two cards

Student "My Bookings & Visits" and landlord "Requests": two selectable cards at the top of the
same page, **Booking requests** and **Visit requests**, each with an icon, the number waiting and
the total, the selected one outlined and tinted. The list below switches with a short fade. Under
the cards: "Needs answer", "Upcoming", "History" (student: "Upcoming", "History"). Items needing
action come first. A shared `SelectCard` widget goes in the design system. Counts must not claim
zero while more pages exist (show "N+").

Also fix, found at 360 px in Arabic: the booking card's date row overflows
(`booking_screens.dart`) and so does a button in the design system's `buttons.dart`.

Also fix: the review form's category rows (`reviews_screen.dart`, the rows with `_StarPicker`)
overflow on narrow screens.

## P2-4 Chat

Newest message at the bottom with a reversed list (loading older ones must not jump); day
separators; consecutive messages from one sender grouped; 15 px message text; read ticks on own
messages; a sending state while a write is pending (and retry on failure); long press copies (own
and received; reporting stays); multi-line composer; conversation rows lead with the person, show
"You:" and bold unread; a quiet warning under a received message that asks for cash or a deposit
(English and Arabic keywords, in the domain, with tests).

## P2-5 Student profile for landlords

`studentCards/{uid}` `{name, avatarUrl, university, memberSince, verified}`, written only by
functions when a student profile or verification changes (and by a backfill script). Readable by
the student, admins, and a landlord with `contacts/{landlordId}__{studentId}` when neither
blocked the other; no listing the collection. A profile screen opens from the landlord's request
card and chat header. Never show email, phone, budget, preferences or history.

## P2-6 Recently viewed and local storage

1. Home gains a horizontal "Continue looking" row (latest 6) after the recommendations.
2. The recently viewed screen: remove one, clear all (confirm), heart button, loading and error
   states.
3. One `LocalStore` in core over `shared_preferences`, keys `v1/{uid}/{kind}`: search filters and
   sort, compare ids, booking-note and review drafts (expire after 14 days). Cleared on sign out
   and account deletion. No passwords, tokens or identity data.

## P2-7 Recommendation layout and motion

1. Replace the fixed-height horizontal strip: a header, one large card for the best match (photo,
   price, distance, rating, save button, up to three reason chips), then two compact rows, and a
   "Why these?" sheet explaining that they come from views, saves, requests, searches, budget and
   campus. No fixed heights that clip at large text.
Also fix the price and availability row on the details page, which overflows at 360 px.
2. Motion: shared image transition from a card to the details page; save-heart pop; skeleton
   loaders for home and search; fade between tabs. Respect reduce motion.

## P2-8 Follow-ups collected during implementation

1. A first-time Google account created from **sign in** must accept the terms before the profile
   is written: add the same required checkbox (with the legal link) to the new-account step, for
   single-role apps too. Cancelling creates nothing.
2. Tapping a notification about a visit opens the requests screen on the Visit card (choose the
   card from the booking's kind).
3. The "N+" counts read correctly in Arabic (keep the plus after the number).
4. Large text: the featured strip (fixed 262), `PropertyRowCard` (fixed 96) and the university
   pill (fixed 34) on the student home clip at large text. Let them grow, with tests at x2.

