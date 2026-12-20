'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  MAX_FILES, MAX_BYTES, MAX_DOCUMENT_FILES, MAX_DOCUMENT_BYTES, LIST_SIZE, photoOwner, decideUpload, enforceUpload,
} = require('../lib/upload');

const files = (n, size = '100') => Array.from({ length: n }, () => ({ size }));

test('the owner of a photo is the folder under property_photos; other paths have none', () => {
  assert.equal(photoOwner('property_photos/u1/a.jpg'), 'u1');
  assert.equal(photoOwner('property_photos/u1/nested/a.jpg'), 'u1');
  assert.equal(photoOwner('property_photos/u1/'), null);
  assert.equal(photoOwner('avatars/u1/a.jpg'), null);
  assert.equal(photoOwner(undefined), null);
});

test('an upload over the rate is removed, whatever the folder holds', () => {
  assert.deepEqual(decideUpload({ counted: false, files: files(1) }), { keep: false, reason: 'rate' });
});

test('a folder of up to 700 files is kept; 701 is removed', () => {
  assert.equal(MAX_FILES, 700);
  assert.equal(LIST_SIZE, 701);
  assert.deepEqual(decideUpload({ counted: true, files: files(MAX_FILES, '1') }), { keep: true, reason: null });
  assert.deepEqual(decideUpload({ counted: true, files: files(MAX_FILES + 1, '1') }), { keep: false, reason: 'files' });
});

test('a folder over 1 GiB is removed; exactly 1 GiB is kept', () => {
  assert.equal(MAX_BYTES, 1024 ** 3);
  assert.deepEqual(decideUpload({ counted: true, files: [{ size: String(MAX_BYTES) }] }), { keep: true, reason: null });
  assert.deepEqual(
    decideUpload({ counted: true, files: [{ size: String(MAX_BYTES) }, { size: '1' }] }),
    { keep: false, reason: 'bytes' },
  );
});

test('sizes given as strings are added as numbers', () => {
  const big = [{ size: '600000000' }, { size: '600000000' }];
  assert.equal(decideUpload({ counted: true, files: big }).reason, 'bytes');
});

test('only the files created at or before the new one count against its folder', () => {
  const { createdUpTo } = require('../lib/upload');
  const at = '2026-03-01T10:00:00.000Z';
  const listed = [
    { size: '1', timeCreated: '2026-03-01T09:00:00.000Z' },
    { size: '1', timeCreated: at },
    { size: '1', timeCreated: '2026-03-01T11:00:00.000Z' },
  ];
  assert.equal(createdUpTo(listed, at).length, 2);
  assert.deepEqual(createdUpTo(listed, '2026-03-01T08:00:00.000Z'), []);
});

test('a folder that filled up after this file was added does not remove it', () => {
  const { createdUpTo } = require('../lib/upload');
  const at = '2026-03-01T10:00:00.000Z';
  const later = Array.from({ length: MAX_FILES + 5 }, () => ({ size: '1', timeCreated: '2026-03-01T12:00:00.000Z' }));
  const existing = createdUpTo([...later, { size: '1', timeCreated: at }], at);
  assert.deepEqual(decideUpload({ counted: true, files: existing }), { keep: true, reason: null });
});

// ---------------------------------------------------------------- what is done with a new file

