# Deploying UniStay for free: the choice and the step-by-step plan

> **Start here: `DEPLOY.md` is the single step-by-step plan.** This file explains the choice and the Oracle risks.

> **Superseded in part by `08-hybrid-roadmap.md`** (staged hybrid: Firebase now, Oracle takes data and logic later; two servers, A = API, B = database).
> The server steps below still apply; where they say one machine, use A for the API and B for PostgreSQL.

Nothing here has been done yet. This is a plan to follow when you decide to go live. (The standing rule stands: I do not
deploy anything myself.) Prices and free limits change: check each provider's own "free tier" page before you start.

## The choice: everything on Oracle Cloud (Always Free). Not Supabase + Oracle.

| | All Oracle | Supabase (database) + Oracle (API) |
|---|---|---|
| Database | PostgreSQL 16 that you run in Docker on your own free VM | Supabase Postgres, free plan |
| Size | Up to 200 GB of disk shared by everything | 500 MB database |
| Pauses when quiet | No | **Yes: free projects pause after about a week without use** (a student app is quiet in the holidays) |
| Backups | You make them (script included, free Object Storage) | None on the free plan |
| What you use of it | Everything | Only the database: our API already has its own sign-in, chat and rules, so Supabase's login, API and storage would sit unused |
| Speed | API and database on one machine | Every query crosses the internet |
| Moving parts | 1 server | 2 providers, 2 accounts, 2 places to break |
| Cost later | Same VM, upgrade only if you need to | Next plan is paid per month |

Supabase is a good product, but its free plan's pause and 500 MB limit are the wrong fit for a marketplace, and we would
pay the cost of a second provider to use one of its features. Oracle's free VM is generous (the ARM "Ampere" shape: up to
4 cores and 24 GB of memory in total, 200 GB disk, 10 TB of traffic a month), far more than this API needs at the start.

**Honest risks of Oracle Always Free, and what we do about each**

1. *One server is one point of failure.* Mitigation: a nightly backup off the server, and a written restore you have tried once.
2. *Oracle can reclaim an Always Free machine it sees as idle for 7 days* (very low CPU, network and memory). Mitigation:
   upgrade the account to "Pay As You Go" (you are still charged nothing while you stay inside the free limits, and
   reclaiming stops for Always Free resources that are in use); set a budget alert of 1 USD.
3. *ARM machines are sometimes "out of capacity" when you create them.* Mitigation: try again at another hour, or pick the
   region carefully (below). The 2 small AMD VMs are the fallback: 1 GB of memory is enough for the API but tight for the
   database, so then put the database on one and the API on the other.
4. *Your home region cannot be changed after sign-up.* Choose it once: the nearest to Egypt with Always Free is usually
   Frankfurt, Marseille/Milan or Jeddah/Dubai. Pick by trying to create the ARM machine before you commit to the others.
5. *No managed database.* Updates and backups of PostgreSQL are yours (one command and one script).

Everything else is free too: **DNS/CDN/DDoS shield**: Cloudflare Free (optional, recommended). **Photos**: Cloudinary free plan
(planned) or Oracle Object Storage. **Email codes**: Brevo free plan (300 mails/day), which you already have connected. **Push**: Firebase
Cloud Messaging stays (it is free). **Monitoring**: UptimeRobot free + Oracle's own metrics. **CI**: GitHub Actions (once the billing issue is fixed).

## What is ready and what is not (be clear before "production")

Ready on the new API (Phases 4-7, 155 tests): billing with manual payment and Paymob, sign-in, listings and search, bookings, beds,
reviews, favourites, chat, blocking, support tickets, daily upkeep.
**Not ready**: photo/receipt upload, email codes and password reset, push messages (notices are only logged), verification documents,
reports, admin dashboard endpoints (stats, user management), moving the Firestore data over, and above all **the Flutter apps
still talk to Firebase**. So going live has two parts: (A) put the API online and check it, (B) move the apps over, one area
at a time. Do (A) now; do (B) in the next phases. Until (B) is done, real users stay on Firebase.

## Step by step

### Part A: the server (about half a day)

1. **Account.** Sign up at oracle.com/cloud/free with a card (for identity; Always Free is not charged). Choose the home region as above.
   Turn on two-factor sign-in. Set a budget alert (Billing → Budgets) of 1 USD.
