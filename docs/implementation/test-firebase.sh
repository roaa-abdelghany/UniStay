#!/usr/bin/env bash
# Runs the security-rules or Cloud Functions integration tests on ports of their own, so
# emulators that are already running stay untouched. Needs JAVA_HOME (Java 21 or newer).
#
#   bash docs/implementation/test-firebase.sh rules|functions
set -euo pipefail
cd "$(dirname "$0")/../.."
config="$PWD/firebase.testports.json"
trap 'rm -f "$config"' EXIT
node -e '
  const fs = require("fs");
  const c = JSON.parse(fs.readFileSync("firebase.json", "utf8"));
  c.emulators = {
    auth: { port: 19099 }, firestore: { port: 18080 }, storage: { port: 19199 },
    functions: { port: 15101 }, hub: { port: 14400 }, logging: { port: 14500 },
    singleProjectMode: true,
  };
  fs.writeFileSync("firebase.testports.json", JSON.stringify(c));
'
case "${1:-rules}" in
  rules)
    only=firestore,storage
    files=$(node -e 'console.log(require("./rules-tests/package.json").scripts.test.split("--test-concurrency=1 ")[1].replace(/"/g, ""))')
    ;;
  functions)
    only=auth,firestore,functions,storage
    files="${2:-functions.test.js billing.test.js payments.test.js}"
    ;;
  *) echo "usage: $0 rules|functions" >&2; exit 2 ;;
esac
cd rules-tests
npx firebase emulators:exec --config ../firebase.testports.json --project demo-unistay --only "$only" \
  "node --test --test-concurrency=1 $files"