/** Firestore and Storage as far as enforceUpload uses them. */
function world() {
  const docs = new Map();
  const files = new Map(); // name -> { size, timeCreated, generation }
  const snapshot = (path) => ({ exists: docs.has(path), data: () => docs.get(path), get: (k) => docs.get(path)?.[k] });
  const ref = (path) => ({
    path,
    get: async () => snapshot(path),
    set: async (data, options) => docs.set(path, options?.merge ? { ...docs.get(path), ...data } : data),
  });
  const db = {
    doc: ref,
    runTransaction: (body) => body({
      get: (r) => r.get(),
      set: (r, data) => docs.set(r.path, data),
    }),
    put: (path, data) => docs.set(path, data),
  };
  let generation = 0;
  const bucket = {
    names: () => [...files.keys()].sort(),
    put(name, atMs, size = 100) {
      generation += 1;
      const file = { size: String(size), timeCreated: new Date(atMs).toISOString(), generation: String(generation) };
      files.set(name, file);
      return file;
    },
    getFiles: async ({ prefix, maxResults }) => [
      bucket.names().filter((n) => n.startsWith(prefix)).slice(0, maxResults)
        .map((name) => ({ name, metadata: files.get(name) })),
    ],
    // What each file starts with: a real picture unless a test says otherwise ('fail': unreadable).
    heads: {},
    file: (name, options) => ({
      delete: async () => {
        if (files.get(name)?.generation === options.generation) files.delete(name);
      },
      download: async () => {
        const head = bucket.heads[name];
        if (head === 'fail') throw new Error('unreadable');
        return [Buffer.from(head ?? [0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0, 0, 0, 0])];
      },
    }),
  };
  let events = 0;
  /** Uploads a file and judges it, as the trigger does. */
  const upload = async (name, { size = 100, at = Date.now() + events } = {}) => {
    const file = bucket.put(name, at, size);
    events += 1;
    return enforceUpload(db, bucket, { eventId: `e${events}`, name, ...file });
  };
  return { db, bucket, upload };
}

const documentPath = (uid, i) => `verification_docs/${uid}/f${String(i).padStart(3, '0')}.jpg`;

test('identity documents over the upload rate are deleted, and only the excess', async () => {
  const { bucket, upload } = world();
  for (let i = 0; i < 20; i++) assert.equal((await upload(documentPath('u', i))).kept, true, `${i}`);
  assert.deepEqual(await upload(documentPath('u', 20)), { uid: 'u', document: true, kept: false });
  assert.equal(bucket.names().length, 20);
  // Another account has its own count.
  assert.equal((await upload(documentPath('v', 0))).kept, true);
});

test('a block from other writes deletes no identity document, which keeps its own limit', async () => {
  const { evaluate, BLOCK_MS } = require('../lib/rate');
  const now = Date.now();
  let state = { blockedUntil: now + BLOCK_MS };
  assert.equal(evaluate(state, 'upload', now, now).allowed, false);
  for (let i = 0; i < 20; i++) {
    const result = evaluate(state, 'document', now, now);
    assert.equal(result.allowed, true, `${i}`);
    state = result.next;
  }
  const over = evaluate(state, 'document', now, now);
  assert.deepEqual([over.allowed, over.blocked, over.next.blockedUntil], [false, false, now + BLOCK_MS]);
});

test("an account's folder of documents holds a limited number and size", async () => {
  assert.equal(MAX_DOCUMENT_FILES, 40);
  const full = world();
  for (let i = 0; i < MAX_DOCUMENT_FILES; i++) full.bucket.put(documentPath('u', i), 1000);
  assert.equal((await full.upload(documentPath('u', 100))).kept, false);
  assert.equal(full.bucket.names().length, MAX_DOCUMENT_FILES);
  // A name that sorts before those there is counted too.
  assert.equal((await full.upload('verification_docs/u/a.jpg')).kept, false);

  const heavy = world();
  heavy.bucket.put(documentPath('u', 0), 1000, MAX_DOCUMENT_BYTES);
  assert.equal((await heavy.upload(documentPath('u', 1))).kept, false);
  assert.deepEqual(heavy.bucket.names(), [documentPath('u', 0)]);
});

test('a document over a limit that a pending record names is kept', async () => {
  const { db, bucket, upload } = world();
  for (let i = 0; i < MAX_DOCUMENT_FILES; i++) bucket.put(documentPath('u', i), 1000);
  db.put('verifications/u', { status: 'pending', documents: [documentPath('u', 100)] });
  assert.deepEqual(await upload(documentPath('u', 100)), { uid: 'u', document: true, kept: true });
  assert.equal(bucket.names().length, MAX_DOCUMENT_FILES + 1);
  // Named by a record that is already decided, it goes.
  db.put('verifications/u', { status: 'rejected', documents: [documentPath('u', 101)] });
  assert.equal((await upload(documentPath('u', 101))).kept, false);
});

