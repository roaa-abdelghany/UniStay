'use strict';

// Warns the reviewer of a phone number or a document used by more than one account. Written only
// here:
//
//   identityKeys/{key} {accounts: [uid]}   who holds a fingerprint (no client reads it). A key is
//       phone_<SHA-256 of the account's normalised phone number>, held by an account with a
//       verification record for the number its profile gives now, or
//       document_<MD5 that Storage keeps of a submitted file, in hex>, held from the submission on.
//       A key holds no number, file or readable value, and a document's key outlives its file.
//   verificationFlags/{uid} {samePhone: [uid], sameDocument: [uid]}   the other accounts holding
//       one of this account's keys (read by administrators). Removed when both lists are empty. A
//       list names LISTED accounts at most, those that came to a key first; samePhoneMore or
//       sameDocumentMore (true, absent otherwise) says there are more.
//
// An account leaves all its keys when it is deleted. The flags inform; nothing is refused.
//
// Keys are changed, and each account's flags worked out, in transactions that follow the records as
// stored, so every call is safe to repeat, to run late and to run beside another.
//
// One run works out REFRESH_LIMIT accounts' flags at most, however many share a key: since the lists
// keep to the first accounts of a key, one that joins or leaves changes few of them. Warnings that
// name an account it no longer shares anything with are done first, and while some are left the run
// says so (pending), for the caller to run it again.

const { createHash } = require('node:crypto');
const { isDeepStrictEqual } = require('node:util');
const { chunk } = require('./account');
const { foldText } = require('./text');

const PHONE = 'phone_';
const DOCUMENT = 'document_';
const FOLDER = 'verification_docs';
// Shorter is no phone number, longer more than one (E.164 allows 15 digits).
const MIN_DIGITS = 8;
const MAX_DIGITS = 15;
// The most accounts a warning of one kind names.
const LISTED = 20;
// The most accounts whose flags one run works out.
const REFRESH_LIMIT = 100;
const KINDS = [
  [PHONE, 'samePhone'],
  [DOCUMENT, 'sameDocument'],
];

/** An account id is used in paths: one segment. */
const isId = (id) => typeof id === 'string' && id !== '' && !id.includes('/');

// ---------------------------------------------------------------- keys

/**
 * One spelling of a phone number, as the country code and number in western digits; '' when the text
 * holds no number to compare. An Egyptian number is the same written 010..., +20 10..., 0020 10...,
 * 2010... or 10..., in western or Arabic digits, however it is spaced.
 */
function normalisePhone(phone) {
  if (typeof phone !== 'string') return '';
  // foldText turns Arabic digits into western ones; NFKC does the same for full-width ones.
  const written = foldText(phone.normalize('NFKC')).replace(/[^0-9+]/g, '');
  let digits = written.replaceAll('+', '');
  let international = written.startsWith('+');
  if (digits.startsWith('00')) {
    digits = digits.slice(2);
    international = true;
  }
  let egyptian = null; // the number without Egypt's country code
  if (digits.startsWith('20') && (international || digits.length === 12)) egyptian = digits.slice(2);
  // A national number: no country code begins with 0.
  else if (digits.startsWith('0')) egyptian = digits;
  // A mobile number written without its 0.
  else if (!international && /^1[0-9]{9}$/.test(digits)) egyptian = digits;
  // The national 0 is dropped, also where it is written after the country code.
  if (egyptian !== null) digits = `20${egyptian.replace(/^0+/, '')}`;
  return digits.length >= MIN_DIGITS && digits.length <= MAX_DIGITS ? digits : '';
}

/**
 * Whether a write to a profile (its snapshots before and after) left the phone number the same one,
 * however it is written: its fingerprint then stays. A new or removed profile did not.
 */
const samePhoneNumber = ({ before, after }) =>
  before.exists && after.exists && normalisePhone(before.get('phone')) === normalisePhone(after.get('phone'));

/** The key of a phone number, or null when there is none to compare. */
function phoneKey(phone) {
  const number = normalisePhone(phone);
  return number ? PHONE + createHash('sha256').update(number).digest('hex') : null;
}

/** The key of a file from the MD5 Storage gives for it (base64), or null when it gives none. */
function documentKey(md5Hash) {
  const hex = typeof md5Hash === 'string' ? Buffer.from(md5Hash, 'base64').toString('hex') : '';
  return hex.length === 32 ? DOCUMENT + hex : null;
}

