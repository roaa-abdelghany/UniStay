'use strict';

// Creates roles/{uid} for profiles that do not have one, from users/{uid}.role. The rules now
// require the record, and a profile without it cannot be deleted by its owner. Run it once,
// after deploying the rules. Without --apply it only reports.
//
//   node scripts/backfill-roles.js --project <project-id> [--apply]

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

const ALREADY_EXISTS = 6; // gRPC status code
const ROLES = ['student', 'landlord'];

async function backfill(db, apply) {
  const totals = { users: 0, present: 0, missing: 0, created: 0, invalidRole: 0 };
  const users = await db.collection('users').get();
  for (const doc of users.docs) {
    totals.users += 1;
    const role = doc.get('role');
    if (!ROLES.includes(role)) {
      totals.invalidRole += 1;
      continue;
    }
    const roleRef = db.doc(`roles/${doc.id}`);
    if ((await roleRef.get()).exists) {
      totals.present += 1;
      continue;
    }
    totals.missing += 1;
    if (!apply) continue;
    try {
      await roleRef.create({ role });
      totals.created += 1;
    } catch (err) {
      if (err.code !== ALREADY_EXISTS) throw err;
    }
  }
  return totals;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-roles.js --project <project-id> [--apply]');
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
