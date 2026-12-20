# Phase 7 report: beds, chat, blocking and support on the new API

Branch `phase-7-chat`. Nothing deployed; the apps still use Firebase. 155 tests pass in `api/`, type-check clean.

* **Beds.** Accepting a move-in holds one bed (`availableBeds`, label Available / Limited / Full); the last bed makes it Full; cancelling,
  rejecting or moving gives it back; no bed, no accept; two accepts for the last bed leave one winner. A listing with no bed count is not
  tracked (Firestore counted it as zero beds; this is deliberately kinder). Accepting also needs the listing to be shown.
* **Chat** (`/v1/messages`, `/v1/threads`): one conversation per listing and student. Students write first; the owner can answer only after.
  Text 1-2000 characters, 20 messages a minute, unread counts per side that clear when read, administrators can read and remove messages.
* **Blocking** (`/v1/blocks`): stops messages and new requests both ways, ends the waiting requests between the two, and stops moving an
  accepted one (ending it stays possible).
* **Support** (`/v1/support/tickets`, `/v1/admin/support/tickets`): open (5 categories, 10 open at most), reply, close and reopen, staff answer
  ("answered", unread for the owner). Suspended people may still write.
* Storage ports with memory and PostgreSQL adapters, `migrations/004_chat_support.sql`.
* **Deployment plan** `docs/plans/07-deploy-oracle.md` (all-Oracle recommended over Supabase + Oracle, with reasons and risks), plus
  `api/Dockerfile` and `deploy/`.

## Not done

PostgreSQL adapters still unrun on a live database; Docker files unbuilt (no Docker on this PC); live (WebSocket) delivery, push, file upload,
email codes, reports, verification documents, reply-time statistics, the Firestore data move and the apps' switch.
