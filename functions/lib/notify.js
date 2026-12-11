'use strict';

const { getAuth } = require('firebase-admin/auth');
const { Timestamp } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const logger = require('firebase-functions/logger');
const { render, TYPE_FOR_CODE, noticeTarget, stringArgs, language } = require('./messages');
const { safeId } = require('./events');

// These say the token itself is dead.
const STALE_TOKEN_ERRORS = [
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
];
// This one can also mean the message was refused, so it only counts against a token when the
// same message was accepted for another one.
const AMBIGUOUS_TOKEN_ERROR = 'messaging/invalid-argument';
// Pushes go to the most recently registered devices only.
const MAX_DEVICES = 20;
// How long an inbox entry stays: firestore.indexes.json deletes it once its expireAt has passed.
const NOTICE_TTL_MS = 90 * 24 * 60 * 60 * 1000;

/**
 * Splits the device records of `uid` into those registered under a sign-in that is still good and
 * those to remove. A disabled or deleted account has no good one, and a password reset or token
 * revocation ends the ones made before it. Throws when the account cannot be looked up.
 */
async function checkDevices(uid, docs) {
  let account = null;
  try {
    account = await getAuth().getUser(uid);
  } catch (err) {
    if (!err || err.code !== 'auth/user-not-found') throw err;
  }
  const since = account && account.tokensValidAfterTime ? Date.parse(account.tokensValidAfterTime) : 0;
  const live = [];
  const dead = [];
  for (const d of docs) {
    const authTime = d.get('authTime');
    const good =
      account !== null && !account.disabled && Number.isInteger(authTime) && authTime * 1000 >= since;
    (good ? live : dead).push(d);
  }
  return { live, dead };
}

/**
 * Sends a push to the MAX_DEVICES newest devices of `uid`, unless the user turned push off.
 * `textFor(lang)` returns { title, body } in the recipient's language. `target` ({ kind, id }) is
 * what a tap opens; it travels as strings with the recipient's id, so that no other account opens it.
 * Stale tokens are removed. In the emulator the push is logged instead of sent.
 */
async function pushTo(db, uid, textFor, target) {
  const userSnap = await db.doc(`users/${uid}`).get();
  if (!userSnap.exists) return;
  const user = userSnap.data();
  if (user.pushEnabled === false) return;
  const devices = await db
    .collection(`users/${uid}/devices`)
    .orderBy('updatedAt', 'desc')
    .limit(MAX_DEVICES)
    .select('token', 'authTime')
    .get();
  if (devices.docs.length === 0) return;
  let checked;
  try {
    checked = await checkDevices(uid, devices.docs);
  } catch (err) {
    // Not knowing, send nothing and keep the records.
    logger.error('push skipped: account lookup failed', { uid, message: err && err.message });
    return;
  }
  await Promise.all(checked.dead.map((d) => db.doc(`users/${uid}/devices/${d.id}`).delete()));
  const tokens = checked.live.map((d) => d.get('token') || d.id).filter(Boolean);
  if (tokens.length === 0) return;
  const { title, body } = textFor(language(user.language));
  const data = target ? stringArgs({ ...target, uid }) : undefined;
  if (process.env.FUNCTIONS_EMULATOR) {
    logger.info('push (emulator, not sent)', { uid, title, tokens: tokens.length, data });
    return;
  }
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    ...(data ? { data } : {}),
  });
  const stale = [];
  res.responses.forEach((r, i) => {
    if (r.success || !r.error) return;
    const { code } = r.error;
    if (STALE_TOKEN_ERRORS.includes(code) || (code === AMBIGUOUS_TOKEN_ERROR && res.successCount > 0)) {
      stale.push(tokens[i]);
    }
  });
  await Promise.all(stale.map((t) => db.doc(`users/${uid}/devices/${t}`).delete()));
}

/** The inbox entry of a notice. Stored title/body are English. */
function inboxEntry(code, args = {}, bookingId) {
  const english = render(code, args, 'en');
  const now = Date.now();
  const entry = {
    title: english.title,
    body: english.body,
    type: TYPE_FOR_CODE[code],
    read: false,
    createdAt: now,
    expireAt: Timestamp.fromMillis(now + NOTICE_TTL_MS),
    code,
    args: stringArgs(args),
  };
  if (bookingId) entry.bookingId = bookingId;
  return entry;
}

/** The push of a notice, in the recipient's language. A failure is only logged. */
async function pushNotice(db, uid, code, args = {}, bookingId) {
  try {
    await pushTo(db, uid, (lang) => render(code, args, lang), noticeTarget(code, bookingId));
  } catch (err) {
    logger.error('push failed', { uid, code, message: err && err.message });
  }
}

/**
 * Writes the inbox entry (idempotent: the id comes from the triggering event, so a retried
 * event finds it and stops) and then sends the push.
 */
async function notify(db, { uid, eventId, code, args = {}, bookingId }) {
  const id = safeId(eventId);
  const entry = inboxEntry(code, args, bookingId);
  // The profile check and the write are one transaction, so a profile deleted in between gets no entry.
  const written = await db.runTransaction(async (tx) => {
    const profile = await tx.get(db.doc(`users/${uid}`));
    // A deleted account gets no inbox entry: one written now would outlive the profile it belongs to.
    if (!profile.exists) return false;
    const ref = db.doc(`users/${uid}/notifications/${id}`);
    // Already written: this event was handled before, so nothing more is sent.
    if ((await tx.get(ref)).exists) return false;
    tx.create(ref, entry);
    return true;
  });
  if (!written) return;
  await pushNotice(db, uid, code, args, bookingId);
}

module.exports = { notify, inboxEntry, pushNotice, pushTo, safeId, MAX_DEVICES, NOTICE_TTL_MS };
