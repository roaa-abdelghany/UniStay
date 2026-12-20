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

/** The owner's uid for a path under avatars/{uid}/ (profile pictures) or property_videos/{uid}/, or null. */
function mediaOwner(name) {
  const m = /^(avatars|property_videos|receipts)\/([^/]+)\/.+$/.exec(String(name || ''));
  return m ? { folder: m[1], uid: m[2] } : null;
}

/**
 * What a file really is, from its first bytes: 'jpeg', 'png', 'gif', 'webp', 'mp4' (also mov and m4v), 'webm',
 * or null. The rules only see the type the uploader declared, so a page of script named x.jpg gets through them.
 */
function sniffMedia(head) {
  const b = Buffer.from(head || []);
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'jpeg';
  if (b.length >= 8 && b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'png';
  if (b.length >= 6 && (b.toString('latin1', 0, 6) === 'GIF87a' || b.toString('latin1', 0, 6) === 'GIF89a')) return 'gif';
  if (b.length >= 12 && b.toString('latin1', 0, 4) === 'RIFF' && b.toString('latin1', 8, 12) === 'WEBP') return 'webp';
  if (b.length >= 12 && b.toString('latin1', 4, 8) === 'ftyp') return 'mp4';
  if (b.length >= 4 && b[0] === 0x1a && b[1] === 0x45 && b[2] === 0xdf && b[3] === 0xa3) return 'webm';
  return null;
}

/** Whether the first bytes fit the kind of folder: photos and avatars are images, videos are mp4 or webm. */
function fitsFolder(kind, head) {
  const type = sniffMedia(head);
  if (kind === 'property_videos') return type === 'mp4' || type === 'webm';
  return type === 'jpeg' || type === 'png' || type === 'gif' || type === 'webp';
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
// Files and bytes an account may keep in each folder of its own besides property photos.
const MEDIA_LIMITS = {
  avatars: { maxFiles: 50, maxBytes: 100 * 1024 ** 2 },
  receipts: { maxFiles: 30, maxBytes: 100 * 1024 ** 2 },
  property_videos: { maxFiles: 100, maxBytes: 5 * 1024 ** 3 },
};

function folderOf(name) {
  const document = documentOwner(name);
  if (document) {
    return {
      uid: document, document: true, kind: 'document', prefix: `verification_docs/${document}/`,
      maxFiles: MAX_DOCUMENT_FILES, maxBytes: MAX_DOCUMENT_BYTES,
    };
  }
  const media = mediaOwner(name);
  if (media) {
    return {
      uid: media.uid, document: false, kind: 'upload', prefix: `${media.folder}/${media.uid}/`, media: media.folder,
      ...MEDIA_LIMITS[media.folder],
    };
  }
  const uid = photoOwner(name);
  return uid && {
    uid, document: false, kind: 'upload', prefix: `property_photos/${uid}/`, media: 'property_photos',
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
 * Whether the first bytes of the file are what its folder holds. When they cannot be read the file is kept (the
 * rules and the size limits still apply): a failure of this check must not delete honest uploads.
 */
async function looksRight(bucket, name, generation, kind) {
  let head;
  try {
    [head] = await bucket.file(name, { generation }).download({ start: 0, end: 15 });
  } catch (e) {
    logger.warn('upload not inspected', { error: String(e) });
    return true;
  }
  return fitsFolder(kind, head);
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
  if (verdict.keep && !document && !(await looksRight(bucket, name, generation, folder.media))) {
    await bucket.file(name, { generation }).delete({ ignoreNotFound: true });
    logger.info('upload removed', { uid, document, reason: 'notMedia' });
    return { uid, document, kept: false };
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
  decideUpload, enforceUpload, mediaOwner, sniffMedia, fitsFolder,
};