test('a file in neither folder is left alone', async () => {
  const { upload, bucket } = world();
  assert.equal(await upload('exports/u/a.jpg'), null);
  assert.equal(bucket.names().length, 1);
});

// ---- What a file really is (the first bytes), for photos, profile pictures and videos ----
const { sniffMedia, fitsFolder, mediaOwner } = require('../lib/upload');

test('the first bytes tell what a file is, whatever it is called', () => {
  assert.equal(sniffMedia([0xff, 0xd8, 0xff, 0xe0, 0, 0]), 'jpeg');
  assert.equal(sniffMedia([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0]), 'png');
  assert.equal(sniffMedia(Buffer.from('GIF89a......')), 'gif');
  assert.equal(sniffMedia(Buffer.from('RIFF\0\0\0\0WEBPVP8 ')), 'webp');
  assert.equal(sniffMedia(Buffer.from('\0\0\0\x18ftypmp42')), 'mp4');
  assert.equal(sniffMedia([0x1a, 0x45, 0xdf, 0xa3, 1, 2]), 'webm');
  assert.equal(sniffMedia(Buffer.from('<html><script>alert(1)</script>')), null);
  assert.equal(sniffMedia(Buffer.from('<svg xmlns="http://www.w3.org/2000/svg">')), null);
  assert.equal(sniffMedia([]), null);
  assert.equal(sniffMedia(undefined), null);
});

test('photos and avatars hold images, videos hold mp4 or webm', () => {
  const jpeg = [0xff, 0xd8, 0xff, 0xe0];
  const mp4 = Buffer.from('\0\0\0\x18ftypmp42');
  assert.equal(fitsFolder('property_photos', jpeg), true);
  assert.equal(fitsFolder('avatars', jpeg), true);
  assert.equal(fitsFolder('property_photos', mp4), false);
  assert.equal(fitsFolder('property_videos', mp4), true);
  assert.equal(fitsFolder('property_videos', jpeg), false);
});

test('avatars and videos have an owner folder of their own', () => {
  assert.deepEqual(mediaOwner('avatars/u1/me.jpg'), { folder: 'avatars', uid: 'u1' });
  assert.deepEqual(mediaOwner('property_videos/u2/tour.mp4'), { folder: 'property_videos', uid: 'u2' });
  assert.equal(mediaOwner('property_photos/u1/a.jpg'), null);
  assert.equal(mediaOwner('avatars/u1'), null);
});

test('a file that is not what its folder holds is deleted, one that cannot be read is kept', async () => {
  const { bucket, upload } = world();
  bucket.heads['property_photos/u1/fake.jpg'] = '<html><script>';
  bucket.heads['property_photos/u1/odd.jpg'] = 'fail';
  bucket.heads['avatars/u1/me.png'] = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  bucket.heads['property_videos/u1/tour.mp4'] = Buffer.from('\0\0\0\x18ftypmp42');
  bucket.heads['property_videos/u1/pic.mp4'] = Buffer.from([0xff, 0xd8, 0xff, 0xe0]);

  assert.equal((await upload('property_photos/u1/real.jpg')).kept, true);
  assert.deepEqual(await upload('property_photos/u1/fake.jpg'), { uid: 'u1', document: false, kept: false });
  assert.equal((await upload('property_photos/u1/odd.jpg')).kept, true);
  assert.equal((await upload('avatars/u1/me.png')).kept, true);
  assert.equal((await upload('property_videos/u1/tour.mp4')).kept, true);
  assert.equal((await upload('property_videos/u1/pic.mp4')).kept, false);
  assert.deepEqual(bucket.names(), [
    'avatars/u1/me.png', 'property_photos/u1/odd.jpg', 'property_photos/u1/real.jpg', 'property_videos/u1/tour.mp4',
  ]);
});