/** Whose verification document the Storage file `name` is, or null when it is none. */
function documentOwner(name) {
  const parts = typeof name === 'string' ? name.split('/') : [];
  return parts.length === 3 && parts[0] === FOLDER && parts[1] !== '' && parts[2] !== '' ? parts[1] : null;
}

/**
 * The keys of the files a verification record (a snapshot) names in its account's own folder, as far
 * as they are stored. None without a bucket.
 */
async function submittedKeys(bucket, uid, record) {
  const documents = record.exists ? record.get('documents') : null;
  if (!bucket || !Array.isArray(documents)) return [];
  const keys = await Promise.all(
    documents
      .filter((path) => documentOwner(path) === uid)
      .map(async (path) => {
        try {
          const [metadata] = await bucket.file(path).getMetadata();
          return documentKey(metadata.md5Hash);
        } catch (err) {
          if (err.code === 404) return null;
          throw err;
        }
      }),
  );
  return [...new Set(keys.filter(Boolean))];
}

const keyRef = (db, key) => db.doc(`identityKeys/${key}`);
const keysHeldBy = (db, uid) => db.collection('identityKeys').where('accounts', 'array-contains', uid);

/** The phone key an account is to hold, from its profile and verification record (snapshots). */
const wantedPhoneKey = (profile, record) =>
  profile.exists && record.exists ? phoneKey(profile.get('phone')) : null;

/**
 * Brings the keys an account holds in line: the phone key of the number its profile gives now
 * (none without a verification record), and `documents` added to those it holds. A deleted account
 * leaves every key. A key nobody holds is removed. Returns, for each key the account left, the
 * accounts that still hold it.
 */
async function holdKeys(db, uid, documents) {
  return db.runTransaction(async (tx) => {
    const left = [];
    const [deleted, profile, record] = await tx.getAll(
      db.doc(`deletedAccounts/${uid}`),
      db.doc(`users/${uid}`),
      db.doc(`verifications/${uid}`),
    );
    const held = await tx.get(keysHeldBy(db, uid));
    const gone = deleted.exists;
    const phone = gone ? null : wantedPhoneKey(profile, record);
    const have = new Set(held.docs.map((d) => d.id));
    const missing = gone ? [] : [phone, ...documents].filter((key) => key && !have.has(key));
    const joined = missing.length > 0 ? await tx.getAll(...missing.map((key) => keyRef(db, key))) : [];

    for (const key of held.docs) {
      if (!gone && !(key.id.startsWith(PHONE) && key.id !== phone)) continue;
      const others = key.get('accounts').filter((id) => id !== uid);
      if (others.length > 0) tx.update(key.ref, { accounts: others });
      else tx.delete(key.ref);
      left.push(others);
    }
    for (const key of joined) {
      tx.set(key.ref, { accounts: [...(key.get('accounts') || []), uid] });
    }
    return left;
  });
}

// ---------------------------------------------------------------- flags

/** The flags of an account holding the keys `held`, each { id, accounts }. */
function flagsOf(uid, held) {
  const flags = {};
  for (const [kind, field] of KINDS) {
    const others = new Set(held.filter((key) => key.id.startsWith(kind)).flatMap((key) => key.accounts));
    others.delete(uid);
    // The first to come to a key stay listed, so that a later one changes no full list.
    flags[field] = [...others].slice(0, LISTED).sort();
    if (others.size > LISTED) flags[`${field}More`] = true;
  }
  return flags;
}

/** Writes or removes one account's flags, as the keys stand now. */
async function refreshFlags(db, uid) {
  const ref = db.doc(`verificationFlags/${uid}`);
  await db.runTransaction(async (tx) => {
    // The flags are read first, so two runs for one account take turns.
    const [flags, deleted] = await tx.getAll(ref, db.doc(`deletedAccounts/${uid}`));
    const held = await tx.get(keysHeldBy(db, uid));
    const wanted = flagsOf(
      uid,
      deleted.exists ? [] : held.docs.map((d) => ({ id: d.id, accounts: d.get('accounts') })),
    );
    if (wanted.samePhone.length === 0 && wanted.sameDocument.length === 0) {
      if (flags.exists) tx.delete(ref);
      return;
    }
    if (!(flags.exists && isDeepStrictEqual(flags.data(), wanted))) tx.set(ref, wanted);
  });
}

