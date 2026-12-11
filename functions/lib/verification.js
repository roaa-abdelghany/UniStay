'use strict';

// The daily upkeep of verifications/{uid} (the Verification model in the apps):
//
//   - an approval whose end (expiresAt) has come is marked 'expired';
//   - identity documents, verification_docs/{uid}/, are deleted RETENTION_DAYS after the decision
//     on them. Only files created before that decision go. Nothing is removed while the record is
//     pending, and nothing uploaded since the decision, which may belong to the next submission;
//   - files no decision will ever cover (never sent, or uploaded since the decision) are deleted
//     RETENTION_DAYS after they were uploaded. A file a pending record names is never deleted.
//
// Each change is made in a transaction that has read the record, judged from what is stored then, so
// the jobs are safe to repeat and to run late, and cannot overwrite a newer decision. Storage is
// read account by account and page by page, with a limit on the time spent on one account and on
// each job, so that one large folder cannot keep the others waiting; what is left is found again by
// the next run.

const logger = require('firebase-functions/logger');
const { cairoToday } = require('./booking');
const { chunk } = require('./account');
const { inboxEntry, pushNotice } = require('./notify');

const DAY_MS = 24 * 60 * 60 * 1000;
// Verification.documentRetentionDays in the apps.
const RETENTION_DAYS = 30;
// Verification.minimumApprovalDays in the apps.
const MINIMUM_APPROVAL_DAYS = 60;
// How long after its documents fell due a record is still looked at every day (removalCandidates).
const RECHECK_DAYS = 14;
// The statuses that are a decision. A pending record is waiting for one: its files are kept.
const DECIDED = ['approved', 'rejected', 'resubmit', 'revoked', 'expired'];
const FOLDER = 'verification_docs';
const PAGE = 300; // records or folders read per page
const FILES_PER_TRANSACTION = 100;
// The longest a job spends on one account's files.
const ACCOUNT_MS = 30 * 1000;
// When each file job stops, counted from the start of the daily run (the function has 540 s).
const DECIDED_MS = 300 * 1000;
const UNSENT_MS = 450 * 1000;

/** The instant (ms) at which the Cairo day `year-10-01` begins. */
function octoberStart(year) {
  const day = `${year}-10-01`;
  // Midnight in summer time (UTC+3); were it winter time (UTC+2), that would be the day before.
  const summer = Date.UTC(year, 9, 1) - 3 * 60 * 60 * 1000;
  return cairoToday(summer) === day ? summer : summer + 60 * 60 * 1000;
}

/**
 * When an approval given at `nowMs` to an account of `role` ends, in milliseconds: for a student,
 * the start in Cairo of the next 1 October at least MINIMUM_APPROVAL_DAYS days away; for a landlord
 * 0, which is never. Verification.approvalEnd in unistay_domain is the same rule: change both.
 */
function approvalEnd(role, nowMs) {
  if (role !== 'student') return 0;
  const [year, month, day] = cairoToday(nowMs).split('-').map(Number);
  const daysLeft = (Date.UTC(year, 9, 1) - Date.UTC(year, month - 1, day)) / DAY_MS;
  return octoberStart(daysLeft < MINIMUM_APPROVAL_DAYS ? year + 1 : year);
}

/**
 * When the decision on a record (a snapshot) was made, in milliseconds; 0 when it has none.
 * reviewedAt is written by the administrator's device, whose clock may run ahead, so it is taken as
 * no later than the server's time of the record's last write. Whatever writes the record here
 * stores this value, so that its own write does not move the answer.
 */
function decidedAt(record) {
  const at = record.get('reviewedAt');
  if (!Number.isFinite(at) || at <= 0) return 0;
  return Math.min(at, record.updateTime.toMillis());
}

/** `{ reviewedAt }` where the stored value is later than the decision can have been, else `{}`. */
function clampedReview(record) {
  const at = decidedAt(record);
  return at > 0 && at < record.get('reviewedAt') ? { reviewedAt: at } : {};
}

/** Calls `handle` for every document of `query`, ordered by `field`, a page at a time. */
async function eachRecord(query, field, handle) {
  let last = null;
  for (;;) {
    let page = query.orderBy(field).limit(PAGE);
    if (last) page = page.startAfter(last);
    const { docs } = await page.get();
    for (const doc of docs) await handle(doc);
    if (docs.length < PAGE) return;
    last = docs[docs.length - 1];
  }
}

/** Runs `work` for one account; a failure is logged and counted, and the others go on. */
async function attempt(failed, uid, what, work) {
  try {
    await work();
  } catch (err) {
    logger.error(`${what} failed`, { uid, message: err && err.message });
    failed.push(uid);
  }
}

// ---------------------------------------------------------------- expiry

