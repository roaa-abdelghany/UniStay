# 03. Security plan and test plan

Target: OWASP ASVS Level 2 and the basics of Egypt's Personal Data Protection Law (Law 151 of 2020). This is an
engineering plan, not legal advice: have a lawyer confirm the legal items (registration with the data protection
authority, consent text, cross-border transfer rules, retention).

## 1. Assets and threats

| Asset | Threat | Impact |
| --- | --- | --- |
| ID documents and student cards | Leak, unauthorised admin access, kept too long | Identity theft; legal liability; end of trust |
| Accounts and sessions | Credential stuffing, phishing, token theft, weak reset | Account takeover, fake landlords |
| Phone numbers and chat | Scraping, harvesting by non-tenants | Spam and scams |
| Listings | Fake or duplicated listings, price bait, stolen photos | Fraud against students |
| Bookings | Double booking, request flooding, race conditions | Landlord loss, abuse |
| Admin console | Stolen admin session, over-powerful role | Full compromise |
| Servers | Open ports, unpatched software, leaked secrets, no backups | Outage or breach |
| Money (later) | Payment fraud, refunds abuse | Financial loss |

Run a STRIDE threat-modelling session per phase and keep the result in `docs/security/threat-model.md`.

## 2. Controls by area

### 2.1 Authentication and sessions
- argon2id with tuned parameters; minimum length 10, breached password check (k-anonymity API or local list).
- Email code and link are single use, hashed at rest, expire in 10 minutes, five attempts then lock for 15 minutes.
- Access token 15 minutes, refresh token rotation with reuse detection, device list with "sign out everywhere".
- Admin accounts: TOTP required, short sessions (1 hour idle), separate sign-in path, optional IP allow-list.
- Generic responses on sign-in and reset ("if the account exists...") to avoid account enumeration; rate limit by
  account and by IP.
- Google sign-in: verify the ID token audience, issuer, expiry and `email_verified` on the server.

### 2.2 Authorization
- One policy layer (see 01, section 4); deny by default; object-level checks on every id in a URL (BOLA is the top API
  risk). Role is immutable. Admin actions write the audit log in the same transaction.
- Phone number only through `GET /properties/:id/contact` after an accepted stay; it is never in listing JSON.
- Blocks are checked in both directions in messages, bookings and student cards.
- Hidden or suspended landlord listings are excluded in the query, not filtered in the app.

### 2.3 Input, output and API
- Validation with schemas (class-validator or Zod) on every body, query and param; strip unknown fields; size limits
  (JSON 100 KB, message 2,000 characters).
- Parameterised queries only (ORM or prepared statements). No string-built SQL. Linting rule to block raw queries
  without review.
- Output encoding for the admin web and any HTML (email templates). Content Security Policy on web builds.
- CORS allow-list of the real web origins; no wildcard with credentials.
- Security headers via proxy: HSTS, `X-Content-Type-Options`, `Referrer-Policy`, frame protections.
- Idempotency keys on write endpoints; request ids in every log line.
- Rate limits per route group in Redis; global limits at Cloudflare; per-account daily caps for the assistant.
- File upload: signed Cloudinary upload with fixed folder, size, type; no SVG; ID documents to a private bucket with
  type and size checks and antivirus scan (ClamAV is heavy on 12 GB: scan asynchronously in a worker or use a
  scan-on-upload service).

### 2.4 Data protection
- TLS 1.2+ everywhere, including between servers (private network plus TLS to PostgreSQL).
- Encryption at rest: Oracle block volumes are encrypted by default; add application-level encryption for ID
  documents (envelope encryption, key kept outside the database host) and for phone numbers if required.
- Backups encrypted, with a key stored separately; monthly restore drill; retention 30 days.
- Retention: documents deleted 30 days after a decision (existing), notifications 90 days, deleted accounts erased
  within 30 days with an audit record containing no personal data.
- Data subject rights: export and delete from the app; admin cannot see more than needed.
- Logs never contain passwords, tokens, document names, message text or full phone numbers.
- Data inventory kept current (`docs/plans/data-inventory.md`, created in Phase 0).

### 2.5 Infrastructure
- SSH keys only, no root login, non-default port optional, fail2ban, unattended security updates.
- Oracle security lists: public 443 only on Server A (and only from Cloudflare ranges), database port open to
  Server A's private address only; Redis never public.
- Secrets in environment files readable by the service user only, or a vault (SOPS with age is enough); never in
  Git. Rotate on any suspicion; rotation runbook written.
- Container images pinned by digest, built in CI, scanned (Trivy), run as non-root with read-only filesystem where possible.
- Dependabot and `npm audit` and `flutter pub outdated` weekly; high severity fixed within 7 days.
- Cloudflare WAF managed rules and bot protection on sign-in and registration.
- Monitoring and alerts: error rate, latency, disk, memory, failed logins spike, backup age.
- Incident response one-pager: who decides, how to rotate keys, how to notify users and the authority within the legal
  period, how to restore.

