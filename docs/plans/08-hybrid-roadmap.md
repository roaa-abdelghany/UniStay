# The decision: use both, in stages (Firebase now, Oracle takes over the data and logic)

> **The step-by-step plan is `DEPLOY.md`.**

You asked for the best choice. It is neither "one or the other" nor "both forever". It is a **staged hybrid**:

> **Firebase keeps what it does best and cheapest forever: sign-in (Auth), push (FCM) and the App Check shield.**
> **Oracle takes over what costs money or locks you in: the data (Firestore → PostgreSQL) and the logic (Cloud Functions → our API).**
> Real users start on Firebase as soon as the go-live list is done; the move to Oracle happens behind them, one area at a time.

## Why this beats the alternatives

* *Firebase only*: fastest, but the Blaze bill is uncapped, the cost grows with reads (every listing search and chat refresh), and the logic is locked in.
* *Oracle only*: free and capped, but the apps cannot go live until the API has everything **and** every user is migrated, including passwords
  (Firebase password hashes can be exported, but it is delicate), email codes, password reset and push. That is months before the first real user.
* *Hybrid*: the apps go live now; the risky and costly parts move later without users noticing; and we **never rebuild** sign-in or push.
  It also shrinks the old "Phase 8": email codes, password reset and push are not needed (Firebase already does them).

The one new piece that makes it work: **our API accepts Firebase sign-in tokens** (it checks Google's public keys; no user is migrated, nobody
signs in again). Our own sign-in stays as a fallback, used by tests and tools.

## The two Oracle servers (1 OCPU / 6 GB each, Always Free)

* **A**: Caddy (HTTPS) + the API. **B**: PostgreSQL only, no public access. Files in `deploy/server-a.compose.yml`, `deploy/server-b.compose.yml`.
* Backups: nightly dump from B to Object Storage; a restore tested before launch. Later: A and B both run the API behind Oracle's free load balancer,
  B also holds a PostgreSQL replica (manual promotion).
* Same server steps as `07-deploy-oracle.md` (account, network, machine, firewall, domain), but one machine for each role.

## Stages, each with a way to know it is done

**Stage 0: launch on Firebase (now, weeks, no new code)**
Blaze plan with a **budget alert** (e.g. 5 USD, 20 USD) and a calendar reminder to look at the bill weekly; App Check on; real Paymob keys and
wallet details; policy pages; store listings; the launch checklist. *Done when*: real users can sign up, pay and book on the Firebase build.

**Stage 1: Oracle online, empty and watching (1-2 weeks)**
Create the account, both servers, domain, HTTPS, backups, uptime alerts (`07-deploy-oracle.md`, steps 1-12). Build **Phase 8**: Firebase token
verification in the API, plus the admin endpoints it lacks. Staging API next to the real one. *Done when*: `/health` is green, a backup restores,
and a Flutter test build calls the API with a Firebase sign-in.

**Stage 2: move area by area (one to two weeks each, in this order, biggest cost first)**
1. **Listings and search** (the most reads). Copy Firestore → PostgreSQL with a script, compare counts, then the apps read from the API behind a flag.
2. **Bookings, beds, reviews, favourites.** 3. **Chat and support.** 4. **Billing and Paymob** (webhook URL changes: do it in a quiet hour, keep the old function
answering for 48 hours). Each area: write to the API only (no double writing), keep the Firestore copy read-only for a week, then archive.
*Done when*, for each area: the app flag is on for 100% of users, no errors for a week, Firestore reads for that area are zero in the Firebase console.

**Stage 3: retire what is no longer used**
Turn off the Cloud Functions and Firestore (export a final backup). Keep Auth, FCM, App Check. If photos move to Cloudinary, Storage can go too, and the
Firebase bill drops to nothing (Auth and FCM need no paid plan). *Done when*: Firebase shows no function calls and no Firestore traffic for 30 days.

## Rules while mixing

* One owner for each kind of data at any time. No area is written in both places.
* Every move is behind a flag, so going back is a switch, not a deploy.
* Money (billing) moves last, with the old path kept ready.
* I deploy nothing myself: each step above is yours to run or to approve.

## What I need from you

A domain name (or tell me to plan with a free subdomain), the Oracle region you can create the A1 machines in, and a yes on staged hybrid. Then Phase 8 is:
**Firebase token verification, the admin endpoints, and a Firestore → PostgreSQL copy script for listings** (tested on emulator data only).
