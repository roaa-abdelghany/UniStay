# F13. Cheap to run on Firebase

Read [README.md](README.md) and the "For every card" section of [finish.md](finish.md) first. Earlier work is in
the tree, uncommitted. Keep it.

An audit of the code (30 November to 1 December 2026) estimated, at 10,000 monthly students, about 570 million
document reads and 3 TB of downloads a month. Each item below names what it found. Line numbers have moved;
check before changing. `REPO` is `packages/unistay_core/lib/src/firebase/firestore_repositories.dart`.

Keep behaviour the same unless the item says otherwise. Safety rules, privacy and correctness come before
savings: where a saving would weaken one, leave it and say so. Add a test for each change that proves the
smaller read or write count, using the existing stand-ins. No new package.

## Items, biggest first

1. **Nearest-first search** (`REPO`: `_ring`, `_readUpTo`, `pageAround`, `nearest`): up to 3 queries of 500
   documents to show 10. For nearest-first without a maximum distance, read pages of about 40 and stop as soon as
   the nearest results are certain; keep the larger cap only where a maximum distance needs it. Results must stay
   complete and correctly ordered, and "load more" must still reach everything.
2. **Home feed** (`student_state.dart`, `REPO` candidates): reuse the loaded feed for 30 minutes per account,
   university and budget (pull to refresh still reloads; blocked, hidden and refused listings are still filtered
   at once; opening a listing still shows it as it is now). Drop overlapping queries and fetch fewer candidates
   while the recommendation deck still has at least 10 good ones.
3. **Price guide** (`REPO`, `price_guide.dart`): ask the area first and the university only if too few, at most
   30 each, remembered for the session per area and type, loaded when scrolled into view.
4. **Chat bot** (`lib/assistant-listings.js`): keep listings 10 minutes (listing pages still show changes at
   once), `maxInstances` 2, and a daily per-account message cap.
5. **Chat triggers** (`lib/conversations.js`, `lib/reply-times.js`): no duplicate read for a new message; a
   read-flag change updates only the unread count; check the previous message before reading the thread; keep
   reply-time samples cheap to read. Stay correct under concurrency and repeats.
6. **Profile triggers** (`index.js`): the three triggers on `users/{uid}` become one that does only what changed.
   Note in HANDOVER that the old functions are deleted on deploy.
7. **Start-up reads**: repair favourites once per account per device, not on every start; listen to the newest 30
   notifications with "load more"; notifications expire after 90 days (TTL field and index setting; say so in the
   privacy text, English and Arabic).
8. **Unbounded reads**: give the open queries a limit (own bookings, reviews of a listing, analytics inputs,
   admin names fetched by the ids shown), with "load more" or counts where totals must stay exact.
9. **Daily job** (`lib/verification.js`): do not re-read settled records every day. Deleting documents and
   expiring approvals must stay exactly as reliable; test that first.
10. **Photos**: uploads set `Cache-Control: public, max-age=31536000, immutable`; images are decoded and cached
    at the size shown.
11. **Guards against a runaway bill**: rules cap `request.query.limit` on the list queries (after item 8, with
    tests that every app query still passes); profile documents allow only known fields of bounded size;
    default `maxInstances` lowered sensibly; retried triggers give up after a day for work that no longer
    matters (never for deletions or safety); an App Check enforcement switch for the callables, off by default.
12. **Docs**: a "Running costs" section in RELEASE.md: budget alerts, error alerts, App Check, the database and
    bucket region choice (permanent; europe-west1 or me-central1 are cheaper than multi-region and closer to
    Egypt, if the database is not yet created), the estimate and its assumptions, and an Artifact Registry
    clean-up policy.

Report, per item, the reads or writes before and after, and anything left undone.
