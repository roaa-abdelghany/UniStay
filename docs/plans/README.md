# UniStay production plans

Decisions taken (December 2026):

| Topic | Decision |
| --- | --- |
| Backend | Full move off Firebase to Oracle Cloud: **NestJS (TypeScript) API + PostgreSQL + Redis** |
| Servers | Two Oracle Always Free ARM VMs, 2 OCPU and 12 GB in total. **A:** API + Redis. **B:** PostgreSQL + backups |
| Photos | **Cloudinary** (upload, resize, CDN) |
| Auth, realtime, push | Own JWT auth, WebSocket chat over Redis pub/sub, **FCM only to deliver push** |
| v1 scope | Core marketplace only (listings, search, map, bookings and visits, chat, reviews, verification, admin). Payments, roommate matching and My Room are after v1 |
| Timeline | About 12 weeks, one developer working with Claude |
| Scale target | Egypt, 4 universities, up to about 10,000 students in year one |
| Revenue | Free for students; landlords pay for featured listings and a verified-landlord badge |
| Security bar | OWASP ASVS Level 2 plus Egypt data protection law (Law 151 of 2020) basics |

Read in order:

1. [00-analysis.md](00-analysis.md): what the app is, its critical features, gaps and risks
2. [01-production-implementation.md](01-production-implementation.md): the rewrite, phase by phase, with exit checks
3. [02-enhancements-and-features.md](02-enhancements-and-features.md): enhancements to what exists, and new features
4. [03-security-and-tests.md](03-security-and-tests.md): threat model, controls, and the test plan
5. [04-costs-and-barriers.md](04-costs-and-barriers.md): running costs, cost levers, and how to lower the barrier to entry
6. [05-landlord-monetization.md](05-landlord-monetization.md): how landlords pay: plans, boosts, offers, manual then Paymob payments, admin controls

Figures marked *estimate* come from reading the code and public price lists, not from measurement. Prices change:
check each provider's page before committing.