2. **Network.** Create a VCN with the wizard ("Create VCN with Internet Connectivity"). In its security list, allow incoming
   TCP 22 (only from your own IP), 80 and 443 from anywhere. **Do not open 5432 or 3000.**
3. **Machine.** Compute → Create instance: shape VM.Standard.A1.Flex, 2 OCPU and 12 GB memory (leave room for later), image Ubuntu 22.04
   (aarch64), 50 GB boot volume, add your SSH public key, assign a public IP. If "out of capacity", retry later.
4. **Server basics.** `ssh ubuntu@<ip>`, then: `sudo apt update && sudo apt -y upgrade`, `sudo apt -y install unattended-upgrades docker.io docker-compose-v2 git`,
   `sudo usermod -aG docker ubuntu` (log in again). Ubuntu images on Oracle have their own firewall rules: run
   `sudo iptables -I INPUT -p tcp --dport 80 -j ACCEPT; sudo iptables -I INPUT -p tcp --dport 443 -j ACCEPT; sudo netfilter-persistent save`.
5. **Name.** Buy or use a domain (a free subdomain works for testing). Add an A record `api.<yourdomain>` → the server's public IP
   (in Cloudflare, start with the proxy off, grey cloud, until HTTPS works).
6. **Code.** `git clone https://github.com/seif-ewis/unistay` (private: use a read-only deploy key), then `cd unistay/deploy`.
7. **Secrets.** `cp .env.example .env`, fill `DB_PASSWORD` and `JWT_SECRET` with `openssl rand -base64 48`. Put the domain in `Caddyfile`.
   Keep a copy of `.env` in your password manager; losing JWT_SECRET only signs everyone out, losing DB_PASSWORD is fixed by resetting it.
8. **Start.** `docker compose up -d --build`. The first build takes a few minutes. The API creates its tables itself on start (the migrations are safe to repeat).
   Check: `curl https://api.<yourdomain>/health` answers; `docker compose logs api` shows no errors.
9. **First administrator.** There is no sign-up for administrators on purpose. Register normally through the API, then:
   `docker compose exec db psql -U unistay -c "insert into admins (user_id) select id from users where email='you@example.com'"`
   and set the role if the app expects one. (Use your own email; do not paste it anywhere public.)
10. **Backups.** Create an Object Storage bucket, install the OCI CLI (`bash -c "$(curl -L https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh)"`), `oci setup config`,
    then add the cron line from `deploy/backup.sh`. **Test a restore now**: `gunzip -c backups/<file>.sql.gz | docker compose exec -T db psql -U unistay` into a scratch database.
11. **Watch it.** UptimeRobot: a check on `/health` every 5 minutes, email alert. Nightly `docker system prune -f` is not needed; check `df -h` monthly.
12. **Updating.** `git pull && docker compose up -d --build` (a few seconds of downtime). Roll back with `git checkout <old commit>` and the same command.

### Part B: the apps (the following phases)

13. **A staging copy first.** Same steps on a second small machine or a second compose project (`api-staging.<domain>`), with its own database. Never test on the real one.
14. **Finish the API gaps** that block real use: file upload (Cloudinary signed uploads), email codes (Brevo), password reset, push (FCM), admin endpoints.
15. **Data move.** Write the Firestore → PostgreSQL copy script, run it on staging, compare counts, run it again on the day.
16. **Switch the apps area by area** behind a flag: sign-in first, then listings, bookings, chat, billing. Ship each as an app update; keep Firebase running until the last area is on the API.
17. **Paymob real keys** (`docs/plans/06-paymob-go-live.md`), real wallet details in admin Pricing, refund wording.
18. **Launch checklist**: restore tested, uptime alerts working, budget alert on, CORS/domain set, privacy policy and terms linked in the apps, app-store listings, a rollback plan for each app release.
19. **After launch**: weekly look at logs and disk, monthly backup restore test, update the server and Docker images monthly, review Oracle's free-tier terms yearly.

## What I added to the repo for this (untested here: no Docker on this PC)

`api/Dockerfile`, `deploy/docker-compose.yml`, `deploy/Caddyfile`, `deploy/.env.example`, `deploy/backup.sh`.
They are a starting point: the first real build happens on the server, so expect to fix small things there.
