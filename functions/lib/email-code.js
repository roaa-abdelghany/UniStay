'use strict';

// The six-digit code that verifies an account's email address.
//
// emailCodes/{uid} holds the one live code of an account: a salted hash, the address it was sent to,
// its end and the wrong tries made on it. emailCodeLimits/ holds when codes were asked for: per
// account (uid_...), per address (to_..., so that deleting an account and creating it again does not
// start afresh) and for the whole project (all). No client reads or writes either collection.
//
// Everything the caller controls is the typed code and the language of the email. The address is
// always the one Firebase Auth holds for the signed-in account, never one from the request or from
// the (possibly stale) token.

const crypto = require('node:crypto');
const { HttpsError } = require('firebase-functions/v2/https');

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

const CODE_LENGTH = 6;
const TTL_MS = 10 * MINUTE;
const MAX_TRIES = 5;
/** How long a right code stays taken while the account is being marked, should that run die. */
const CLAIM_MS = MINUTE;

/** The most codes an account, and an address, may be sent: in any such stretch of time. */
const SEND_LIMITS = [
  { ms: MINUTE, max: 1 },
  { ms: HOUR, max: 5 },
  { ms: DAY, max: 10 },
];

/** The most codes the whole project sends in a day, unless EMAIL_DAILY_CAP says otherwise. */
const DAILY_CAP = 450;
const GLOBAL_LIMIT = 'emailCodeLimits/all';

const codePath = (uid) => `emailCodes/${uid}`;
const accountLimitPath = (uid) => `emailCodeLimits/uid_${uid}`;

/** One inbox, one key: the case, a "+tag" and Gmail's dots do not make another address. */
function addressKey(email) {
  const lower = String(email).trim().toLowerCase();
  const at = lower.lastIndexOf('@');
  let local = lower.slice(0, at).split('+')[0];
  let domain = lower.slice(at + 1);
  if (domain === 'googlemail.com') domain = 'gmail.com';
  if (domain === 'gmail.com') local = local.replaceAll('.', '');
  return crypto.createHash('sha256').update(`${local}@${domain}`).digest('hex');
}

const addressLimitPath = (email) => `emailCodeLimits/to_${addressKey(email)}`;

// ---------------------------------------------------------------- the local test mode

function configProject(config) {
  try {
    return JSON.parse(config || '{}').projectId;
  } catch {
    // Unreadable: no project is named, and the caller treats that as not a demo one.
    return 'unreadable';
  }
}

/** Whether every project id the environment names is a `demo-` one, and there is at least one. */
function isDemoProject(env) {
  const ids = [env.GCLOUD_PROJECT, env.GCP_PROJECT, configProject(env.FIREBASE_CONFIG)].filter(Boolean);
  return ids.length > 0 && ids.every((id) => typeof id === 'string' && id.startsWith('demo-'));
}

/**
 * The only case in which nothing is sent and the answer carries the code: the Functions emulator
 * running a demo project, which exists nowhere but on this computer.
 */
const isTestMode = (env) => env.FUNCTIONS_EMULATOR === 'true' && isDemoProject(env);

// ---------------------------------------------------------------- pure parts

/** Six digits, every value as likely as any other. */
const newCode = () => String(crypto.randomInt(0, 10 ** CODE_LENGTH)).padStart(CODE_LENGTH, '0');

const hashCode = (code, salt) => crypto.createHmac('sha256', salt).update(code).digest('hex');

/** Whether `code` is the record's, in time that does not depend on how close it is. */
function matches(record, code) {
  if (typeof record.hash !== 'string' || typeof record.salt !== 'string') return false;
  const expected = Buffer.from(record.hash, 'hex');
  const given = Buffer.from(hashCode(code, record.salt), 'hex');
  return expected.length === given.length && crypto.timingSafeEqual(expected, given);
}

/** The times of the last day among `sends`. */
const recentSends = (sends, now) =>
  (Array.isArray(sends) ? sends : []).filter((t) => typeof t === 'number' && t > now - DAY);

/** How long, in ms, until one more code may be sent after `sends`; 0 when one may go now. */
function waitFor(sends, now) {
  const recent = recentSends(sends, now).sort((a, b) => a - b);
  let wait = 0;
  for (const { ms, max } of SEND_LIMITS) {
    const within = recent.filter((t) => t > now - ms);
    if (within.length >= max) wait = Math.max(wait, within[within.length - max] + ms - now);
  }
  return wait;
}

const seconds = (ms) => Math.ceil(ms / 1000);

/** The project's sends by hour, keeping the last 24 hours (so a day is never counted short). */
function recentHours(hours, now) {
  const first = Math.floor(now / HOUR) - 23;
  return Object.fromEntries(
    Object.entries(hours || {}).filter(([hour, n]) => Number(hour) >= first && Number.isInteger(n)),
  );
}

