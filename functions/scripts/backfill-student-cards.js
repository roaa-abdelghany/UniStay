'use strict';

// Writes studentCards/{uid} for the students who had a profile before the functions wrote the
// cards, brings stale ones up to date and removes any that should not exist. Without a card a
// landlord sees no profile of that student. Run it once, after deploying the rules and the
// functions. Without --apply it only reports.
//
//   node scripts/backfill-student-cards.js --project <project-id> [--apply]
//
// It uses your application default credentials (Auth gives each account's creation time). Safe to
// run again.

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { accountCreatedAt, syncStudentCard } = require('../lib/student-cards');

async function backfill(db, auth, apply) {
  const totals = { students: 0, created: 0, updated: 0, removed: 0, present: 0 };
  const students = (await db.collection('users').where('role', '==', 'student').get()).docs;
  totals.students = students.length;
  // The stored cards too: one may be left over from an account that is to have none.
  const cards = (await db.collection('studentCards').get()).docs;
  const joinedAt = accountCreatedAt(auth);
  for (const uid of new Set([...students, ...cards].map((d) => d.id))) {
    const result = await syncStudentCard(db, uid, { joinedAt, apply });
    if (result !== 'none') totals[result] += 1;
  }
  return totals;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-student-cards.js --project <project-id> [--apply]');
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
