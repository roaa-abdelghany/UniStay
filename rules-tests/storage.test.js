// Storage security rules for property photos.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';
import { deleteObject, getBytes, ref, uploadBytes } from 'firebase/storage';
import { authFor, makeEnv, seedBaseline } from './helpers.js';

let env;
const st = (uid) => (uid ? env.authenticatedContext(uid, authFor(uid)).storage() : env.unauthenticatedContext().storage());
const unverifiedSt = (uid) =>
  env.authenticatedContext(uid, { email: `${uid}@example.test`, email_verified: false }).storage();
const image = { contentType: 'image/jpeg' };
const bytes = (n = 16) => new Uint8Array(n);
const EIGHT_MB = 8 * 1024 * 1024;

before(async () => {
  env = await makeEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await seedBaseline(env);
  await env.withSecurityRulesDisabled(async (ctx) => {
    await uploadBytes(ref(ctx.storage(), 'property_photos/ll1/existing.jpg'), bytes(), image);
  });
});

describe('storage: property photos', () => {
  it('photos: landlord uploads jpeg, png, webp and gif into their own folder', async () => {
    const cases = [
      ['a.jpg', 'image/jpeg'],
      ['b.png', 'image/png'],
      ['c.webp', 'image/webp'],
      ['d.gif', 'image/gif'],
    ];
    for (const [name, contentType] of cases) {
      await assertSucceeds(uploadBytes(ref(st('ll1'), `property_photos/ll1/${name}`), bytes(), { contentType }));
    }
  });

  it('photos: a landlord cannot upload into another landlord folder', async () => {
    await assertFails(uploadBytes(ref(st('ll2'), 'property_photos/ll1/evil.jpg'), bytes(), image));
  });

  it('photos: SVG uploads are rejected (script risk)', async () => {
    await assertFails(
      uploadBytes(ref(st('ll1'), 'property_photos/ll1/x.svg'), bytes(), { contentType: 'image/svg+xml' }),
    );
  });

  it('photos: non-image content types are rejected, even with a .jpg name', async () => {
    await assertFails(uploadBytes(ref(st('ll1'), 'property_photos/ll1/x.jpg'), bytes(), { contentType: 'text/html' }));
  });

  it('photos: files of 8 MB or more are rejected; just under 8 MB is accepted', async () => {
    await assertFails(
      uploadBytes(ref(st('ll1'), 'property_photos/ll1/big.jpg'), bytes(EIGHT_MB), image),
    );
    await assertSucceeds(
      uploadBytes(ref(st('ll1'), 'property_photos/ll1/ok.jpg'), bytes(EIGHT_MB - 1), image),
    );
  });

  it('photos: anonymous users cannot upload', async () => {
    await assertFails(uploadBytes(ref(st(), 'property_photos/ll1/anon.jpg'), bytes(), image));
  });

  it('photos: signed-in users can read photos, anonymous users cannot', async () => {
    await assertSucceeds(getBytes(ref(st('s1'), 'property_photos/ll1/existing.jpg')));
    await assertFails(getBytes(ref(st(), 'property_photos/ll1/existing.jpg')));
  });

  it('photos: owner may overwrite their own photo with an image, but not with an SVG', async () => {
    await assertSucceeds(uploadBytes(ref(st('ll1'), 'property_photos/ll1/existing.jpg'), bytes(), image));
    await assertFails(
      uploadBytes(ref(st('ll1'), 'property_photos/ll1/existing.jpg'), bytes(), { contentType: 'image/svg+xml' }),
    );
  });

  it('photos: owner can delete their own photo', async () => {
    await assertSucceeds(deleteObject(ref(st('ll1'), 'property_photos/ll1/existing.jpg')));
  });

  it('photos: another landlord and a student cannot delete the photo', async () => {
    await assertFails(deleteObject(ref(st('ll2'), 'property_photos/ll1/existing.jpg')));
    await assertFails(deleteObject(ref(st('s1'), 'property_photos/ll1/existing.jpg')));
  });

  it('photos: an admin can delete any photo', async () => {
    await assertSucceeds(deleteObject(ref(st('admin1'), 'property_photos/ll1/existing.jpg')));
  });

  it('photos: an unverified landlord cannot upload, even into their own folder', async () => {
    await assertFails(uploadBytes(ref(unverifiedSt('ll1'), 'property_photos/ll1/new.jpg'), bytes(), image));
    await assertSucceeds(uploadBytes(ref(st('ll1'), 'property_photos/ll1/new.jpg'), bytes(), image));
  });

  it('photos: an unverified admin cannot delete a photo (the admin delete needs a verified email)', async () => {
    await assertFails(deleteObject(ref(unverifiedSt('admin1'), 'property_photos/ll1/existing.jpg')));
    await assertSucceeds(deleteObject(ref(st('admin1'), 'property_photos/ll1/existing.jpg')));
  });
});

describe('storage: a block that has expired', () => {
  it('photos: a landlord whose block has expired can upload again', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'rateLimits', 'll1'), {
        blockedUntil: Timestamp.fromMillis(Date.now() - 60_000),
        counters: {},
      });
    });
    await assertSucceeds(uploadBytes(ref(st('ll1'), 'property_photos/ll1/after-block.jpg'), bytes(), image));
  });

  it('photos: a landlord whose block is still running cannot upload', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'rateLimits', 'll1'), {
        blockedUntil: Timestamp.fromMillis(Date.now() + 60_000),
        counters: {},
      });
    });
    await assertFails(uploadBytes(ref(st('ll1'), 'property_photos/ll1/during-block.jpg'), bytes(), image));
  });
});
