# Padhora

**Padhora** (*padh* + *hora*, “study hours”) is a native Android study planner built with Flutter and a **serverless backend on Supabase's free tier** — no server to run, no monthly bill.

<img src="docs/branding/preview.png" alt="Padhora logo, launcher icons and splash screen" width="720">

Students plan topic-wise/subject-wise study slots, and the alarms are created automatically. They earn points for showing up, compete on a section leaderboard, chat with their own section, get exam dates and assignment reminders, and track attendance.

---

## What is in this repo

This is a standard Flutter project — the repo root is the app root, with every platform folder `flutter create` produces.

```
lib/                     all app code
  main.dart              app entry, splash, auth gate
  supabase_config.dart   ← put your project URL + publishable key here
  app_state.dart         data layer + points/leaderboard/streak logic
  services/alarms.dart   exact-alarm scheduler (OS notifications)
  screens/               onboarding, auth, today, schedule, chat, rank,
                         exams, assignments, attendance, notifications, more
  widgets/               shared UI
test/                    unit tests (models, clock formatting, attendance)
assets/branding/         logo.png — the mark shown in-app
pubspec.yaml             dependencies, app name, assets
analysis_options.yaml    lint rules

android/                 notifications, exact alarms, launcher icon, splash
  app/src/main/res/      mipmap-* icons, adaptive icon, launch/splash drawables
ios/                     Xcode project, AppIcon set, LaunchScreen
web/                     index.html, manifest.json, PWA icons
macos/  linux/  windows/ desktop runners with the same icon and app name

supabase/schema.sql      full database: tables, policies, triggers, storage
docs/branding/           logo source + icon/splash preview sheet
```

Run every Flutter command from the repo root.

---

## 1. Install the tools (one time)

| Tool | Version | Notes |
|---|---|---|
| Flutter SDK | 3.35 or newer (built with 3.50 / Dart 3.14) | https://docs.flutter.dev/get-started/install |
| Android SDK + platform-tools | API 34+ | Easiest via Android Studio, or `sdkmanager` |
| JDK | 17 | Bundled with Android Studio |

Check everything is green:

```bash
flutter doctor
```

## 2. Create the backend (free, ~5 minutes)

1. Sign up at **https://supabase.com** → **New project** (free plan, no card). Pick the region closest to your college.
2. Open **SQL Editor → New query**, paste the whole of [`supabase/schema.sql`](supabase/schema.sql), press **Run**. This creates every table, security policy, points trigger, the `materials` storage bucket and the 6 sample sections.
3. **Authentication → Sign In / Providers → Email**: turn **off** “Confirm email”.
   (With it on, students must click an emailed link before their first login — the app handles that message, but off is smoother for a campus launch.)
4. **Project Settings → API Keys**: copy the **Project URL** and the **publishable** key (it starts with `sb_publishable_`).
   If your project still shows the legacy JWT `anon` key and no publishable key, press **Create new API keys** — or just paste the `anon` key, it still works.

## 3. Connect the app

Open [`lib/supabase_config.dart`](lib/supabase_config.dart) and paste them:

```dart
static const String url = 'https://abcdefgh.supabase.co';
static const String publishableKey = 'sb_publishable_...';
```

Or leave the file untouched and pass them at build time:

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://abcdefgh.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

The **publishable** key is safe to ship: it only reaches what Row Level Security allows, so every student still sees only their own section's data.

> **Never** put the **secret** key (`sb_secret_...`, formerly `service_role`) in the app. It bypasses every policy and belongs on a server only. The app never asks for it.
>
> Supabase is retiring the legacy `anon` / `service_role` JWT keys, so new projects should start on `sb_publishable_…` / `sb_secret_…`. The app reads `SUPABASE_PUBLISHABLE_KEY` and still accepts `SUPABASE_ANON_KEY` if you already scripted it.

## 4. Run it

```bash
flutter pub get
flutter run            # phone plugged in with USB debugging, or an emulator
```

## 5. Build the APK

```bash
flutter build apk --release
```

Output: **`build/app/outputs/flutter-apk/app-release.apk`** (~25 MB, all CPUs).

Smaller per-CPU APKs (recommended if you share the file directly):

```bash
flutter build apk --release --split-per-abi
# app-arm64-v8a-release.apk → almost every phone from ~2018 on
```

Install on a phone: copy the `.apk`, tap it, allow “Install unknown apps” for your file manager. With a USB cable: `flutter install --release`.

The release build is signed with the debug keystore (see `android/app/build.gradle.kts`) — perfect for sideloading and testing. For Play Store uploads you'll add your own keystore and build `appbundle` instead; that is a separate step and was intentionally left out.

### Other platforms

The same codebase builds for every target; each just needs its own toolchain (`flutter doctor` tells you what is missing).

```bash
flutter build web --release          # → build/web/ (deploy anywhere static)
flutter build ios --release          # macOS + Xcode only, needs a signing team
flutter build macos --release
flutter build linux --release
flutter build windows --release
```

