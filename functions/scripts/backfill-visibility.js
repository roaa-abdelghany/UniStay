'use strict';

// For what was stored before the functions looked after it:
//
//   - gives every approved student whose approval has no end the one an approval given today gets
//     (lib/verification.js);
//   - hides the listings of the landlords who are suspended, or whose approval is withdrawn or
//     expired, and shows again any listing marked hidden whose owner is none of these
//     (lib/visibility.js);
//   - puts the "Verified landlord" badge (`landlordVerified`) on the listings of approved
//     landlords, and takes it off any whose owner is no longer one (lib/visibility.js);
//   - fingerprints the phone number and the stored documents of every account with a verification
//     record, and writes the warnings for those that share one (lib/identity.js). A document the
//     daily job has already deleted cannot be fingerprinted: run this before the job's first run.
//
// Run it once, after deploying the rules and the functions. It always reports first what it would
// change; without --apply it stops there.
//
//   node scripts/backfill-visibility.js --project <project-id> [--bucket <name>] [--apply]
//
// --bucket is the project's Storage bucket: <project-id>.firebasestorage.app when left out.
// It uses your application default credentials. Safe to run again, though a later run would also
// date a student's approval that an administrator has left without an end.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { approvalEnd, dateApprovals } = require('../lib/verification');
const { backfillIdentity } = require('../lib/identity');
const { HIDING_STATUSES, syncVisibility } = require('../lib/visibility');

async function backfill(db, apply, now = Date.now()) {
  const dated = await dateApprovals(db, { now, apply });
  const [suspended, hiding, marked, approved, badged] = await Promise.all([
    db.collection('suspensions').select().get(),
    db.collection('verifications').where('status', 'in', HIDING_STATUSES).select().get(),
    // A listing already hidden: its owner is checked too, so one that should be shown is.
    db.collection('properties').where('hidden', '==', true).select('landlordId').get(),
    db.collection('verifications').where('status', '==', 'approved').select('role').get(),
    // Likewise a listing that carries the badge.
    db.collection('properties').where('landlordVerified', '==', true).select('landlordId').get(),
  ]);
  const accounts = new Set([
    ...suspended.docs.map((d) => d.id),
    ...hiding.docs.map((d) => d.id),
    ...marked.docs.map((d) => d.get('landlordId')),
    ...approved.docs.filter((d) => d.get('role') === 'landlord').map((d) => d.id),
    ...badged.docs.map((d) => d.get('landlordId')),
  ]);
  const totals = { dated, accounts: accounts.size, hidden: 0, shown: 0, verified: 0, unverified: 0, unchanged: 0 };
  for (const uid of accounts) {
    const changed = await syncVisibility(db, uid, { apply, now });
    for (const [key, count] of Object.entries(changed)) totals[key] += count;
  }
  return totals;
}

/** The value after `name` on the command line, if any. */
const option = (argv, name) => {
  const at = argv.indexOf(name);
  return at >= 0 ? argv[at + 1] : undefined;
};

async function main(argv) {
  const projectId = option(argv, '--project');
  if (!projectId) {
    throw new Error('usage: backfill-visibility.js --project <project-id> [--bucket <name>] [--apply]');
  }
  const apply = argv.includes('--apply');
  initializeApp({ projectId });
  const db = getFirestore();
  const bucket = getStorage().bucket(option(argv, '--bucket') || `${projectId}.firebasestorage.app`);
  // Listing fails for a bucket that does not exist, which would otherwise look like documents that
  // are all gone.
  await bucket.getFiles({ prefix: 'verification_docs/', maxResults: 1, autoPaginate: false }).catch((err) => {
    throw new Error(`Cannot read Storage bucket ${bucket.name} (${err.message}). Pass --bucket <name>.`);
  });
  const now = Date.now();
  const end = new Date(approvalEnd('student', now)).toISOString();
  console.log(`Student approvals without an end would be given ${end}.`);
  console.log('Would change:', await backfill(db, false, now));
  console.log('Fingerprints, would record:', await backfillIdentity(db, bucket, { apply: false }));
  if (!apply) {
    console.log('Dry run: nothing written.');
    return;
  }
  console.log('Applied:', await backfill(db, true, now));
  console.log('Fingerprints, recorded:', await backfillIdentity(db, bucket));
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}

module.exports = { backfill };
