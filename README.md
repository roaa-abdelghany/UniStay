# 🎓 UniStay – AI-Powered Student Housing Platform

<img width="1024" height="1024" alt="WhatsApp Image 2026-09-01 at 5 03 01 PM" src="https://github.com/user-attachments/assets/192dfc02-d746-4c2a-b9a7-4b9946ce456d" />

UniStay is a modular Flutter monorepo for a student housing marketplace, with separate
student, landlord, and administrator applications.

## Workspace

- `apps/student_mobile` — student-facing Flutter application
- `apps/landlord_mobile` — landlord-facing Flutter application
- `apps/admin_web_dashboard` — web-oriented administration application
- `packages/unistay_domain` — pure Dart entities and repository contracts
- `packages/unistay_core` — networking, storage, errors, and shared utilities
- `packages/unistay_design_system` — shared theme tokens and custom widgets

## Getting started

Install Flutter and Dart, then install Melos and bootstrap the workspace:

```sh
dart pub global activate melos
melos bootstrap
melos analyze
```

Each application can also be run from its own directory with `flutter run`.
