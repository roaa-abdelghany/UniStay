# Finishing the app

Read [README.md](README.md) first, and the "Shared rules" in [safety-gaps.md](safety-gaps.md): they apply here
too. The safety gaps work is in the tree, uncommitted. Keep it.

Cards are done in order, F1 to F9, one implementer at a time. Each leaves every check passing.

## For every card

- Check what the code already does before building. Where an item is done, say so and move on.
- No new package unless it is already in a pubspec or in the local pub cache. Download nothing else. No call to
  an outside service that the app does not already use. No AI provider or key.
- No personal data beyond what the item needs. New collections follow README "Layout and conventions".
- Keep `docs/HANDOVER.md` right: new functions, indexes, scripts and anything deployed together.

## Not to be built

Payments (plan only), SMS phone codes, reading ID numbers, any AI provider, key or large model, logging each
student's raw activity (the on-device learning of F8 and F9 is wanted), nearby services fetched from outside,
and anything needing an account, key or signature that only the owner can create.

## F1. Reliability and safety

1. Tapping a push notification opens what it is about (the conversation for a message, the request for a booking
   notice), from a closed, background or open app, after sign-in when needed. Routes are built from known ids
   only, never taken as a URL from the payload.
2. After sign out or account deletion, nothing of that account can be read from the device: cached database,
   local drafts and filters. Prove it in a test, and make sure the next sign-in in the same run works (web too).
3. Account deletion cannot be left half done: if the client still deletes records before the login, move that
   work to the server's account-deletion trigger so the client only deletes the login. Also sign out of Google.
4. A resend cooldown (60 seconds, with a countdown) on verification email.
5. A refused action says why when the account can know it: rate limited, suspended, needs approval. Never reveal
   that someone blocked them.
6. A new conversation about a hidden listing is refused by the server (`onMessageCreated`: a student with no
   earlier contact; remove the message and tell the sender). Existing conversations continue. Add no lookup to
   message rules.
7. Search sentences understand negation ("without parking", "no smoking", "not furnished", `بدون`, `من غير`):
   the thing is not selected. Dart and JavaScript parsers stay in step through the shared fixture.
8. The admin account dialog updates the hidden marks while open. The verification screen can reach every record
   of every status (paged), with exact counts.
9. A landlord's contact update that fails for a listing is reported to them.
10. Emulator builds and the emulator scripts and docs use the project id `demo-unistay`, so local work cannot
    reach the live project. Production builds are unchanged; test that.
11. The shipped apps load no placeholder image or sample video from a third party.

## F2. Conversations

1. `conversations/{threadId}`, written only by the server from messages: participants, their names, listing id
   and title, last message preview, time, unread count per participant. Participants read their own; no client
   writes, except what is needed to clear their own unread count if not derived from message reads.
2. The conversation list reads these, newest first, paged, so no conversation disappears however many messages
   there are. Handle edits by admins (deleted message), renames, account deletion and removed listings.
3. A backfill script for existing messages (dry run by default, `--apply`). Until a thread has a record the apps
   must still show it, or HANDOVER must make the script part of the deploy.
4. Interface: rows led by the other person's name with the listing beneath; long press copies a message;
   multi-line input; a new bubble animates in (reduced motion respected).

## F3. Search and recommendations

1. Distance to any university from a listing's pin: search can filter "within N km of" a chosen university,
   including listings attached to another campus, and "nearest" compares like with like.
2. An approximate walking time shown with distances (state the assumption in a code comment; label it "about").
3. The sentence search understands walking time ("10 minutes walk from MSA"). Active filters show as removable
   chips everywhere results are listed.
4. Student sign-up asks for a monthly budget (optional, skippable), used by recommendations.
5. "Not interested" on a recommendation removes it, with Undo; kept per account on the device, with a way to
   reset.
6. Recommendations draw from a wider set than the pages already loaded (bounded queries by university and
   budget), and still skip hidden and blocked listings.

## F4. Interface and accessibility

From the interface audit; skip what is already so.

1. Home header collapses on scroll; thin sections hide.
2. Wide screens: content width capped and a side rail instead of the bottom bar, in all apps.
3. Listing page: all amenities wrap, beds and rooms labelled clearly, a landlord card.
4. Profile grouped into Activity, Preferences and Support, with verification status.
5. Landlord property cards show views and requests; Delete moves into an overflow menu.
6. Shared empty, loading and error states: no list shows an error as empty.
7. Touch targets at least 48 px, labelled icon-only buttons, body text at least 14 px, readable contrast in
   light and dark, usable at 200% text size. Add tests using Flutter's accessibility guidelines.