const isDue = (record, now) => {
  const end = record.get('expiresAt');
  return record.get('status') === 'approved' && Number.isFinite(end) && end > 0 && end <= now;
};

/**
 * Marks one approval expired if, as stored now, its end has come: status 'expired' by 'system', and
 * the inbox notice in the same transaction, so that it is written exactly once. reviewedAt stays
 * the day of the decision, so documents keep the time they had left. The push follows, once, and its
 * failure is only logged. Returns whether this call expired it.
 */
async function expireApproval(db, uid, now) {
  const ref = db.doc(`verifications/${uid}`);
  const expired = await db.runTransaction(async (tx) => {
    const [record, profile] = await tx.getAll(ref, db.doc(`users/${uid}`));
    if (!record.exists || !isDue(record, now)) return false;
    tx.update(ref, { status: 'expired', reviewedBy: 'system', ...clampedReview(record) });
    // A deleted account gets no inbox entry (lib/notify.js).
    if (profile.exists) {
      tx.set(
        db.doc(`users/${uid}/notifications/verification_expired_${record.get('expiresAt')}`),
        inboxEntry('verification_expired'),
      );
    }
    return true;
  });
  if (expired) await pushNotice(db, uid, 'verification_expired');
  return expired;
}

/** Marks every approval whose end has come. Returns { expired, failed: [uid] }. */
async function expireApprovals(db, now = Date.now()) {
  const result = { expired: 0, failed: [] };
  // Approvals only, so that those already expired are not read again (the `status`, `expiresAt`
  // index).
  const due = db
    .collection('verifications')
    .where('status', '==', 'approved')
    .where('expiresAt', '>', 0)
    .where('expiresAt', '<=', now)
    .select('status', 'expiresAt');
  await eachRecord(due, 'expiresAt', async (record) => {
    if (record.get('status') !== 'approved') return;
    await attempt(result.failed, record.id, 'expiry', async () => {
      if (await expireApproval(db, record.id, now)) result.expired += 1;
    });
  });
  return result;
}

// ---------------------------------------------------------------- document retention

/** The time of the decision when its documents are due for deletion at `now`, else 0. */
function dueDecision(record, now) {
  if (!record.exists || !DECIDED.includes(record.get('status'))) return 0;
  const at = decidedAt(record);
  return at > 0 && at <= now - RETENTION_DAYS * DAY_MS ? at : 0;
}

/** The query for one page of an account's files. */
const folderPage = (uid) => ({ prefix: `${FOLDER}/${uid}/`, autoPaginate: false, maxResults: FILES_PER_TRANSACTION });

/** The ids of the accounts that have files, without listing the files. */
async function accountFolders(bucket) {
  const found = new Set();
  let query = { prefix: `${FOLDER}/`, delimiter: '/', autoPaginate: false, maxResults: PAGE };
  while (query) {
    const [, next, response] = await bucket.getFiles(query);
    for (const prefix of response?.prefixes ?? []) found.add(prefix.slice(FOLDER.length + 1, -1));
    query = next;
  }
  return [...found];
}

/** Whether a file was created before `at`. One that does not say when was not. */
const createdBefore = (file, at) => Date.parse(file.metadata.timeCreated) < at;

/** Deletes files by the generation listed: a later file of the same name is another generation. */
async function deleteFiles(bucket, files) {
  for (const group of chunk(files, 10)) {
    await Promise.all(
      group.map((file) =>
        bucket.file(file.name, { generation: file.metadata.generation }).delete({ ignoreNotFound: true }),
      ),
    );
  }
}

/** Whether a listed document is a file in the account's own folder (an older record may only name it). */
const isOwnFile = (path, uid) => typeof path === 'string' && path.startsWith(`${FOLDER}/${uid}/`);

/** Whether the file `name` is stored: the first of the names that begin with it is the name itself. */
async function isStored(bucket, name) {
  const [files] = await bucket.getFiles({ prefix: name, autoPaginate: false, maxResults: 1 });
  return files.some((file) => file.name === name);
}

/** The record's documents without those whose file is gone; null when none is. */
async function stillThere(bucket, record, uid) {
  const documents = record.get('documents');
  if (!Array.isArray(documents)) return null;
  const kept = [];
  for (const path of documents) {
    if (!isOwnFile(path, uid) || (await isStored(bucket, path))) kept.push(path);
  }
  return kept.length < documents.length ? kept : null;
}

/**
 * Deletes the files of one account that were created before the decision on its record, when that
 * decision is RETENTION_DAYS old, then takes the files that are gone off the record's documents.
 *
 * Each page of files is dealt with in a transaction that has read the record, which holds it: a new
 * submission cannot be stored between the check and the deletions, and one stored before it makes
 * the record pending, which stops everything. Files are listed inside, and never deleted when
 * created since the decision. No page is begun after `until`. Returns how many files were deleted.
 */
