# MediRemind

**Medicine reminders for elderly patients, with alerts to family when a dose is missed.**
CSE 464 Mobile App Development project, East Delta University, Fall 2026.

> Screenshot / GIF banner goes here once the UI is running.
> Release APK: _link added at Week 11 (GitHub Releases)._

## Team

| Member | ID | Role | GitHub |
| --- | --- | --- | --- |
| Mahbubul Alam | 223011012 | Team Lead, Backend, AI features | [@Deadfish54](https://github.com/Deadfish54) |
| Rajashree Rudra | 223014712 | UI/UX, Frontend, State management + QA | _add link_ |

## Tech stack

| Layer | Choice |
| --- | --- |
| Framework | Flutter 3.x, Dart 3.x, Material Design 3 |
| State management | Riverpod 2.x (`flutter_riverpod`) |
| Navigation | go_router |
| Backend | Firebase Auth, Cloud Firestore (Storage, FCM, Cloud Functions added later) |
| Testing | flutter_test (unit + widget), integration_test (later) |

## Getting started

**Prerequisites:** Flutter 3.24+ (`flutter --version`), Android Studio (with an emulator) or an Android phone.

```bash
# 1. Clone and switch to the dev branch
git clone https://github.com/Deadfish54/mediremind.git
cd mediremind
git checkout dev

# 2. Add the two Firebase config files (shared privately by the team lead, never committed):
#    lib/firebase_options.dart
#    android/app/google-services.json

# 3. Install packages and run
flutter pub get
flutter run
```

Firebase project: `mediremind-1f7fa` (Auth: Email/Password, Firestore in asia-south1). Security rules live in `firestore.rules` and are published in the console.

### Run tests

```bash
flutter test
```

## Features

| Status | Feature |
| --- | --- |
| ✅ | Email/password sign-up with Patient/Caregiver role, login, password reset, session persistence |
| ✅ | Today screen with dose cards, Taken/Skip, missed-dose label, loading/error/empty states |
| ✅ | Data models, schedule/adherence/refill logic, Firestore + Storage security rules |
| ✅ | Add Medicine as a 4-step guided form (type tiles, Morning/Afternoon/Night presets, duration, stock) |
| ✅ | Scan to add: photo of the box → ML Kit on-device OCR → name, strength and type filled in |
| ✅ | Elder-friendly redesign: teal theme, progress ring, time-of-day sections, "Medi" animated mascot |
| ✅ | Brand polish: app icon, splash screen, Plus Jakarta Sans, wave header and backdrop, account menu |
| ✅ | Undo after Taken/Skip, refill warnings, medicine details: update stock, edit, "Stop this medicine" |
| ✅ | Local dose reminders: grouped per time, skip doses already taken, survive reboot, permission banner |
| ✅ | Offline-safe dose logging, live clock (missed/next update, midnight rollover), large-text layout |
| ✅ | Voice reminders (Android) in Bangla, English or both: speaks 5 minutes before each dose, also with the app closed; switch, language and sample in the account menu |
| ✅ | Four tabs (Today, Medicines, Report, Settings) with back-to-Today, kept state and an Add button where medicines are listed |
| ✅ | Report for 7 or 30 days: percent taken, day-by-day bars, per medicine, missed doses, full days in a row |
| ✅ | Share the report with a doctor (WhatsApp, email, SMS...); copied instead where sharing is not possible |
| ✅ | Refill reminders when a medicine is running low, and "Remind me in 10 min" on dose reminders (works with the app closed) |
| ✅ | Settings: profile, reminder permissions with one-tap fixes, voice, change password, sign out |
| ✅ | Backgrounds that follow the day: sunrise, afternoon, sunset and starry night, in light and dark mode, with text contrast checked by tests |
| ⏳ | Offline cache with Hive (Week 6–7) |
| ⏳ | QR pairing, caregiver dashboard, FCM missed-dose alerts (Week 4–5, 8) |
| ⏳ | Gemini medicine explainer via Cloud Function (Week 9–10) |

## Architecture

Feature-first folders; each feature splits into `domain` (pure models and logic), `data` (Firebase repositories) and `presentation` (widgets). UI reads state only through Riverpod providers, so repositories can be swapped for fakes in tests.

```
lib/
├── main.dart                     Firebase init + ProviderScope
├── app.dart                      MaterialApp.router, light/dark theme
├── core/
│   ├── router/app_router.dart    go_router + auth redirect
│   ├── theme/app_theme.dart      M3 theme, large text, 48dp+ buttons
│   ├── utils/validators.dart     form validation
│   └── widgets/                  Loading / Error / Empty views, MediBuddy mascot
└── features/
    ├── auth/                     AppUser model, AuthRepository, login/register/reset screens
    ├── medications/              Medication, DoseLog, ScheduleLogic, repository, Today + Medicines + Add Medicine
    ├── reminders/                ReminderPlanner, notifications, voice reminders (Kotlin side in android/…/voice)
    ├── reports/                  AdherenceReport (pure logic) + Report tab
    ├── settings/                 Settings tab
    ├── shell/                    AppShell: bottom navigation around the four tabs
    └── scan/                     ML Kit text scanner + MedicineTextParser (box text → name/strength/type)
test/
├── unit/                         schedule logic, reports, reminders, voice, JSON models, validators, text parser
└── widget/                       all four tabs, DoseCard, LoginScreen, AddMedicineScreen, voice settings, backdrop contrast
```

## Git workflow

- `main` — release-ready only, merged from `dev` by Pull Request
- `dev` — integration branch
- `feature/<name>`, `fix/<name>` — one branch per task, PR into `dev`, reviewed by the other member
- Commit messages: `feat:`, `fix:`, `docs:`, `style:`, `test:`, `refactor:`

## Known issues / next steps

- Google Sign-In not wired up yet (planned with Week 4–5 auth work).
- Reports work out missed doses from the schedule. Medicines added before the Report tab existed count from their start date.
- Voice reminders are Android only. Bangla needs the free Bangla voice on the phone (the app offers to add it, and speaks English until then). They need "Alarms & reminders" to be allowed, and stay quiet on silent, in Do Not Disturb and during calls.

## Credits

Open-source packages are listed in `pubspec.yaml`; licences will be listed in the final report.