8. Motion, off when reduced motion is asked: fade between tabs and booking sections, count-up on dashboard
   totals, page transitions.
9. Filters: compact facility chips.

## F5. Trust and tools

1. "Verified landlord" badge on cards and the listing page, from a server-written listing field that follows the
   approval (and its end) the way `hidden` does. No client writes it. Backfill included.
2. Either side can report a booking request; admins see and act on these like other reports.
3. A landlord's typical reply time, computed by the server from conversations and request answers, shown on the
   listing page (only with enough data) and in landlord analytics.
4. Price guide on the listing page: how the rent compares with similar listings (same type, area or university),
   shown only with at least 5 comparable ones, with the number compared.
5. From an accepted booking, either side opens a tenancy agreement draft in English and Arabic filled from the
   booking (names, listing, rent, deposit, months, start date), with a move-in condition checklist and a deposit
   receipt, which can be copied or shared as text. Every page says it is a draft to be checked by a lawyer.
   Nothing new is stored and no signature is collected.

## F6. Roommate matching

**Deferred by the owner on 30 November 2026. Do not build.**

Off until an administrator turns it on (`config/features`, field `roommates`), so legal review can come first.

1. A student with a verified email opts in with: university, budget range, gender, and a few habits (smoking,
   sleep time, tidiness, study at home). Leaving removes the record.
2. Matches are only between students of the same gender who share a university, never with someone blocked either
   way or suspended. Others see first name, university, budget range and habits, and the verified mark: no
   surname, photo, email or phone.
3. A student sends interest; only when both have, each sees the contact detail the other chose to share. The
   server writes matches. Report and block are available on every card.
4. Admins switch the feature, see reports, and can remove a roommate record.
5. Rules tests for every restriction; account deletion cleans up; privacy text updated.

## F7. Release readiness

1. App icons for Android, iOS and web for all three apps, drawn from the existing UniStay logo (landlord and
   admin visibly different), generated by a script kept in the repository. Splash screens match.
2. Web titles, descriptions and manifests are right for each app.
3. CI also builds the Android debug apps, and the iOS apps without signing on macOS. Say they are unrun.
4. `docs/RELEASE.md`: the owner's steps to release, in order, each with how to check it worked: git remote,
   Firebase platform setup, signing, hosting, email links, App Check, push keys, Storage CORS, deploy order and
   backfills, switches to turn on, legal and Arabic review. Take facts from HANDOVER and the code; remove from
   HANDOVER what is now stale.

## F8. Learning recommendations

Builds on F3.

1. Per student, kept on the device, per account: a weight for each factor of `recommendation_engine.dart` (price,
   distance, type, amenities, rating and so on). Opening, saving and requesting a listing raise the factors it
   scores high on; repeated skips and "Not interested" lower them.
2. Each weight stays between half and twice its starting value. Nothing moves before a minimum number of actions.
   Hidden and blocked listings never appear. Some places stay reserved for new listings.
3. The student can reset what was learned, and a switch turns learning off, which restores today's rules.
4. Across all students: view-to-save and view-to-request rates per listing, smoothed, from totals already
   counted, requests weighted far above views. No new data about any student.
5. Tests with simulated students: weights move toward their taste and stay within bounds.

## F9. Roommate fit

**Deferred by the owner on 30 November 2026. Do not build.**

Builds on F6 and follows its administrator switch (off by default).

1. Matches are ranked on stated answers: budget overlap, sleep time, smoking, tidiness, studying at home.
   Smoking may be set as a strict rule. Same gender and university; no blocked or suspended accounts; only
   students who opted in.
2. Personal habits come only from the student's answers, never from behaviour.
3. A second switch, off by default: the device derives a summary of browsing, saves and requests (areas, price
   range, room type, amenities, distance) and shares only that summary, never history. The student sees,
   corrects and removes it; answers win over it; switching off deletes it. A match sees only a reason such as
   "looking in similar areas".
4. Per-student weights learned on the device from interest sent or skipped; mutual accepts count most.
5. Plain reasons are shown, never a percentage.
6. Places: shared rooms and flats rank higher for students looking for roommates. For a matched pair, places
   within both budgets, near the university, with at least two free beds. A match's saved places are shown only
   when both have a match and both agree.
7. Rules tests for every restriction, account-deletion cleanup, privacy text in English and Arabic, and a note
   for legal review in `docs/RELEASE.md`.
