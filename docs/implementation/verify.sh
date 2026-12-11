#!/usr/bin/env bash
# Runs every suite and prints one line per step. Exit code 1 if any step fails.
#
#   bash docs/implementation/verify.sh          # everything
#   bash docs/implementation/verify.sh quick    # without the emulator suites
#
# The emulator suites need JAVA_HOME (Java 21 or newer).
set -u
cd "$(dirname "$0")/../.."
root=$PWD
flutter=${FLUTTER:-/d/flutter/bin/flutter}
dart=${DART:-/d/flutter/bin/dart}
logs=$(mktemp -d)
failed=0

step() { # name, directory, command...
  local name=$1 dir=$2 log
  shift 2
  log="$logs/$(echo "$name" | tr ' /' '__').log"
  if (cd "$root/$dir" && "$@") >"$log" 2>&1; then
    echo "ok    $name  $(grep -E 'All tests passed|^. pass |No issues found' "$log" | tail -1)"
  else
    echo "FAIL  $name  (log: $log)"
    failed=1
  fi
}

step "domain analyze" packages/unistay_domain "$dart" analyze
step "domain test" packages/unistay_domain "$dart" test
(cd packages/unistay_core && "$flutter" gen-l10n >/dev/null 2>&1)
for dir in packages/unistay_core packages/unistay_shared_features packages/unistay_design_system \
  apps/student_mobile apps/landlord_mobile apps/admin_web_dashboard; do
  step "$dir analyze" "$dir" "$flutter" analyze
  step "$dir test" "$dir" "$flutter" test
done
step "functions unit" functions npm test
if [ "${1:-all}" != quick ]; then
  step "security rules" . bash docs/implementation/test-firebase.sh rules
  step "functions on emulators" . bash docs/implementation/test-firebase.sh functions
fi
exit $failed