async function removeDocuments(db, bucket, uid, now, { until = Infinity, clock = Date.now } = {}) {
  const ref = db.doc(`verifications/${uid}`);
  let total = 0;
  let query = folderPage(uid);
  while (query && clock() < until) {
    const { removed, next } = await db.runTransaction(async (tx) => {
      const record = await tx.get(ref);
      const decided = dueDecision(record, now);
      if (!decided) return { removed: 0, next: null };
      const [files, following] = await bucket.getFiles(query);
      const doomed = files.filter((file) => createdBefore(file, decided));
      await deleteFiles(bucket, doomed);
      // A page that lost files and had more after it is read again: they may have moved up into it.
      if (following) return { removed: doomed.length, next: doomed.length > 0 ? query : following };
      const documents = await stillThere(bucket, record, uid);
      // Only after the files: a failure before leaves the record listing them for the next run.
      if (documents) tx.update(ref, { documents, ...clampedReview(record) });
      return { removed: doomed.length, next: null };
    });
    total += removed;
    query = next;
  }
  return total;
}

/** Whether an account's folder holds a file created before `at`, as far as `until` lets it look. */
async function holdsOlder(bucket, uid, at, until, clock) {
  let query = folderPage(uid);
  while (query && clock() < until) {
    const [files, next] = await bucket.getFiles(query);
    if (files.some((file) => createdBefore(file, at))) return true;
    query = next;
  }
  return false;
}

/**
 * The records that may have documents to delete: those of the accounts with a folder (`folders`),
 * and those whose documents fell due in the last RECHECK_DAYS, whose list may still name files that
 * are gone. A settled record, with no file left, is then read no more, except on the first day of a
 * month, when every decided record is looked at, so that nothing is ever left behind. Oldest
 * decision first.
 */
async function removalCandidates(db, folders, now) {
  const found = new Map();
  const wholeSweep = cairoToday(now).endsWith('-01');
  let recent = db.collection('verifications').where('reviewedAt', '>', 0);
  if (!wholeSweep) {
    recent = recent
      .where('reviewedAt', '>=', now - (RETENTION_DAYS + RECHECK_DAYS) * DAY_MS)
      .where('reviewedAt', '<=', now - RETENTION_DAYS * DAY_MS);
  }
  await eachRecord(recent.select('status', 'reviewedAt', 'documents'), 'reviewedAt', async (record) => {
    found.set(record.id, record);
  });
  for (const group of chunk([...folders].filter((uid) => !found.has(uid)), 100)) {
    const records = await Promise.all(group.map((uid) => db.doc(`verifications/${uid}`).get()));
    for (const record of records) if (record.exists) found.set(record.id, record);
  }
  return [...found.values()].sort((a, b) => (a.get('reviewedAt') || 0) - (b.get('reviewedAt') || 0));
}

/**
 * Deletes the documents of every decision old enough, an account at a time, each for no longer than
 * `accountMs` and none after `until`. `beforeRemoval(uid)` runs for an account before any of its
 * files goes; if it fails, the files stay for the next run. Returns { accounts, files,
 * failed: [uid] }.
 */
async function removeOldDocuments(db, bucket, now = Date.now(), beforeRemoval = async () => {}, {
  until = Infinity, accountMs = ACCOUNT_MS, clock = Date.now,
} = {}) {
  const result = { accounts: 0, files: 0, failed: [] };
  // Which accounts have files, to leave alone those with nothing to do. It decides no deletion:
  // removeDocuments looks again.
  const folders = new Set(await accountFolders(bucket));
  let waiting = 0;
  for (const record of await removalCandidates(db, folders, now)) {
    const at = dueDecision(record, now);
    if (!at) continue;
    const uid = record.id;
    if (clock() >= until) {
      waiting += 1;
      continue;
    }
    await attempt(result.failed, uid, 'document removal', async () => {
      const end = Math.min(until, clock() + accountMs);
      const older = folders.has(uid) && (await holdsOlder(bucket, uid, at, end, clock));
      if (!older && !(await stillThere(bucket, record, uid))) return;
      await beforeRemoval(uid);
      const removed = await removeDocuments(db, bucket, uid, now, { until: end, clock });
      result.files += removed;
      if (removed > 0) result.accounts += 1;
    });
  }
  if (waiting > 0) logger.warn('document removal ran out of time', { waiting });
  return result;
}

// ---------------------------------------------------------------- files no decision covers

/**
 * Whether the account's record (a snapshot) accounts for a file: a pending record names it, or it
 * was there when the record was decided, so the retention of that decision removes it.
 */
