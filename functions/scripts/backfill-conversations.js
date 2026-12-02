'use strict';

// Writes the conversation record (lib/conversations.js) of every conversation among the stored
// messages, which the apps' conversation list reads: the functions keep only those whose messages
// change after they are deployed. A record that is out of date is brought up to date, and one whose
// messages are all gone is removed. Run it after deploying the indexes, rules and functions, before
// the new apps reach anyone. Without --apply it only reports.
//
//   node scripts/backfill-conversations.js --project <project-id> [--apply]
//
// It uses your application default credentials. Safe to run again.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { syncConversation } = require('../lib/conversations');
const { eachPage } = require('../lib/erase');

const PAGE = 500;

async function backfill(db, apply) {
  // The threads of the stored messages, and those that have a record already.
  const threads = new Set();
  let messages = 0;
  await eachPage(db.collection('messages'), ['threadId'], PAGE, async (docs) => {
    messages += docs.length;
    for (const d of docs) threads.add(d.get('threadId'));
  });
  await eachPage(db.collection('conversations'), [], PAGE, async (docs) => {
    for (const d of docs) threads.add(d.id);
  });
  // skipped: messages that name no thread, or not two people, make no record.
  const totals = {
    messages, conversations: threads.size, created: 0, updated: 0, removed: 0, unchanged: 0, none: 0, skipped: 0,
  };
  for (const threadId of threads) totals[await syncConversation(db, threadId, { apply })] += 1;
  return totals;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-conversations.js --project <project-id> [--apply]');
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