function dailyCap(env) {
  const raw = String(env.EMAIL_DAILY_CAP ?? '').trim();
  return /^\d{1,7}$/.test(raw) ? Number(raw) : DAILY_CAP;
}

const isLive = (record, email, now) =>
  Boolean(record) &&
  record.email === email &&
  typeof record.hash === 'string' &&
  now < record.expiresAt &&
  record.tries < MAX_TRIES;

// ---------------------------------------------------------------- the two calls

/** The signed-in account as Firebase Auth holds it now. */
async function account(auth, uid) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
  let user;
  try {
    user = await auth.getUser(uid);
  } catch (err) {
    if (err?.code === 'auth/user-not-found') throw new HttpsError('unauthenticated', 'Sign in first.');
    throw err;
  }
  if (user.disabled) throw new HttpsError('permission-denied', 'This account is disabled.');
  return user;
}

/**
 * Sends the account a new code, which replaces any earlier one. Without `fresh`, a code that is
 * still good is left as it is and nothing is sent.
 *
 * `loadMailer()` gives `{ sendCode({ to, code, language }) }`, or null when no sender is set up; it
 * is called only when an email is really to be sent.
 *
 * Resolves to `{ status }`:
 *  - `sent`: `retryAfter` and `expiresIn` in seconds; `existing` when nothing new was sent; and
 *    `testCode` in the test mode only.
 *  - `wait`: asked too often. `retryAfter`, and `hasCode` when an earlier code still works.
 *  - `unavailable`: no sender is set up, or the project has sent all it may today.
 *  - `failed`: the email could not be sent.
 *  - `verified`: the address is verified already.
 */
async function sendCode({ db, auth, env, loadMailer, logger, clock = Date.now }, { uid, data }) {
  const user = await account(auth, uid);
  if (user.emailVerified) {
    await db.doc(codePath(uid)).delete();
    return { status: 'verified' };
  }
  const email = user.email;
  if (!email) throw new HttpsError('failed-precondition', 'This account has no email address.');

  const testMode = isTestMode(env);
  let mailer = null;
  if (!testMode) {
    mailer = await loadMailer();
    if (!mailer) return { status: 'unavailable' };
  }

  const fresh = data?.fresh === true;
  const language = data?.language === 'ar' ? 'ar' : 'en';
  const codeRef = db.doc(codePath(uid));
  const limitRefs = [db.doc(accountLimitPath(uid)), db.doc(addressLimitPath(email))];
  const allRef = db.doc(GLOBAL_LIMIT);
  const code = newCode();
  const salt = crypto.randomBytes(16).toString('hex');
  const hash = hashCode(code, salt);

  // Everything is decided and reserved in one transaction, so that calls made at once cannot all
  // pass a limit.
  const decided = await db.runTransaction(async (tx) => {
    const now = clock();
    const [record, all, ...limits] = await Promise.all([codeRef, allRef, ...limitRefs].map((r) => tx.get(r)));
    const live = isLive(record.data(), email, now);
    const sends = limits.map((l) => recentSends(l.get('sends'), now));
    const wait = Math.max(...sends.map((s) => waitFor(s, now)));
    if (!fresh && live) {
      return {
        answer: {
          status: 'sent',
          existing: true,
          retryAfter: seconds(wait),
          expiresIn: seconds(record.get('expiresAt') - now),
        },
      };
    }
    if (wait > 0) return { answer: { status: 'wait', retryAfter: seconds(wait), hasCode: live } };

    const hours = recentHours(all.get('hours'), now);
    const sentToday = Object.values(hours).reduce((a, b) => a + b, 0);
    if (sentToday >= dailyCap(env)) return { answer: { status: 'unavailable' }, capped: true };

    const hour = String(Math.floor(now / HOUR));
    hours[hour] = (hours[hour] || 0) + 1;
    tx.set(allRef, { hours, purgeAt: now + DAY + HOUR });
    limitRefs.forEach((ref, i) => tx.set(ref, { sends: [...sends[i], now], purgeAt: now + DAY }));
    tx.set(codeRef, {
      email,
      salt,
      hash,
      createdAt: now,
      expiresAt: now + TTL_MS,
      tries: 0,
      purgeAt: now + TTL_MS,
    });
    return { retryAfter: seconds(Math.max(...sends.map((s) => waitFor([...s, now], now)))) };
  });

  if (decided.capped) logger.warn('email code: the daily send cap is reached', { cap: dailyCap(env) });
  if (decided.answer) return decided.answer;

  const sent = { status: 'sent', retryAfter: decided.retryAfter, expiresIn: seconds(TTL_MS) };
  if (testMode) return { ...sent, testCode: code };

  try {
    await mailer.sendCode({ to: email, code, language });
  } catch (err) {
    // Only where it failed and the server's number: never the address, the code or the password.
    logger.error('email code: not sent', { uid, stage: err?.stage, reply: err?.reply });
    // A code that surely did not leave is removed. One that may have left stays usable.
    if (!err?.mayHaveSent) await removeIfSame(db, codeRef, hash);
    return { status: 'failed', retryAfter: decided.retryAfter };
  }
  return sent;
}

