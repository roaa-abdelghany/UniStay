# Landlord app: gaps, bad logic and options

Read from `apps/landlord_mobile` (dashboard, My Properties, Requests, listing form, analytics, router) and the shared widgets it uses. Nothing here was run against real data. Items marked **[verified]** were read in code; the rest are judgement.

## 1. Logic problems found in code

| # | Severity | Problem | Where | Option |
|---|---|---|---|---|
| A1 | High | "Mark available" sets beds to **1** when none are free, a guess. A listing with 3 free beds shows "1 bed". **[verified]** | `dashboard_screens.dart:379` | Ask "how many beds are free?" in a small sheet (default: the listing's bed count). |
| A2 | High | Reject has no reason and no message. The student only sees "Rejected". Accept sends nothing personal either. **[verified]** | `dashboard_screens.dart:685,955` | Optional reason chips (Full, Date not possible, Other) + short note, sent to the student. |
| A3 | Med | Two pending requests for the same slot can both be answered. First accepted wins; the second only learns it on accept. | analysis L-series, `booking_screens` | Show "another request holds this slot" on the card; offer "suggest another time". |
| A4 | Med | The student's phone shows on every request card, pending or not, as plain text (not tappable). **[verified]** | `dashboard_screens.dart:842` | Decide: show only after accept, and make it tappable (call / WhatsApp). |
| A5 | Med | Free-from date is only set in the full listing form. A landlord whose beds free up next month must open the whole form. | `property_form_screen.dart` | Quick editor on the listing card: beds free + free-from date. |
| A6 | Med | Dashboard counts only; no "today" view of upcoming accepted visits or what needs answering first. | `dashboard_screens.dart` | "Today and next 7 days" card + oldest waiting request. |
| A7 | Low | Pending-request count hides blocked students, but the stat shows "..." while blocks load. | `dashboard_screens.dart:56` | Fine; keep. |
| A8 | Low | Delete lives in a menu and is refused for reviewed listings with a dialog; no "archive / hide". | `dashboard_screens.dart:406` | Hide (pause) listing without deleting. |

## 2. Missing features (landlord side)

1. **Tenants and stays.** No list of who lives in which listing, no move-in / move-out dates. This is also what automatic bed release at stay end needs (master plan M3).
2. **Duplicate a listing.** Landlords with several similar rooms retype everything.
3. **Photo order and cover photo.** The form adds and removes photos only; the first uploaded is the cover.
4. **Save as draft.** A long form is lost if the landlord leaves before the pin and photos are done.
5. **Reply templates in chat** ("Visit confirmed, address is...", "Still available").
6. **Visit slots and blackout days** the landlord sets (six fixed slots today).
7. **Per-bed / per-room pricing** (one rent per listing today).
8. **Rent and deposit tracking** (who paid, when). Out of scope until payments are decided.
9. **Better insight.** Analytics show views, saves, request rates and reply time per listing; nothing says what to fix ("no pin", "3 photos", "rent above area median").
10. **Landlord WhatsApp to students** from a request card.

## 3. Suggested order

1. Quick fixes: A1, A2, A4, A5.
2. Dashboard "today" card (A6) and tappable student contact.
3. Duplicate listing, photo order, draft.
4. Tenants and stays, then bed release (needs the data model decision).
5. Slots and per-bed pricing (bigger model changes).

## 4. Status (decisions made with the owner)

Built, tested, not yet committed: A1 (beds asked when marking available), A5 (Beds & dates editor in the listing menu), A4 (student phone only after accept, with Call and WhatsApp), A2 (reject reason chips and note, shown on the student's request card).
Decided for later: tenants and stays (with bed release, master plan M3).
Built after that, not yet committed: A6 (Today and next 7 days card on the dashboard; needs the new bookings index in firestore.indexes.json deployed).
Built, not yet committed: A8 (pause / resume a listing from its menu; completely hidden from students, no new requests, existing requests go on, manual resume).
Open: A3 (slot conflict hint) (hide a listing), the unchosen features in section 2.
Known limits: the student phone is hidden in the app only; the booking document still carries it. The reject reason is not yet in the student's push/notice text, only on the request card.
