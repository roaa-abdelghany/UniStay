'use strict';

// Rewrites the search keywords of stored listings as the apps build them now (lib/text.js), so a
// listing saved before is found however its Arabic words are spelled, and one saved without
// keywords is found at all. Run it once, after releasing the apps that save the new keywords.
// Without --apply it only reports.
//
//   node scripts/backfill-keywords.js --project <project-id> [--apply]
//
// It uses your application default credentials. Only `keywords` is written. Safe to run again.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { keywordsFor } = require('../lib/text');

const PAGE = 300;

// The fields the keywords come from, in the order `Property.keywords` takes them.
const keywordsOf = (d) => keywordsFor(
  [d.title, d.area, d.address, d.university, d.type].map((v) => (typeof v === 'string' ? v : '')),
);

const same = (a, b) => Array.isArray(a) && a.length === b.length && a.every((v, i) => v === b[i]);

/** Rewrites one listing from what it holds now, so an edit made meanwhile is not undone. */
function rewrite(db, ref, apply) {
  return db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    if (!current.exists) return 'gone';
    const keywords = keywordsOf(current.data());
    if (same(current.data().keywords, keywords)) return 'current';
    if (apply) tx.update(ref, { keywords });
    return 'stale';
  });
}

async function backfill(db, apply, pageSize = PAGE) {
  // stale: listings whose keywords differ (written when applying).
  const totals = { listings: 0, stale: 0, current: 0, gone: 0 };
  const query = db.collection('properties').orderBy('__name__').limit(pageSize);
  let last = null;
  for (;;) {
    const page = await (last ? query.startAfter(last) : query).get();
    for (const doc of page.docs) {
      totals.listings += 1;
      // An up-to-date listing needs no transaction.
      if (same(doc.data().keywords, keywordsOf(doc.data()))) totals.current += 1;
      else totals[await rewrite(db, doc.ref, apply)] += 1;
    }
    if (page.docs.length < pageSize) return totals;
    last = page.docs[page.docs.length - 1];
  }
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-keywords.js --project <project-id> [--apply]');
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