The Android build is the one wired end-to-end here: exact-alarm notifications, adaptive launcher icons and the Android 12 splash theme. The iOS, web and desktop folders carry the Padhora icon, name and (on iOS) launch screen, but no device testing has been done on them — and `flutter_local_notifications` needs extra iOS/permission setup before alarms fire there.

## 6. Make someone a section admin

Admins can publish section-wide timetable slots, exams and assignments (everyone in that section gets them plus a notification). Promote a student after they sign up:

```sql
-- Supabase → SQL Editor
update public.profiles set role = 'admin' where email = 'class.rep@college.edu';
```

They sign out / in and get the admin controls. To add or rename sections, edit the `public.sections` table — the signup screen reads it live.

---

## Feature map

| Requirement | How it works |
|---|---|
| Topic/subject-wise schedule + automatic alarms | Add a slot in **Schedule**. Study block → alarm at start; class → alarm 30 min before **and** at start. Alarms are real OS notifications (`flutter_local_notifications`, exact alarms, survive reboot) and are rescheduled for 3 weeks ahead every time the timetable changes. |
| Feasible timetable view | Week strip with per-day dots, a day timeline with time rails, a “week at a glance” overview and a “next up” card on Today. |
| Points on completion | Complete a study block **+10**, a class **+8**, attendance **+5**, assignment on time **+25** (late **+5**), referral **+100 each**. Points are awarded by Postgres triggers, so a tampered client can't inflate them. |
| Leaderboard | **Rank** tab: section / all sections, this week / all time, podium + your live rank. |
| Intro + login/registration | 3-slide animated intro (shown once), then a login/register screen with section picker and referral field. |
| Referrals | Every profile gets a code (`AARA3F21`). New signups with a code give **+100 to both**; the code is copied/shared from **More**. |
| Alarms & push notifications | Local exact alarms for classes, study blocks, exams and assignment deadlines. In-app notification centre for section broadcasts (timetable/exam/assignment changes). |
| Exam schedule | **More → Exam schedule**: next-exam countdown banner, upcoming/past tabs, room/hall/time, reminders 20 h and 2 h before. Admins publish for the whole section. |
| Group chat per section | **Section** tab: realtime chat (Supabase Realtime), file sharing for notes/PYQs (Storage, 15 MB per file), author names/colours, admin badge, day separators. |
| Admin adds to timetable → everyone | Toggle **“Add for whole section”** in the new-slot sheet (admins only). The slot appears for every student in the section with a notification. |
| Assignment reminders 24/12/6 h | When an assignment is added, three reminders are scheduled per student at −24 h, −12 h, −6 h; submitting marks it done and stops nothing else. |
| Class reminder 30 min before | Every `kind = class` slot gets a 30-minute warning + a start-time ping. |
| Attendance + percentage | **More → Attendance**: mark present/absent/cancelled per subject for today, per-subject rings, overall %, “attend N more to reach 75%”, and a log. |

---

## How the “no server” part works

- **Database, auth, storage, realtime chat, leaderboard, notifications**: Supabase free tier (500 MB database, 1 GB files, 50k monthly users, no card).
- **Alarms and assignment/class reminders**: generated **on the device** from your timetable — they need no backend and fire with the app closed or offline.
- **Points**: computed by database triggers (`completions`, `attendance`, `submissions`, referrals), with RLS so a student can only write their own rows and a trigger stops anyone editing their own points or role.

One free-tier caveat: a Supabase project with **zero traffic for 7 days** is paused. Open the project in the dashboard and press **Restore** — data is intact. A live app never hits this.

---

## Notes, limits and troubleshooting

- **No notification on Android?** The first run asks for notification + exact-alarm permission. If you tapped “Don't allow”, enable it in Android Settings → Apps → Padhora → Notifications / Alarms & reminders. Some OEMs (Xiaomi, Oppo, Vivo) also need “Autostart” / battery “Unrestricted” for background alarms. **More → Alarms & permissions** re-requests and sends a test notification.
- **Signup says “check your email”** → email confirmation is still on in Supabase (step 2.3).
- **“You don't have permission for that action”** → you're not an admin for that section (step 6), or you changed sections.
- **Sections list is empty on signup** → the SQL script wasn't fully run; re-run `supabase/schema.sql` (it's idempotent).
- **Exact alarms on Android 14+** → `SCHEDULE_EXACT_ALARM` is requested at runtime; without it the app falls back to inexact alarms (still fires, may be a few minutes late).
- **Timezone** — the phone's timezone is used for the alarm wall-clock; the server only stores dates/times.

## What was verified here

- `flutter analyze` → **0 errors, 0 warnings** (only style infos).
- `flutter test` → 4/4 model/date/attendance unit tests pass.
- Launcher icon (legacy square + round + Android 8 adaptive foreground/background) and the launch/splash screen were generated and checked as PNGs; they have **not** been seen on a real launcher or device.
- The Android manifest, Gradle desugaring and notification receivers are configured exactly as `flutter_local_notifications` v23 documents.
- **Not verified:** no APK was built and no device/emulator run in this environment, and the app has not been exercised against a live Supabase project. Expect to run `flutter pub get` and `flutter build apk` locally; anything device-specific (alarm delivery, realtime chat) needs a real run.
