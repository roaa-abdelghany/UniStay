'use strict';

// Uploads: listing photos (property_photos/{uid}/...) and identity documents
// (verification_docs/{uid}/{file}). Each folder belongs to one account and is limited in how fast
// files may be added and how much it holds; a file over a limit is deleted (enforceUpload).

const logger = require('firebase-functions/logger');
const { countWithinLimit } = require('./enforce');
const { markerRef } = require('./events');
const { documentOwner } = require('./identity');

const MAX_FILES = 700;
const MAX_BYTES = 1024 ** 3; // 1 GiB
const MAX_DOCUMENT_FILES = 40;
const MAX_DOCUMENT_BYTES = 200 * 1024 ** 2; // 200 MiB

/** The owner's uid for a path under property_photos/{uid}/, or null for any other path. */
function photoOwner(name) {
  const m = /^property_photos\/([^/]+)\/.+$/.exec(String(name || ''));
  return m ? m[1] : null;
}

/** How many files the listing must fetch to tell that a folder is over MAX_FILES. */
const LIST_SIZE = MAX_FILES + 1;

/**
 * The files of a folder that were created at or before `timeCreated` (the new file's own time, as
 * Storage gives it). A file that came later belongs to a later upload, which judges itself.
 */
function createdUpTo(files, timeCreated) {
  const cutoff = Date.parse(timeCreated);
  return files.filter((f) => Date.parse(f.timeCreated) <= cutoff);
}

/**
 * Keep or delete the new file. `counted` is whether the upload rate allows it; `files` are the
 * folder's files including the new one, as { size } (Storage gives size in bytes, as a string).
 * Returns { keep, reason } where reason is null, 'rate', 'files' or 'bytes'.
 */
function decideUpload({ counted, files, maxFiles = MAX_FILES, maxBytes = MAX_BYTES }) {
  if (!counted) return { keep: false, reason: 'rate' };
  if (files.length > maxFiles) return { keep: false, reason: 'files' };
  const bytes = files.reduce((sum, f) => sum + Number(f.size || 0), 0);
  if (bytes > maxBytes) return { keep: false, reason: 'bytes' };
  return { keep: true, reason: null };
}

/** The limits on the folder a file is in, or null for a file in neither folder. */
function folderOf(name) {
  const document = documentOwner(name);
  if (document) {
    return {
      uid: document, document: true, kind: 'document', prefix: `verification_docs/${document}/`,
      maxFiles: MAX_DOCUMENT_FILES, maxBytes: MAX_DOCUMENT_BYTES,
    };
  }
  const uid = photoOwner(name);
  return uid && {
    uid, document: false, kind: 'upload', prefix: `property_photos/${uid}/`,
    maxFiles: MAX_FILES, maxBytes: MAX_BYTES,
  };
}

/**
 * Deletes one identity document over a limit, unless the account's record is waiting for a decision
 * and names it: an administrator is to see what was sent. A record names a handful of files at most
 * (the rules). In a transaction that holds the record, so none is submitted in between.
 */
async function removeDocument(db, bucket, uid, name, generation) {
  return db.runTransaction(async (tx) => {
    const record = await tx.get(db.doc(`verifications/${uid}`));
    const documents = record.get('documents');
    if (record.get('status') === 'pending' && Array.isArray(documents) && documents.includes(name)) return false;
    await bucket.file(name, { generation }).delete({ ignoreNotFound: true });
    return true;
  });
}

/**
 * Judges the new Storage file `name` of event `eventId`, and deletes it when it is over its
 * account's upload rate or its folder over its limits. The verdict is stored with the event, so a
 * repeat keeps or removes the same file. Only the files there when this one was added count, and
 * only this generation is deleted: a later upload to the same name is not touched. Returns
 * { uid, document, kept }, or null for a file in no account's folder.
 */
async function enforceUpload(db, bucket, { eventId, name, generation, timeCreated }) {
  const folder = folderOf(name);
  if (!folder) return null;
  const { uid, document } = folder;
  const marker = markerRef(db, uid, eventId);
  let verdict = (await marker.get()).get('verdict');
  if (!verdict) {
    const counted = await countWithinLimit(db, {
      uid,
      kind: folder.kind,
      eventId,
      writtenAt: Date.parse(timeCreated),
    });
    let files = [];
    if (counted) {
      [files] = await bucket.getFiles({
        prefix: folder.prefix,
        maxResults: folder.maxFiles + 1,
        autoPaginate: false,
      });
    }
    const existing = createdUpTo(
      files.map((f) => ({ size: f.metadata.size, timeCreated: f.metadata.timeCreated })),
      timeCreated,
    );
    verdict = decideUpload({ counted, files: existing, maxFiles: folder.maxFiles, maxBytes: folder.maxBytes });
    await marker.set({ verdict }, { merge: true });
  }
  if (verdict.keep) return { uid, document, kept: true };
  if (document) {
    if (!(await removeDocument(db, bucket, uid, name, generation))) return { uid, document, kept: true };
  } else {
    await bucket.file(name, { generation }).delete({ ignoreNotFound: true });
  }
  logger.info('upload removed', { uid, document, reason: verdict.reason });
  return { uid, document, kept: false };
}

module.exports = {
  MAX_FILES, MAX_BYTES, MAX_DOCUMENT_FILES, MAX_DOCUMENT_BYTES, LIST_SIZE, photoOwner, createdUpTo,
  decideUpload, enforceUpload,
};
