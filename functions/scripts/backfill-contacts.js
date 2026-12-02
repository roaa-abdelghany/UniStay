'use strict';

// Moves each listing's phone number off the listing document, which every signed-in user reads, to
// properties/{id}/private/contact, and brings the listing's landlordName in step with its owner's
// profile name, which the rules require of a student's first message. Run it once, after deploying
// the rules. Without --apply it only reports.
//
//   node scripts/backfill-contacts.js --project <project-id> [--apply]
//
// It uses your application default credentials. A phone number already stored privately is newer
// and is kept. Safe to run again.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

// A document id used in a path: one non-empty segment.
const validId = (v) => typeof v === 'string' && v !== '' && !v.includes('/');

/** What listing `id` needs, written in the same transaction when `apply` is set. */
function fixListing(db, id, apply) {
  const ref = db.doc(`properties/${id}`);
  const contact = db.doc(`properties/${id}/private/contact`);
  return db.runTransaction(async (tx) => {
    const listing = await tx.get(ref);
    const done = { phone: false, kept: false, name: false };
    if (!listing.exists) return done;
    const patch = {};
    const phone = listing.get('landlordPhone');
    if (phone !== undefined && phone !== '') {
      done.phone = true;
      done.kept = (await tx.get(contact)).exists;
      patch.landlordPhone = '';
    }
    const owner = listing.get('landlordId');
    const name = validId(owner) ? (await tx.get(db.doc(`users/${owner}`))).get('name') : undefined;
    if (typeof name === 'string' && name !== '' && name !== listing.get('landlordName')) {
      done.name = true;
      patch.landlordName = name;
    }
    if (apply && Object.keys(patch).length > 0) {
      if (done.phone && !done.kept && typeof phone === 'string') tx.set(contact, { phone });
      tx.update(ref, patch);
    }
    return done;
  });
}

async function backfill(db, apply) {
  // phones: listings carrying one; alreadyStored: those whose private number is kept instead;
  // names: listings whose landlordName is not the owner's profile name.
  const totals = { listings: 0, phones: 0, alreadyStored: 0, names: 0 };
  const listings = await db.collection('properties').get();
  for (const doc of listings.docs) {
    totals.listings += 1;
    const done = await fixListing(db, doc.id, apply);
    if (done.phone) totals.phones += 1;
    if (done.kept) totals.alreadyStored += 1;
    if (done.name) totals.names += 1;
  }
  return totals;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-contacts.js --project <project-id> [--apply]');
  const apply = argv.includes('--apply');
  initializeApp({ projectId });
  const totals = await backfill(getFirestore(), apply);
  console.log(apply ? 'Applied.' : 'Dry run: nothing written.', totals);
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}

module.exports = { backfill };