function isCovered(record, file) {
  if (!record.exists) return false;
  if (record.get('status') === 'pending') {
    const documents = record.get('documents');
    return Array.isArray(documents) && documents.includes(file.name);
  }
  if (!DECIDED.includes(record.get('status'))) return false;
  const at = decidedAt(record);
  return at > 0 && createdBefore(file, at);
}

/**
 * Deletes the files uploaded RETENTION_DAYS ago or earlier that nothing covers (isCovered): never
 * sent for review, or uploaded since the decision. A file a pending record names is never deleted.
 * An account at a time, each for no longer than `accountMs` and none after `until`, from a different
 * account each run, so that what one run has no time for another reaches. Returns { files,
 * failed: [uid] }.
 */
async function removeUnsentDocuments(db, bucket, now = Date.now(), {
  until = Infinity, accountMs = ACCOUNT_MS, clock = Date.now, random = Math.random,
} = {}) {
  const result = { files: 0, failed: [] };
  const cutoff = now - RETENTION_DAYS * DAY_MS;
  const folders = await accountFolders(bucket);
  const first = Math.floor(random() * folders.length);
  for (const uid of [...folders.slice(first), ...folders.slice(0, first)]) {
    if (clock() >= until) {
      logger.warn('removal of unsent documents ran out of time');
      break;
    }
    await attempt(result.failed, uid, 'unsent document removal', async () => {
      const ref = db.doc(`verifications/${uid}`);
      const end = Math.min(until, clock() + accountMs);
      let query = folderPage(uid);
      while (query && clock() < end) {
        const [files, next] = await bucket.getFiles(query);
        const old = files.filter((file) => createdBefore(file, cutoff));
        const removed = old.length === 0 ? 0 : await db.runTransaction(async (tx) => {
          const record = await tx.get(ref);
          const doomed = old.filter((file) => !isCovered(record, file));
          await deleteFiles(bucket, doomed);
          return doomed.length;
        });
        result.files += removed;
        // A page that lost files is read again, as in removeDocuments.
        if (removed === 0) query = next;
      }
    });
  }
  return result;
}

// ---------------------------------------------------------------- the daily job

/**
 * All three jobs. A failure of one account, or of one job, does not stop the rest; the run then
 * throws, so that it is reported and tried again. Returns { expired, accounts, files, unsent }.
 * `limits` ({ clock, accountMs }) are for tests.
 */
async function dailyUpkeep(db, bucket, now = Date.now(), beforeRemoval = undefined, limits = {}) {
  const errors = [];
  const run = async (job) => {
    try {
      const result = await job();
      if (result.failed.length > 0) errors.push(`${result.failed.length} account(s) failed`);
      return result;
    } catch (err) {
      errors.push(err.message);
      return {};
    }
  };
  const { clock = Date.now } = limits;
  const started = clock();
  const { expired = 0 } = await run(() => expireApprovals(db, now));
  const { accounts = 0, files = 0 } = await run(() =>
    removeOldDocuments(db, bucket, now, beforeRemoval, { ...limits, until: started + DECIDED_MS }),
  );
  const { files: unsent = 0 } = await run(() =>
    removeUnsentDocuments(db, bucket, now, { ...limits, until: started + UNSENT_MS }),
  );
  const totals = { expired, accounts, files, unsent };
  logger.info('verification upkeep', totals);
  if (errors.length > 0) throw new Error(`verification upkeep incomplete: ${errors.join('; ')}`);
  return totals;
}

// ---------------------------------------------------------------- approvals from before

/** Whether a record is a student's approval with no end. */
const lacksEnd = (record) =>
  record.get('status') === 'approved' && record.get('role') === 'student' && !record.get('expiresAt');

/**
 * Gives every approved student whose approval has no end the one an approval given at `now` gets.
 * For the approvals made before approvals ended (scripts/backfill-visibility.js). With `apply`
 * false nothing is written. Returns how many were, or would be, dated.
 */
async function dateApprovals(db, { now = Date.now(), apply = true } = {}) {
  const approved = await db.collection('verifications').where('status', '==', 'approved').select().get();
  let dated = 0;
  for (const { ref } of approved.docs) {
    const changed = await db.runTransaction(async (tx) => {
      const record = await tx.get(ref);
      if (!record.exists || !lacksEnd(record)) return false;
      if (apply) tx.update(ref, { expiresAt: approvalEnd('student', now), ...clampedReview(record) });
      return true;
    });
    if (changed) dated += 1;
  }
  return dated;
}

module.exports = {
  RETENTION_DAYS,
  approvalEnd,
  expireApproval,
  expireApprovals,
  removeDocuments,
  removeOldDocuments,
  removeUnsentDocuments,
  dailyUpkeep,
  dateApprovals,
};
