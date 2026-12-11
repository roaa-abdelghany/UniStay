# Implementation guide

The roadmap is built as task cards, one file per phase. A card is done by one implementer, then
reviewed before the next starts. Read this page, then your card. Where a card and the code
disagree, trust the code, do what the card intends, and say so in your report.

## Ground rules

- **There is a lot of uncommitted work in this tree. Keep it.** Never run `git checkout`, `git
  restore`, `git reset`, `git stash`, `git clean` or `git commit`. Edit files only.
- Change only what your card needs. No drive-by refactors, reformatting or dependency upgrades.
- Never deploy, and never point anything at the live Firebase project. Everything runs on
  emulators.
- Never stop processes you did not start. Emulators may already be running on ports 8080, 9099,
  9199 and 5101; leave them alone.
- Keep the line endings a file already has.
- Do not delete or weaken a test to make it pass. If behaviour changes on purpose, update the
  test and say why in the report.

## Layout and conventions

| Where | What |
| --- | --- |
| `packages/unistay_domain` | Pure Dart: models, rules, repository interfaces (`repositories/repositories.dart`). No Flutter, no Firebase. |
| `packages/unistay_core` | Firebase implementations, services (`services/uni_stay_services.dart`), state, translations, labels. |
| `packages/unistay_design_system` | Colours, theme, shared widgets (`SurfaceCard`, `Pill`, `ChoicePill`, `SmallButton`, `EmptyState`, `showToast`, `showConfirmDialog`). |
| `packages/unistay_shared_features` | Screens used by more than one app. |
| `apps/student_mobile` | Student app; also hosts the landlord screens in the combined app. |
| `apps/landlord_mobile`, `apps/admin_web_dashboard` | Landlord app, admin web app. |
| `functions` | Cloud Functions: wiring in `index.js`, logic in `lib/`, `node:test` tests in `test/`. |
| `firestore.rules`, `storage.rules`, `rules-tests/` | Security rules and their emulator tests. |

- **Every user-visible string is translated.** Add the key to both
  `packages/unistay_core/lib/src/l10n/app_en.arb` and `app_ar.arb` (the key sets must match; a
  test checks it), add `@key` placeholder metadata in the English file, then run
  `flutter gen-l10n` in `packages/unistay_core`. Use it as `context.l10n.key`.
- Layouts must work right to left: use `EdgeInsetsDirectional`, `PositionedDirectional`,
  `AlignmentDirectional`.
- Motion is 150 to 300 ms and off when `MediaQuery.maybeDisableAnimationsOf(context)` is true.
- Test fakes implement repository interfaces with `noSuchMethod`, so adding a method does not
  break them. New `UniStayServices` fields are optional named parameters.
- A new collection needs: a rules block, rules tests, cleanup in `functions/lib/erase.js` if it
  holds personal data, demo data in `functions/scripts/seed-demo.js`, and a line in
  `firebase/collections.dart`.
- Security rules allow only a limited number of document lookups per request. After adding a
  `get` or `exists`, run the whole rules suite.

## Verifying (Git Bash, from the repository root)

```bash
FLUTTER=/d/flutter/bin/flutter
(cd packages/unistay_domain && /d/flutter/bin/dart analyze && /d/flutter/bin/dart test)
(cd packages/unistay_core && $FLUTTER gen-l10n && $FLUTTER analyze && $FLUTTER test)
(cd packages/unistay_shared_features && $FLUTTER analyze && $FLUTTER test)
(cd packages/unistay_design_system && $FLUTTER analyze && $FLUTTER test)
(cd apps/student_mobile && $FLUTTER analyze && $FLUTTER test)
(cd apps/landlord_mobile && $FLUTTER analyze && $FLUTTER test)
(cd apps/admin_web_dashboard && $FLUTTER analyze && $FLUTTER test)
(cd functions && npm test)
```

Run the suites your change can affect. Rules and function integration tests use separate ports so
they do not disturb running emulators:

```bash
export JAVA_HOME="C:/Program Files/JetBrains/IntelliJ IDEA 2026.2/jbr"
export PATH="/c/Program Files/JetBrains/IntelliJ IDEA 2026.2/jbr/bin:$PATH"
bash docs/implementation/test-firebase.sh rules      # security rules
bash docs/implementation/test-firebase.sh functions  # functions on emulators
```

## Report format

End with: files changed; what you did per card step; commands run with pass and fail counts;
anything skipped, uncertain or different from the card. Report failures as they are.