### 2.6 Mobile and web clients
- Tokens in platform secure storage (Keychain, Keystore); never in shared preferences.
- Certificate pinning is optional and risky for a small team; prefer TLS plus Cloudflare. Revisit later.
- Release builds obfuscated (`--obfuscate --split-debug-info`), debug logging removed, root or jailbreak not enforced.
- Play Integrity and App Attest through Firebase App Check can stay for abuse control (free); the API checks the
  token for sign-up and code-sending routes.
- Deep links and notification payloads carry ids only; routes built from a fixed list (already done today).
- Sign-out wipes the local database, drafts and caches (already tested).

## 3. Test plan

### 3.1 Test pyramid

| Layer | Tool | What it proves | Run |
| --- | --- | --- | --- |
| Unit | Jest (API), `dart test` and `flutter test` | Pure logic: search parser, recommender, price guide, state machines | every push |
| Contract | OpenAPI schema tests, generated client compile | App and API agree | every push |
| Policy and authorization | Jest with a real Postgres and Redis (Testcontainers) | Every old rules test as an allowed and abuse case | every push |
| Integration | Supertest against a running Nest app | Flows: sign-up, verify, list, book, chat, review, report, delete account | every push |
| Concurrency | Custom scripts | Double booking, simultaneous reviews, counter drift, refresh token race | every push (short) and nightly (long) |
| Migration | Apply all migrations to an empty database and to a snapshot; rollback by restore | Safe schema changes | every push |
| Widget and golden | `flutter test` | Screens, RTL, large text | every push |
| End to end | Patrol or integration_test on emulators; Playwright for the admin web | Core journeys on devices | nightly and before release |
| Load | k6 | Targets below | before each release |
| Security automated | Semgrep, Trivy, `npm audit`, OWASP ZAP baseline, gitleaks | Common flaws and secrets | every push or nightly |
| Security manual | ASVS L2 checklist, pen-test script (below) | Logic flaws tools miss | before beta and each major release |
| Resilience | Restore drill, kill API, fill disk, Redis down | Recovery and degradation | monthly |

### 3.2 Authorization test matrix (generated from the old `rules-tests`)
For each of the about 20 suites (`admin`, `client-writes`, `contacts`, `conversations`, `daily-stats`, `email-code`,
`hardening`, `home`, `identity`, `inspection`, `query-caps`, `security`, `stays`, `storage`, `student-cards`,
`support`, `trust`, `verification`, `visibility`), create the same cases against the API:
- unauthenticated, wrong role, other user's object, blocked pair, suspended account, unverified email;
- each state machine edge (booking pending to accepted, cancelled, rejected; verification states);
- each limit (query size, message length, upload size, request rate).
Track coverage as a table: rule test name, API test name, status. Phase 3 does not exit until all rows are done.

### 3.3 Load and performance targets (v1, 10,000 students)
- Sustained 50 requests per second, peak 150, for 10 minutes, p95 under 400 ms for reads and 800 ms for writes.
- 2,000 concurrent WebSocket connections, message delivery under 500 ms at p95.
- Search with 20,000 listings under 300 ms p95 using the indexes.
- Database CPU under 60 percent and memory with no swapping during the test. API restart under 15 seconds.
- Cold start of the app under 2.5 seconds on a mid-range Android phone.

### 3.4 Penetration test checklist (internal, before beta)
Authentication: brute force, enumeration, reset flaws, token replay, refresh reuse. Authorization: change ids in every
URL, role escalation, admin routes as a student. Injection: SQL, NoSQL-style operators in JSON, header injection.
Business logic: double booking, review without stay, phone number leak, negative rent, capacity underflow, race on
accept. Files: polyglot images, huge files, path traversal, signed URL reuse and expiry. Chat: XSS payloads in admin,
spam flooding, block bypass. Infrastructure: port scan from outside, origin IP discovery behind Cloudflare, TLS
configuration, exposed metrics endpoints. Mobile: debug flags, logs, backup extraction, intercepting traffic.
Record findings with severity, fix, retest.

### 3.5 Release gates
No known critical or high security issue; all suites green; load test within targets; restore drill done in the last
30 days; dependency scan clean for high severity; privacy policy and terms published; store data safety forms
filled in.

## 4. Immediate fixes (before any rewrite work)
1. Finish running every analyze and test suite and fix failures. *(in progress)*
2. Fail Android release builds when there is no keystore.
3. Turn on GitHub secret scanning, Dependabot and branch protection.
4. Update `rules-tests` dependencies (the `@grpc/grpc-js` advisory) when a compatible `firebase` version is available.
5. Create the data inventory and the threat model documents.
