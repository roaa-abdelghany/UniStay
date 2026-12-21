#!/usr/bin/env bash
# Rehearses the Firestore -> API copy on the Firestore EMULATOR with made-up documents. Needs JAVA_HOME (Java 21+).
# (the emulator sets GCLOUD_PROJECT itself)
#   bash api/scripts/rehearse-copy.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
config="$PWD/firebase.rehearse.json"
trap 'rm -f "$config"' EXIT
node -e '
  const fs = require("fs");
  const c = JSON.parse(fs.readFileSync("firebase.json", "utf8"));
  c.emulators = { firestore: { port: 18081 }, hub: { port: 14401 }, logging: { port: 14501 }, singleProjectMode: true };
  fs.writeFileSync("firebase.rehearse.json", JSON.stringify(c));
'
cd rules-tests
npx firebase emulators:exec --config ../firebase.rehearse.json --project demo-unistay --only firestore \
  "cd ../api && node scripts/seed-emulator.js && npx ts-node scripts/copy-firestore.ts --memory --billing"
