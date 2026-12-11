# 04. Costs and barriers to entry

All prices are *estimates* from public price lists as understood in December 2026. Verify on each provider's site
before relying on them. Currency in US dollars unless stated.

## 1. Running cost at about 10,000 students

| Item | Provider | Monthly estimate | Notes |
| --- | --- | --- | --- |
| Two ARM VMs, 2 OCPU and 12 GB total | Oracle Always Free | 0 | Within the free allowance; capacity and reclaim risk: see below |
| Block storage (boot and data) | Oracle | 0 | Free allowance is limited; check the total used |
| Object storage for backups and ID documents | Oracle | 0 to 2 | Free allowance is small; documents are deleted after 30 days |
| Outbound traffic | Oracle | 0 | Free allowance is large; Cloudflare reduces origin traffic |
| DNS, TLS, WAF basics, CDN for public pages | Cloudflare Free | 0 | Pro plan is optional |
| Photos: storage, transformation, CDN | Cloudinary | 0 to 99 | Free plan has limited monthly credits. At 5,000 listings with 6 photos each and heavy browsing expect to outgrow it; the next plans are paid. Measure in beta |
| Push notifications | Firebase Cloud Messaging | 0 | Free |
| App attestation | Firebase App Check | 0 | Free for the volumes here |
| Email (codes, notices) | Brevo free tier or similar | 0 to 25 | Free tier has a daily send cap; codes at 10,000 students fit with spreading |
| Error reporting | Sentry or Crashlytics free | 0 | |
| Monitoring | Grafana Cloud free or self-hosted | 0 | Self-hosting uses RAM |
| Domain | Registrar | about 1 | Yearly cost spread |
| Apple Developer Program | Apple | about 8 | 99 per year |
| Google Play | Google | one time 25 | |
| **Total, base** | | **about 10 to 140** | Dominated by Cloudinary growth |

For comparison, the earlier Firebase estimate for the same scale was "some tens of dollars" for reads plus "some
hundreds" for downloads (see `docs/RELEASE.md`, running costs). The Oracle plus Cloudinary design removes the read
cost and replaces most download cost with CDN-delivered, resized images.

## 2. One-time and non-technical costs

| Item | Estimate | Comment |
| --- | --- | --- |
| Legal review of terms, privacy policy, tenancy draft, Arabic | 300 to 1,500 | Required before public launch |
| Company or freelancer registration and tax setup | varies | Needed before taking any payment |
| Payment gateway onboarding (later) | usually no setup fee, per-transaction fees | Egyptian gateways such as Paymob or Fawry; check terms |
| External penetration test (optional, recommended before payments) | 1,000 to 5,000 | Internal checklist first |
| Design assets and store screenshots | 0 to 500 | |
| Marketing for first campus (posters, student ambassadors) | 200 to 1,000 | Biggest lever for supply |

## 3. Cost levers

- **Images:** upload at 1600 px maximum, deliver 400 or 800 px with `f_auto,q_auto`; lazy load; cache on device.
  Limit photos to 12 per listing and 8 MB per file before compression. If Cloudinary becomes the main cost, store
  originals in Oracle Object Storage and serve through Cloudflare with a small resizing worker.
- **Database:** indexes first, then Redis caching of home feed and listing pages (30 minutes, invalidated on write).
  Nothing is billed per read anymore, so the old read-saving design (small pages and caps) stays only for latency.
- **Compute:** one API process per OCPU, queue heavy jobs, no scheduled job doing full scans; use partial indexes.
- **Email:** send the code only on demand, one resend per minute, daily cap per account.
- **Maps and routes:** cache routes per listing and university for a long time; consider a self-hosted OSRM only if
  traffic needs it (it is heavy on memory).
- **Reclaim and capacity risk on Oracle:** the free ARM allowance can be unavailable in a region at creation time and
  idle instances can be reclaimed. Mitigations: create both VMs early, keep CPU above the idle threshold with real
  workloads, take backups off the VM, and move to pay-as-you-go (small monthly cost) before public launch to avoid
  reclaim. This is the one place where paying a little buys a lot of safety.

## 4. Break-even and revenue sketch

Assumptions to be replaced by beta data: 10,000 students, 1,500 active landlords, 4 percent of landlords buy a
featured week each month at an example price of 150 EGP. That is 60 purchases, 9,000 EGP, roughly 180 to 190 USD
a month at 48 to 50 EGP per USD (check the rate). This covers the base cost with room. Revenue grows with landlords
more than with students, so supply-side sales matter most.

| Scenario | Landlords paying | Price (EGP) | Monthly revenue (EGP) |
| --- | --- | --- | --- |
| Slow | 20 | 100 | 2,000 |
| Base | 60 | 150 | 9,000 |
| Good | 150 | 200 | 30,000 |

## 5. Barriers to entry we can raise (making it hard for a competitor)

1. **Verified supply.** Documents-checked landlords and inspected listings (existing admin flow). Competitors on
   social media groups cannot offer this cheaply.
2. **Student trust data.** Reviews only from real stays; verified student badges tied to university emails. Hard
   to copy without the stay data.
3. **Campus-by-campus density.** Win one university completely (listings, ambassadors, partnerships with student
   unions) before opening the next.
4. **Arabic-first, Egypt-specific product.** Arabic search and RTL, walking time to campus, Egyptian price range,
   house rules and gender policies.
5. **Network effects in chat and reply time.** Fast landlord replies become a ranking signal; landlords who reply
   fast get more bookings, so they stay.
6. **Switching costs for landlords.** Their reviews, analytics history, verification and reputation live in the app.
7. **Data advantage.** Local rent index per area and university (the price guide), published to the press.
8. **Integrations.** University housing offices, student unions, local banks or wallets for deposits.
9. **Safety brand.** Open reporting stats, fast moderation times, clear scam warnings.

## 6. Barriers to entry for our users (lower them)

For students:
- Free, no listing fees, search without an account (read-only browse), sign-up with Google or email in under a minute.
- Arabic and English from the first screen; no phone number needed.
- Verified Student badge is optional, not a gate for browsing.

For landlords:
- Fast listing creation: photo first, address from map pin, price and rooms only; save as draft; CSV or copy of an
  earlier listing.
- Free for the first listing or first months; payment only for boosts.
- WhatsApp-style simplicity in chat; notifications by push and email.
- Verification explained plainly (what, why, when deleted) with a clear time to approval.
- Onboarding help in Arabic: short videos or an ambassador visit in the pilot.

For the business (hard parts to reduce):
- Chicken and egg: seed 100 to 200 listings by visiting landlords and importing from existing groups with permission
  before students are invited.
- Trust: start with admin-inspected listings and publish the checklist.
- Compliance: register with the data protection authority if required, publish a privacy policy, name a contact.
- Payments: delay until reputation exists; pay for boosts by bank transfer or wallet first.

## 7. Decisions to revisit with data

| Question | Trigger |
| --- | --- |
| Move off Cloudinary free plan or self-host images | Credits above 70 percent for two weeks |
| Add a third node or read replica | CPU over 60 percent sustained or p95 above target |
| Pay-as-you-go on Oracle | Before public launch, or at the first reclaim warning |
| Add payments | Stable v1, legal entity ready, more than 500 monthly requests |
| Open a second university | First university above 30 percent of students listing-aware and 80 percent of target listings |
