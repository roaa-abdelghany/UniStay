# F11. Six-digit code after sign up

Read [README.md](README.md) and the "For every card" section of [finish.md](finish.md) first. Earlier work is in
the tree, uncommitted. Keep it.

## The owner's request

After sign up, an animated screen appears to enter a 6-digit one-time code. Pasting the code must not put
everything into the first box: pasting after some digits are typed carries on and fills the rest.

The code is sent by **email** and, when right, verifies the account's email address. The security rules already
rely on `email_verified`, so nothing in them changes for verified accounts.

## Server

1. Callable `sendEmailCode`: signed-in account with an unverified email. A cryptographically random 6-digit
   code; only a salted hash is stored, in `emailCodes/{uid}` (no client access), with a 10 minute expiry and the
   address it was sent to. At most one a minute and five an hour per account, and a cap per day. A new code
   replaces the old one.
2. Callable `confirmEmailCode`: at most 5 wrong tries per code, then it is dead; constant-time comparison;
   expiry; the address must still be the account's. On success set `emailVerified` with the Admin SDK and delete
   the record. Safe against parallel guesses (transaction).
3. Sending: no new package. One small mailer module that calls a transactional email HTTPS API (Brevo's
   `POST https://api.brevo.com/v3/smtp/email`) with the secret `BREVO_API_KEY` and a sender address
   `MAIL_FROM`. The owner creates the account and sets both; never write a key into the code. English and Arabic
   message. When it is not configured, `sendEmailCode` says so and the app falls back to the existing
   verification link flow, so sign up never gets stuck.
4. Local testing: only when `FUNCTIONS_EMULATOR` is `true` **and** the project id starts with `demo-`, nothing is
   sent and the response carries the code; the app shows it as a clearly marked test hint, only in a
   `USE_EMULATORS` build. Test that this cannot happen otherwise.
5. Account deletion removes the record. Collections list, rules (explicit deny), tests, HANDOVER, RELEASE (the
   owner's steps and the function secrets) and TESTING.

## Screen

Shown after email and password sign up in the student and landlord apps (Google accounts are already verified).
Also reachable from the existing "verify your email" banner. "Do this later" leads on as sign up does today, and
"Send me a link instead" keeps the old way.

1. Six boxes, always left to right (also in Arabic), numeric keyboard, one-time-code autofill, Arabic digits
   accepted, anything else ignored.
2. Typing moves on; backspace goes back; tapping a box moves there to correct it.
3. Paste (keyboard, long-press menu, browser Ctrl+V, a Paste button):
   - A paste holding exactly one 6-digit code fills all six boxes from the first, whatever was typed.
   - Fewer digits fill from the current box onwards; digits beyond the sixth are dropped.
   - Spaces, dashes and surrounding words are ignored (`123 456`, `Your code is 123456`).
4. Full code submits by itself, once. Clear states: checking, wrong code (with tries left), expired, too many
   tries, no connection. Resend with a visible countdown.
5. Motion: staggered entrance, the active box highlighted with a blinking caret, digits popping in (a pasted code
   cascades across the boxes), a shake on a wrong code, a drawn check mark on success before moving on. All off
   with reduced motion.
6. Screen-reader label and announcements, 48 px targets, no overflow at 360 px or 200% text, light and dark,
   English and Arabic.

Done when tests cover every paste case above (including paste after three typed digits, both a full code and the
remaining three), backspace, tap-to-correct, one submission only, each error state, resend, reduced motion, and
the server limits and refusals.