/** Removes the record only while it still holds the code with `hash`. */
function removeIfSame(db, ref, hash) {
  return db.runTransaction(async (tx) => {
    if ((await tx.get(ref)).get('hash') === hash) tx.delete(ref);
  });
}

/**
 * Checks the typed code and, when it is right, marks the account's address verified.
 *
 * Resolves to `{ status }`: `verified`, `wrong` (with `triesLeft`), `expired` (no code that could
 * be right: none, too old, or for another address) or `tooMany` (this code is dead).
 *
 * The code is judged inside a transaction that counts a wrong one before the answer leaves, so
 * guesses made at once are counted one by one. A right code is taken by exactly one call.
 */
async function confirmCode({ db, auth, logger, clock = Date.now }, { uid, data }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
  const code = data?.code;
  // Refused before anything is counted: this is no guess.
  if (typeof code !== 'string' || !/^[0-9]{6}$/.test(code)) {
    throw new HttpsError('invalid-argument', 'The code is six digits.');
  }
  const user = await account(auth, uid);
  const ref = db.doc(codePath(uid));
  if (user.emailVerified) {
    await ref.delete();
    return { status: 'verified' };
  }
  const email = user.email;
  if (!email) throw new HttpsError('failed-precondition', 'This account has no email address.');

  const judged = await db.runTransaction(async (tx) => {
    const now = clock();
    const snap = await tx.get(ref);
    const record = snap.data();
    if (!record) return { status: 'expired' };
    if (record.email !== email || !(now < record.expiresAt)) {
      tx.delete(ref);
      return { status: 'expired' };
    }
    if (record.tries >= MAX_TRIES) return { status: 'tooMany' };
    // Another call has the right code and is finishing: nothing is said about this one.
    if (record.claimedAt && now - record.claimedAt < CLAIM_MS) return { status: 'busy' };
    if (!matches(record, code)) {
      const tries = (Number(record.tries) || 0) + 1;
      const dead = tries >= MAX_TRIES;
      // A dead code keeps no hash: nothing is left to match.
      const { hash, ...rest } = record;
      tx.set(ref, dead ? { ...rest, tries } : { ...record, tries });
      return dead ? { status: 'tooMany' } : { status: 'wrong', triesLeft: MAX_TRIES - tries };
    }
    tx.set(ref, { ...record, claimedAt: now });
    return { status: 'right', hash: record.hash };
  });

  if (judged.status === 'busy') throw new HttpsError('aborted', 'Please try again.');
  if (judged.status !== 'right') return judged;

  try {
    // The address is set together with the mark: should the account have changed its address a
    // moment ago, the mark still goes only with the address the code was sent to. (The same address
    // as before changes nothing else, so the account stays signed in.)
    await auth.updateUser(uid, { email, emailVerified: true });
  } catch (err) {
    logger.error('email code: the account could not be marked', { uid, code: err?.code });
    // The code is given back, so that it can be entered again.
    await db.runTransaction(async (tx) => {
      const current = (await tx.get(ref)).data();
      if (current?.hash !== judged.hash) return;
      const { claimedAt, ...rest } = current;
      tx.set(ref, rest);
    });
    throw new HttpsError('unavailable', 'Please try again.');
  }
  await ref.delete();
  return { status: 'verified' };
}

// ---------------------------------------------------------------- cleanup

/** What goes with a deleted account. The limit kept under the address's hash ends by itself. */
async function removeEmailCode(db, uid) {
  await db.doc(codePath(uid)).delete();
  await db.doc(accountLimitPath(uid)).delete();
}

/**
 * Removes codes that have ended and limits that no longer count (run daily). A document written
 * after it was read stays.
 */
async function sweepEmailCodes(db, now) {
  for (const name of ['emailCodes', 'emailCodeLimits']) {
    const due = db.collection(name).where('purgeAt', '<=', now).limit(500);
    for (;;) {
      const { docs } = await due.get();
      let removed = 0;
      for (const d of docs) {
        try {
          await d.ref.delete({ lastUpdateTime: d.updateTime });
          removed += 1;
        } catch (err) {
          if (err.code !== 9) throw err; // FAILED_PRECONDITION: written again just now
        }
      }
      if (docs.length < 500 || removed === 0) break;
    }
  }
}

module.exports = {
  CODE_LENGTH,
  TTL_MS,
  MAX_TRIES,
  CLAIM_MS,
  SEND_LIMITS,
  DAILY_CAP,
  isDemoProject,
  isTestMode,
  newCode,
  hashCode,
  matches,
  waitFor,
  recentHours,
  dailyCap,
  addressKey,
  sendCode,
  confirmCode,
  removeEmailCode,
  sweepEmailCodes,
};