/**
 * Refreshes the flags that a change of `uid`'s keys can concern, REFRESH_LIMIT accounts at most: its
 * own; those that name it though it no longer shares such a key with them (the accounts it has
 * left); and those whose lists may not be full, the first accounts of the keys it holds and of those
 * it just left (`left`). The first two are found from what is stored, so a run that failed part way
 * is completed by the next. Returns whether accounts naming it wrongly are left for another run.
 */
async function refreshAround(db, uid, left) {
  const flags = db.collection('verificationFlags');
  const [held, ...naming] = await Promise.all([
    keysHeldBy(db, uid).get(),
    ...KINDS.map(([, field]) => flags.where(field, 'array-contains', uid).select().get()),
  ]);
  const stale = KINDS.flatMap(([kind], i) => {
    const sharing = new Set(held.docs.filter((d) => d.id.startsWith(kind)).flatMap((d) => d.get('accounts')));
    return naming[i].docs.map((d) => d.id).filter((id) => !sharing.has(id));
  });
  const near = [...held.docs.map((d) => d.get('accounts')), ...left]
    .flatMap((accounts) => accounts.slice(0, LISTED + 2));
  const concerned = [...new Set([uid, ...stale, ...near])];
  const now = concerned.slice(0, REFRESH_LIMIT);
  for (const group of chunk(now, 10)) {
    await Promise.all(group.map((id) => refreshFlags(db, id)));
  }
  const done = new Set(now);
  return stale.some((id) => !done.has(id));
}

/**
 * Brings the keys and flags in line with one account as it is stored now: for a new submission, a
 * changed phone number, or the account's deletion. `bucket` holds the verification documents.
 * Returns { pending }: whether warnings are left for another run. With `all` it runs until none are.
 */
async function syncIdentity(db, bucket, uid, { all = false } = {}) {
  if (!isId(uid)) return { pending: false };
  // Storage is no part of the transaction: the files are looked up first.
  const record = await db.doc(`verifications/${uid}`).get();
  const documents = await submittedKeys(bucket, uid, record);
  const left = await holdKeys(db, uid, documents);
  let pending = await refreshAround(db, uid, left);
  while (all && pending) pending = await refreshAround(db, uid, []);
  return { pending };
}

// ---------------------------------------------------------------- records from before

/**
 * Records the keys and flags of every account that has a verification record, for what was stored
 * before they were kept (scripts/backfill-visibility.js). Documents already deleted leave no key.
 * With `apply` false nothing is written. Returns how many records there are, how many keys were, or
 * would be, given to an account, and how many accounts then share one: { records, added, flagged }.
 */
async function backfillIdentity(db, bucket, { apply = true } = {}) {
  const [records, keys] = await Promise.all([
    db.collection('verifications').select().get(),
    db.collection('identityKeys').get(),
  ]);
  // key -> accounts, as they are to be afterwards.
  const holders = new Map(keys.docs.map((d) => [d.id, new Set(d.get('accounts'))]));
  let added = 0;
  for (const { id: uid } of records.docs) {
    const [record, profile, deleted] = await Promise.all(
      ['verifications', 'users', 'deletedAccounts'].map((name) => db.doc(`${name}/${uid}`).get()),
    );
    if (deleted.exists) continue;
    const phone = wantedPhoneKey(profile, record);
    for (const [key, accounts] of holders) {
      if (key.startsWith(PHONE) && key !== phone) accounts.delete(uid);
    }
    for (const key of [phone, ...(await submittedKeys(bucket, uid, record))]) {
      if (!key) continue;
      if (!holders.has(key)) holders.set(key, new Set());
      if (!holders.get(key).has(uid)) added += 1;
      holders.get(key).add(uid);
    }
    if (apply) await syncIdentity(db, bucket, uid, { all: true });
  }
  const flagged = new Set([...holders.values()].filter((a) => a.size > 1).flatMap((a) => [...a]));
  return { records: records.docs.length, added, flagged: flagged.size };
}

module.exports = {
  LISTED,
  REFRESH_LIMIT,
  samePhoneNumber,
  normalisePhone,
  phoneKey,
  documentKey,
  documentOwner,
  syncIdentity,
  backfillIdentity,
};
