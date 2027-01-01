# DEPLOY: the one step-by-step plan (hybrid: Firebase now, Oracle behind it)

Do the steps in order. Tick each box when done. Nothing here is run by me; each step is yours.
Background and reasons: `08-hybrid-roadmap.md` (the decision) and `07-deploy-oracle.md` (risks of Oracle's free tier).
Free limits change: check Firebase's and Oracle's own pricing pages as you go.

## STAGE 0: Launch the apps on Firebase

- [ ] **0.1 Firebase plan.** Console → project `unistay-3a88c` → Usage and billing → upgrade to **Blaze** (needed for Cloud Functions and Storage).
- [ ] **0.2 Budget alerts.** Google Cloud console → Billing → Budgets: create 5 USD and 20 USD alerts to your email. Look at the bill every week.
- [ ] **0.3 App Check.** Firebase console → App Check → register the Android, iOS and web apps (Play Integrity, App Attest, reCAPTCHA) and turn on enforcement for Firestore, Storage and Functions **after** a test build works.
- [ ] **0.4 Paymob.** Follow `06-paymob-go-live.md` (real keys as Functions secrets, never in the app; check one real small payment and one refund).
- [ ] **0.5 Your own details in admin Pricing.** Wallet/InstaPay numbers, prices, offers, the free-tier switch. Write the refund wording.
- [ ] **0.6 Rules and functions.** Run the emulator tests (`bash docs/implementation/test-firebase.sh rules` and `functions`). Only then, yourself: `firebase deploy` to project `unistay-3a88c` (rules, indexes, functions). I never deploy.
- [ ] **0.7 Apps.** Build release apps (signing keys, version numbers), upload to Google Play (internal testing → production) and the App Store; publish the admin web dashboard (Firebase Hosting).
- [ ] **0.8 Legal and support.** Privacy policy and terms linked inside the apps and in the store listings; a support email; confirm the student email domains list.
- [ ] **0.9 Go live.** Invite a small group first (20-50 students and a few landlords). Watch Crashlytics, the Firebase usage page and the bill for a week.

## STAGE 1: Oracle online (can start the same week)

- [ ] **1.1 Account.** oracle.com/cloud/free → sign up (card for identity). Pick the home region (cannot be changed). Turn on two-factor sign-in. Upgrade to Pay As You Go to avoid idle reclaiming; you still pay 0 inside the free limits. Billing → Budgets: a 1 USD alert.
- [ ] **1.2 Network.** Create a VCN ("VCN with Internet Connectivity"). Security list: allow TCP 22 only from your own IP; 80 and 443 from anywhere; **5432 only from the VCN's private range (10.0.0.0/16)**. Never 3000.
- [ ] **1.3 Servers.** Create two instances, shape VM.Standard.A1.Flex, 1 OCPU, 6 GB each, Ubuntu 22.04 (aarch64), your SSH public key. **A** (API) gets a public IP; **B** (database) gets none or a public one you block. If "out of capacity", retry at another hour.
- [ ] **1.4 Both servers.** `sudo apt update && sudo apt -y upgrade && sudo apt -y install unattended-upgrades docker.io docker-compose-v2 git`, then `sudo usermod -aG docker ubuntu` and log in again. Open the host firewall: on A `sudo iptables -I INPUT -p tcp -m multiport --dports 80,443 -j ACCEPT`; on B `sudo iptables -I INPUT -p tcp -s 10.0.0.0/16 --dport 5432 -j ACCEPT`; then `sudo netfilter-persistent save` (install `iptables-persistent` first).
- [ ] **1.5 Domain.** An A record `api.<yourdomain>` → A's public IP (Cloudflare: grey cloud until HTTPS works). Put the name in `deploy/Caddyfile`.
- [ ] **1.6 Code on both.** `git clone https://github.com/seif-ewis/unistay` (private repo: a read-only deploy key). `cd unistay/deploy`.
- [ ] **1.7 Secrets.** `cp .env.example .env` on both. Same `DB_PASSWORD` on both; `JWT_SECRET` (`openssl rand -base64 48`) and `DB_HOST` (B's private address) on A only. Save `.env` in your password manager. Never commit it.
- [ ] **1.8 Start B, then A.** On B: `docker compose -f server-b.compose.yml up -d`. On A: `docker compose -f server-a.compose.yml up -d --build`. The API makes its tables on start.
- [ ] **1.9 Check.** `curl https://api.<yourdomain>/health` answers; `docker compose -f server-a.compose.yml logs api` has no errors; from your PC, port 5432 on B is closed.
- [ ] **1.10 Backups.** On B: create an Object Storage bucket, install the OCI CLI, `oci setup config`, add the cron line from `deploy/backup.sh` (`BUCKET=<name>`). **Restore one backup into a scratch database to prove it works.**
- [ ] **1.11 Monitoring.** UptimeRobot (free): `/health` every 5 minutes with email alerts. Look at `df -h` monthly.
- [ ] **1.12 First administrator.** Register through the API, then on B: `docker compose -f server-b.compose.yml exec db psql -U unistay -c "insert into admins (user_id) select id from users where email='<your email>'"`.
- [ ] **1.13 Updating later.** On A: `git pull && docker compose -f server-a.compose.yml up -d --build`. Back out: `git checkout <old commit>`, same command.

## STAGE 2: Move the app's data and logic to Oracle, one area at a time

Phase 8 is built: the API accepts Firebase sign-in tokens (set `FIREBASE_PROJECT_ID` in server A's `.env`), has the admin endpoints, and `api/scripts/copy-firestore.ts` copies **users, admins and listings** (rehearse first: `bash api/scripts/rehearse-copy.sh`). Copy scripts for bookings, reviews, chat, support and billing come with their own stages. For each area below, repeat:

1. Run the copy script on the **emulator data** to rehearse, then on a staging database, then compare counts.
2. Run it on production data in a quiet hour; turn the area's app flag on for 10% of users, then 50%, then 100%.
3. Keep the Firestore copy read-only for a week. *Done when* the Firebase console shows zero reads for that area for a week.

**Moving billing (last).** In a quiet hour, in this order:
- [ ] a. In admin Pricing, keep **online payment off** and save. Do not start new Paymob checkouts.
- [ ] b. Run the copy with `--billing` (`api/scripts/copy-firestore.ts --production --billing`); check the counts and the `receiptCounter`.
- [ ] c. Leave `PAYMOB_CHECKOUT_ENABLED` unset. Configure Paymob credentials only if the API needs them to refund historical Paymob payments.
- [ ] d. Set `R2_ENDPOINT`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` and `R2_BUCKET` on server A only; keep the bucket private. Set the exact bucket CORS policy in `docs/RELEASE.md` for the admin origin. The API stores uploads and issues admin-only signed reads that expire within 60 seconds.
- [ ] e. Ship app builds with `listings,billing` in `UNISTAY_API_AREAS` (billing requires listings) and add `verification` when moving verification submissions to the API. The admin dashboard uses API-backed verification and billing.
- [ ] f. Keep online payment off; do not enable Paymob checkout.
- [ ] g. Remove the Firebase functions for billing only when every user runs the new build: an old build still writes orders to Firestore, which the API never sees.

Existing Firestore verification records and Firebase Storage documents/receipts are not copied by the current migration script; migrate them before switching the admin queue or receipt review if historical records must remain available. API verification records and new receipt images use PostgreSQL and R2, not Firestore or Firebase Storage.

If `NOTIFY_VIA_FIRESTORE=1` is still used, configure the Google service account described in `deploy/.env.example` for notices only. It is not needed for verification, billing, or R2 file access; do not grant Firebase Storage access for those API features.

**Deploy the Firestore rules and the `relayApiNotice` function before turning `NOTIFY_VIA_FIRESTORE` on.**

Order: **2.1 listings and search → 2.2 bookings, beds, reviews, favourites → 2.3 chat and support → 2.4 billing and R2 storage → 2.5 verification** (change the Paymob webhook URL in a quiet hour; leave the old function answering for 48 hours).

## STAGE 3: Retire what is no longer used

- [ ] **3.1** Export a final Firestore backup. Turn off the Cloud Functions and Firestore.
- [ ] **3.2** Keep Firebase Auth, FCM and App Check. Optionally move photos to Cloudinary, then Storage can go too.
- [ ] **3.3** Confirm the Firebase bill is 0 for a month; keep the budget alerts.

## Rollback in one line each
Stage 0: previous app version + `firebase deploy` of the previous commit. Stage 1: nothing depends on it yet. Stage 2: flip the area's flag off (the Firestore copy is still there for a week). Stage 3: restore from the final export.
