'use strict';

// Writes the review markers (properties/{pid}/reviewers/{key}) for reviews made before they
// existed. Run it once, after deploying the rules. Without --apply it only reports.
//
//   node scripts/backfill-reviewers.js --project <project-id> [--apply]
//
// It uses your application default credentials. Reviews whose author has deleted the account
// cannot be recovered, because their address is gone. Reviews with a malformed id, and authors whose
// email is not verified (the rules refuse their marker), are counted and skipped.

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { reviewerKey } = require('../lib/reviewers');

const ALREADY_EXISTS = 6; // gRPC status code

// A document id used in a path: one non-empty segment.
const validId = (v) => typeof v === 'string' && v !== '' && !v.includes('/');

async function backfill(db, auth, apply) {
  const totals = { reviews: 0, invalid: 0, noAccount: 0, unverified: 0, missing: 0, present: 0 };
  const reviews = await db.collection('reviews').get();
  for (const doc of reviews.docs) {
    totals.reviews += 1;
    const { propertyId, userId } = doc.data() || {};
    if (!validId(propertyId) || !validId(userId)) {
      totals.invalid += 1;
      continue;
    }
    let account;
    try {
      account = await auth.getUser(userId);
    } catch (err) {
      if (err.code === 'auth/user-not-found') {
        totals.noAccount += 1;
        continue;
      }
      if (err.code === 'auth/invalid-uid') {
        totals.invalid += 1;
        continue;
      }
      throw err;
    }
    if (!account.email) {
      totals.noAccount += 1;
      continue;
    }
    if (!account.emailVerified) {
      totals.unverified += 1;
      continue;
    }
    const marker = db.doc(`properties/${propertyId}/reviewers/${reviewerKey(account.email)}`);
    if ((await marker.get()).exists) {
      totals.present += 1;
      continue;
    }
    totals.missing += 1;
    if (!apply) continue;
    try {
      await marker.create({ uid: userId });
    } catch (err) {
      if (err.code !== ALREADY_EXISTS) throw err;
    }
  }
  return totals;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-reviewers.js --project <project-id> [--apply]');
  const apply = argv.includes('--apply');
  initializeApp({ projectId });
  const totals = await backfill(getFirestore(), getAuth(), apply);
  console.log(apply ? 'Applied.' : 'Dry run: nothing written.', totals);
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}

module.exports = { backfill };
