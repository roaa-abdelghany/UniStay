'use strict';

// Checks stored listings against what the rules accept now; the rules only see new writes. Run it
// once after deploying them, and again whenever a campus position changes.
//
// - distanceKm that does not follow from the pin and campus. With --apply these are corrected.
// - Listings without a pin or with an unknown university: listed for review.
// - Listings with unknown fields or fields over the size limits: listed. Trim or remove them by
//   hand: an owner cannot edit a listing that is over a limit (and the contact update of that
//   owner's listings then fails).
// - Listings whose owner has not verified the email address (Auth): listed. Report only.
// - Inspection marks that no administrator action in adminLog accounts for (the earlier rules let an
//   owner write any field): listed. With --apply these are removed. Run it before an administrator
//   starts marking listings, so that such a field is not shown as a mark.
//
//   node scripts/check-listings.js --project <project-id> [--apply]

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { FieldValue, getFirestore } = require('firebase-admin/firestore');
const { distanceFor } = require('../lib/campus');
const { overLimits } = require('../lib/listing');

// Whether each owner's email is verified, looked up once per owner. A missing account gives false.
async function unverifiedOwner(auth, uid) {
  try {
    return !(await auth.getUser(uid)).emailVerified;
  } catch (err) {
    if (err.code === 'auth/user-not-found') return false;
    throw err;
  }
}

// The apps write an inspection mark and its log entry together, and only administrators can write
// the log.
async function inspectionLogged(db, id) {
  const entries = await db.collection('adminLog').where('targetId', '==', id).get();
  return entries.docs.some((e) => e.data().action === 'listing_inspected');
}

async function checkListings(db, apply, auth = null) {
  const report = {
    listings: 0, wrong: [], unverifiable: [], overLimits: [], unverifiedOwners: [], unloggedInspections: [],
  };
  const owners = new Map();
  const listings = await db.collection('properties').get();
  for (const doc of listings.docs) {
    report.listings += 1;
    const problems = overLimits(doc.data());
    if (problems.length > 0) report.overLimits.push({ id: doc.id, fields: problems });
    if ('inspection' in doc.data() && !(await inspectionLogged(db, doc.id))) {
      report.unloggedInspections.push(doc.id);
      if (apply) await doc.ref.update({ inspection: FieldValue.delete() });
    }
    const owner = doc.data().landlordId;
    if (auth && owner) {
      if (!owners.has(owner)) owners.set(owner, await unverifiedOwner(auth, owner));
      if (owners.get(owner)) report.unverifiedOwners.push({ id: doc.id, landlordId: owner });
    }
    const { university, lat, lng, distanceKm } = doc.data();
    const expected = distanceFor(university, lat, lng);
    if (expected === null) {
      report.unverifiable.push(doc.id);
    } else if (typeof distanceKm !== 'number' || !(Math.abs(distanceKm - expected) <= 0.1)) {
      report.wrong.push({ id: doc.id, stored: distanceKm, expected });
      if (apply) await doc.ref.update({ distanceKm: expected });
    }
  }
  return report;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: check-listings.js --project <project-id> [--apply]');
  const apply = argv.includes('--apply');
  initializeApp({ projectId });
  const report = await checkListings(getFirestore(), apply, getAuth());
  console.log(apply ? 'Applied.' : 'Dry run: nothing written.');
  console.log(JSON.stringify(report, null, 2));
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}

module.exports = { checkListings };
