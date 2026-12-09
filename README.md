# Padhora

**Padhora** (*padh* + *hora*, “study hours”) is a native Android study planner built with Flutter and a **serverless backend on Supabase's free tier** — no server to run, no monthly bill.

<img src="docs/branding/preview.png" alt="Padhora logo, launcher icons and splash screen" width="720">

Students plan topic-wise/subject-wise study slots, and the alarms are created automatically. They earn points for showing up, compete on a section leaderboard, chat with their own section, share notes and PYQs, ask and answer doubts, get exam dates and assignment reminders, and track attendance. A stats tab turns all of it into streaks, planned-vs-completed hours and badges, and the app keeps working offline with cached data and a replay queue.

---

## What is in this repo

This is a standard Flutter project — the repo root is the app root, with every platform folder `flutter create` produces.

```
lib/                     all app code
  main.dart              app entry, splash, auth gate, push deep links
  supabase_config.dart   ← put your project URL + publishable key here
  models.dart            timetable/exam/assignment/attendance models
  models_extra.dart      resources, doubts, badges, topics, archives, search
  app_state.dart         data layer, points/leaderboard/streak, offline sync
  services/alarms.dart   exact-alarm scheduler (OS notifications)
  services/ics.dart      RFC 5545 calendar export + share sheet
  services/revision.dart exam revision scheduler (pure Dart)
  services/local_cache.dart  sqflite mirror + offline write queue
  services/push.dart     FCM registration and notification taps
  services/home_widget_sync.dart  home-screen widget data + background action
  screens/               onboarding, auth, today, schedule, chat, rank,
                         stats, resources, doubts, exams, revision planner,
                         assignments, attendance, focus timer, search,
                         manage members, semester archive, notifications, more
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
2. Open **SQL Editor → New query**, paste the whole of [`supabase/schema.sql`](supabase/schema.sql), press **Run**. This creates every table, security policy, points trigger, the `materials` storage bucket and the group functions. No groups are pre-seeded — a section admin creates the first one from inside the app (step 6).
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

### Android 36 target (why the versions are pinned)

The app and every plugin compile against **Android API 36**. Two places enforce it:

- `android/app/build.gradle.kts` sets `compileSdk = 36` and `targetSdk = 36` instead of following the Flutter default, and `android/build.gradle.kts` applies 36 to every plugin module too, so no dependency can quietly pull the build onto a newer platform.
- `pubspec.yaml` pins each plugin to an exact version (no `^`), because the newest release of a plugin can ask for the next API level. Upgrade one package at a time, check its changelog for the required `compileSdk`, and raise the Gradle numbers only when the whole set supports the new level.

The CI workflow installs `platforms;android-36` and `build-tools;36.0.0` on the runner before it builds, so the APK is always produced against the same platform.

### Download an APK built by CI

Every push runs [`.github/workflows/android-build.yml`](.github/workflows/android-build.yml): it installs the Flutter/Android toolchain, runs `flutter analyze --no-fatal-infos`, `flutter test`, builds `app-release.apk` and uploads it as a workflow artifact.

1. Open the repository's **Actions** tab.
2. Pick the latest **Android APK** run (green tick).
3. Scroll to **Artifacts** and download `padhora-apk-<commit-sha>`.
4. Unzip it and install `padhora-<short-sha>.apk` on the phone (allow “Install unknown apps”).

No repository secrets are needed: the publishable Supabase URL/key are compiled in from `lib/supabase_config.dart`. Builds are signed with the debug keystore, which is fine for sideloading but not for the Play Store.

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

## 6. Create the first group

Sections are **not** picked during registration. Every student signs up with just name, email, password (and an optional referral code), then lands on **Find your group**.

1. The class rep (or whoever runs the group) signs up and taps **Create a group** on that screen — name it (e.g. *CSE 3 · Section A*), pick branch and year. Creating it makes them its **section admin** and puts them in it.
2. Tap **Your group** (or **More → Your group**) and press **Copy code** / **Copy message** to share the invite. Anyone signed in can paste that code on the same screen to join; the search box finds the group by name or branch too, but joining always needs the invite. Joining a second group adds it to **Your groups** — it does not take you out of the first one. Shared timetable slots, exams, assignments, resources and doubts are then merged from every group you belong to; the open group only decides where new items are created and which chat you see.
3. The admin can press **Reset invite code** if a code leaks.

Students who are not ready to join can press **Continue without a group** on that screen: they get the main tabs with a personal timetable and its alarms (slots stay private until they join a group), and **More → Your group** lets them join later. Exams, assignments, resources, doubts and the group chat need a group. Section admins keep the shared timetable controls, and every member can add exams and assignments manually — editing/deleting is limited to whoever added the entry or the admin.

### Admin tools

Section admins get **More → Manage members**: promote or demote co-admins, remove a member (they keep their personal timetable and can rejoin with a fresh invite), and transfer primary ownership. These run through `SECURITY DEFINER` RPCs (`section_members`, `set_member_role`, `remove_section_member`, `transfer_section_ownership`), so the rules are enforced by Postgres, not the app. Students can belong to several groups: **Your groups** lists them all with the active one marked, **Switch** changes which group the timetable, chat, exams and assignments show, and the leave button removes just that one membership.

You can still bootstrap an admin from SQL (for example after the rep changes):

```sql
-- Supabase → SQL Editor
update public.profiles set role = 'admin' where email = 'class.rep@college.edu';
```

---

## 7. Optional: real push notifications (FCM)

Local alarms work with no setup. Real push (delivered while the app is closed) needs Firebase:

1. Create a Firebase project and add an **Android** app with the package name `com.harshit.padhora`.
2. Download `google-services.json` into **`android/app/`** (it is git-ignored — never commit it).
3. Apply the Gradle plugin in `android/settings.gradle.kts` and `android/app/build.gradle.kts`:

```kotlin
// settings.gradle.kts
id("com.google.gms.google-services") version "4.4.2" apply false

// android/app/build.gradle.kts (plugins block)
id("com.google.gms.google-services")
```

4. Add the service-account JSON from **Firebase → Project settings → Service accounts → Generate new private key** as Edge Function secrets and deploy:

```bash
supabase secrets set FCM_SERVICE_ACCOUNT="$(cat service-account.json)" \
                     FCM_PROJECT_ID=your-firebase-project-id \
                     PUSH_WEBHOOK_SECRET=any-long-random-string
supabase functions deploy send-push --no-verify-jwt
```

5. In **Supabase → Database → Webhooks**, create a webhook on `public.notifications` for `INSERT` pointing at the function URL, with header `x-webhook-secret: <the secret above>`.

Without these steps the app still runs: `PushService` catches the missing Firebase config and simply does not register a token.

## 8. Android home-screen widget

The widget source is native (`TodayWidgetProvider.kt`, `res/layout/today_widget.xml`, `res/xml/today_widget_info.xml`) and already registered in `AndroidManifest.xml`. Add it from the launcher's widget picker. The Flutter side refreshes it after every load (`services/home_widget_sync.dart`), and the **Mark present** button calls the background Dart callback to write today's attendance.

---

## Feature map

| Requirement | How it works |
|---|---|
| Topic/subject-wise schedule + automatic alarms | Add a slot in **Schedule**. Study block → alarm at start; class → alarm 30 min before **and** at start. Alarms are real OS notifications (`flutter_local_notifications`, exact alarms, survive reboot) and are rescheduled for 3 weeks ahead every time the timetable changes. |
| Feasible timetable view | Week strip with per-day dots, a day timeline with time rails, a “week at a glance” overview and a “next up” card on Today. |
| Points on completion | Complete a study block **+10**, a class **+8**, attendance **+5**, assignment on time **+25** (late **+5**), referral **+100 each**, focused time **+2 per 5 minutes** (max 4 rewarded hours a day). Points are awarded by Postgres triggers, so a tampered client can't inflate them. Deleting a completed slot or assignment takes those points back, so completing and deleting can't farm the leaderboard (semester archiving keeps lifetime points). |
| Pomodoro focus timer | Open **More → Tools → Pomodoro focus timer**, or tap the timer icon on any timetable slot to start from that subject: 25-minute focus blocks with 5-minute breaks. The timer pauses itself when you leave the app, so only foreground time counts. Saving a session of 5+ minutes stores the real focused minutes, and the database trigger turns them into points. |
| Stats tab | **Stats** tab: current/longest streak, a 12-week activity calendar, this week vs last week points, your section's weekly average, planned vs completed hours per subject, and unlocked/locked badges. |
| Auto attendance + 75% warning | When a `kind = class` slot ends, **Today** asks Present/Absent in one tap and the database awards the +5 only on that confirmation (re-toggling can't farm points). A banner warns when a subject drops below 75%. |
| ICS calendar export | **More → Export to Calendar (.ics)** writes a valid RFC 5545 file with your weekly classes/study blocks (RRULE) and upcoming exams, then opens the native share sheet. |
| Section resources | **More → Resources** with Notes / PYQs / Syllabus tabs, subject filters, search, upvotes and file upload to the existing `materials` bucket (15 MB per file). If you belong to several groups, files from all of them are listed together and each row names its group. |
| Doubts Q&A | **More → Doubts**: ask by subject (optional image), answer classmates, and let the asker or a section admin pin an **Accepted Answer**. The author is notified in-app. With several groups the board shows every group's questions; new ones go to the open group. |
| Global search | Search icon on Today or **More → Search everything**: one query across timetable, exams, assignments, chat, resources and doubts, grouped by category. |
| Achievement badges | `badges` + `user_badges` with triggers for a 7-day streak, 100% subject attendance (min 10 classes), 10 on-time assignments and a top-3 weekly rank. Shown on the profile and Stats. |
| Offline-first | `timetable`, `exams`, `assignments`, `attendance` and `resources` are mirrored in SQLite, so a cold start paints cached data immediately. Writes that fail offline are queued and replayed when connectivity returns. |
| Push notifications | FCM tokens are stored in `user_push_tokens` (private by RLS). The `send-push` Edge Function sends notifications on section broadcasts, exams/assignments, mentions and accepted answers; taps deep-link into Doubts or Notifications. |
| Exam revision planner | On an exam, open the planner (sparkle icon), paste the syllabus (one topic per line), and generate 45-minute study slots in your free windows before the exam — alarms included. |
| Semester rollover | **More → Semester archive** snapshots the active timetable, exams, assignments and attendance, then clears them. Points, badges and profile survive; past semesters stay as read-only history. |
| Android home widget | A native widget shows today's next class/study block and a one-tap **Mark present** action that writes attendance in the background even when the app is closed. |
| Leaderboard | **Rank** tab: section / all sections, this week / all time, podium + your live rank. |
| Intro + login/registration | 3-slide animated intro (shown once), then a login/register screen with just name, email, password and referral field — no section asked. |
| Groups, joined after signup | **Find your group** screen: search the directory, paste an invite code, or create a group (you become its section admin). **Continue without a group** skips it with a solo timetable; **More → Your group** joins later. You can join several groups: **Your groups** lists them with an **Active** badge, **Switch** changes the group every screen shows, and the leave button removes that one membership (transfer ownership first if you own it). **Copy code** / **Copy message** / **Reset invite code** live in **More → Your group** (there is no web link — the app takes the code). Joining another group never leaves the first one, and the **Group filter** chips let you view any mix of them together. |
| Referrals | Every profile gets a code (`AARA3F21`). New signups with a code give **+100 to both**; the code is copied/shared from **More**. |
| Alarms & push notifications | Local exact alarms for classes, study blocks, exams and assignment deadlines. In-app notification centre for section broadcasts (timetable/exam/assignment changes). |
| Exam schedule | **More → Exam schedule**: next-exam countdown banner, upcoming/past tabs, room/hall/time, reminders 20 h and 2 h before. Exams from all your groups are merged; any member can add one to the open group, and the author or that group's admin can edit/remove it. |
| Group chat per section | **Section** tab: realtime chat (Supabase Realtime), file sharing for notes/PYQs (Storage, 15 MB per file), author names/colours, admin badge, day separators. When you belong to more than one group, chips under the header switch the chat between them, so you can read and post in each group without changing the open one. An unread badge on the Section tab counts messages posted since you last opened each chat. |
| Several groups on one screen | **Group filter** chips at the top of Today, Schedule, Exams, Assignments, Resources and Doubts. **All N groups** is the default; tap a group to narrow the view, tap more groups to combine them. The choice is remembered per account. Shared timetable slots, exams, assignments and files from every selected group are merged, and each row names its group when it came from a group that is not the open one. |
| One slot, several groups | Admins who run more than one group can switch **Add for whole section** on in the new-slot sheet and tick the groups that should get the slot, so the same class is published to every section in one step. |
| Admin adds to timetable → everyone | Toggle **“Add for whole section”** in the new-slot sheet (admins only). The slot appears for every student in the section with a notification. |
| Assignment reminders 24/12/6 h | When an assignment is added, three reminders are scheduled per student at −24 h, −12 h, −6 h; submitting marks it done and stops nothing else. |
| Class reminder 30 min before | Every `kind = class` slot gets a 30-minute warning + a start-time ping. |
| Attendance + percentage | **More → Attendance**: mark present/absent/cancelled per subject for today, per-subject rings, overall %, “attend N more to reach 75%”, and a log. |

---

## How the “no server” part works

- **Database, auth, storage, realtime chat, leaderboard, notifications**: Supabase free tier (500 MB database, 1 GB files, 50k monthly users, no card).
- **Push delivery**: an optional Supabase Edge Function (`supabase/functions/send-push`) relays new `notifications` rows to FCM. It needs a Firebase service account; local alarms still cover the no-Firebase case.
- **Alarms and assignment/class reminders**: generated **on the device** from your timetable — they need no backend and fire with the app closed or offline.
- **Points**: computed by database triggers (`completions`, `attendance`, `submissions`, referrals), with RLS so a student can only write their own rows and a trigger stops anyone editing their own points or role.

One free-tier caveat: a Supabase project with **zero traffic for 7 days** is paused. Open the project in the dashboard and press **Restore** — data is intact. A live app never hits this.

---

## Notes, limits and troubleshooting

- **No notification on Android?** The first run asks for notification + exact-alarm permission. If you tapped “Don't allow”, enable it in Android Settings → Apps → Padhora → Notifications / Alarms & reminders. Some OEMs (Xiaomi, Oppo, Vivo) also need “Autostart” / battery “Unrestricted” for background alarms. **More → Alarms & permissions** re-requests and sends a test notification.
- **Signup says “check your email”** → email confirmation is still on in Supabase (step 2.3).
- **“You don't have permission for that action”** → you're not an admin for that section (step 6), or you changed sections.
- **“Find your group” shows nothing** → no group exists yet. Create one there (you become its admin), or ask the admin for their invite code. You can also press **Continue without a group** and join later from **More → Your group**. If the SQL script wasn't run past section 13, re-run `supabase/schema.sql` (it's idempotent).
- **Solo timetable slot won't save** → the database predates personal slots; re-run `supabase/schema.sql` so `timetable.section_id` becomes optional (section 4).
- **Deleting a completed task keeps its points** → the database predates section 22 of the schema; re-run `supabase/schema.sql` (idempotent). After that, deleting a completed slot or assignment reverses its award.
- **Focus timer says it could not save, or stats are empty** → the database predates focus sessions; re-run `supabase/schema.sql` (it's idempotent) so section 6b adds `focus_sessions`. The app keeps working until then, it just has no focus history.
- **“That invite code does not match any group”** → codes are case-insensitive but must be current; ask the admin to re-copy the link after a reset.
- **“Your groups” lists only one group, or there is no leave button** → the database predates section 23 of the schema; re-run `supabase/schema.sql` so `section_memberships`, `my_groups()`, `switch_section()` and `leave_section()` exist (idempotent).
- **Timetable, exams, assignments, resources or doubts only show the open group** → the database predates section 24; re-run `supabase/schema.sql` so the read policies use `is_section_member()`. Until then the app still works, it just shows one group at a time.
- **The chat switcher shows one group, or says you have no permission** → the database predates section 25; re-run `supabase/schema.sql` so the `messages` policies accept any group you belong to. Chat still works for the open group until then.
- **“Transfer ownership before leaving this group”** → a group's owner cannot leave it: in **More → Manage members** transfer ownership to another member first, then leave.
- **Nobody can see Resources / Doubts / badges / stats** → the database predates those tables. Re-run the whole of `supabase/schema.sql` (sections 14–21 are new and idempotent).
- **Attendance saves but points don't move** → re-run the schema; the new triggers (`attendance_confirm_points`, badge triggers) live there.
- **Push notifications never arrive** → Firebase is not configured or the webhook is missing. Check `google-services.json`, the function secrets and the `notifications` webhook (section 7).
- **Widget says “No upcoming slot”** → open Padhora once after installing; the widget is filled on load. On some launchers re-add the widget after reinstalling.
- **Offline queue not flushing** → the queue replays on the next connectivity change or app start. If a write keeps failing it is usually a permission error rather than the network; pull to refresh to see the real message.
- **Older database already has sections** → the script backfills an invite code for each one, so members join via invite from then on.
- **Exact alarms on Android 14+** → `SCHEDULE_EXACT_ALARM` is requested at runtime; without it the app falls back to inexact alarms (still fires, may be a few minutes late).
- **Timezone** — the phone's timezone is used for the alarm wall-clock; the server only stores dates/times.

## What was verified here

- `flutter analyze` → **0 errors, 0 warnings** (only style/deprecation infos).
- `flutter test` → 11/11 unit tests pass (models, dates, attendance, focus points, ICS export, revision planner, merged row labels).
- Gradle configuration of the Android project succeeds. `android/force-compile-sdk-36.gradle` raises `compileSdk` to 36 on every Android library module, because `firebase_core`, `firebase_messaging`, `flutter_timezone`, `home_widget`, `jni` and `jni_flutter` still declare 34 or 35. The four plugins with Java sources (`firebase_core`, `firebase_messaging`, `flutter_timezone`, `home_widget`) were compiled with SDK auto-download turned off and only the android-36 platform installed, and the build passed — so they really compile against 36.
- `supabase/schema.sql` re-ran cleanly on a fresh database; 16/16 merged-group checks passed: an account in two groups saw both groups' exams, shared timetable slots, resources and doubts, chat stayed on the open group, other students' personal slots stayed private, role checks used the row's own group, and join/leave still worked.
- The **entire** `supabase/schema.sql` was run twice against an embedded Postgres (proving the re-run is clean), then exercised: 22/22 checks for invite groups, resources + upvote counting, doubts + accepted-answer notifications, admin RPCs, pending→present attendance points, all badge triggers, push-token privacy and semester archiving.
- **Not verified:** no APK was built and no device/emulator run happened here. The timer, stats, resources, doubts, search, archive, widget and FCM flows have not been seen on screen, and FCM delivery requires the Firebase setup above.
- Launcher icon (legacy square + round + Android 8 adaptive foreground/background) and the launch/splash screen were generated and checked as PNGs; they have **not** been seen on a real launcher or device.
- The Android manifest, Gradle desugaring and notification receivers are configured exactly as `flutter_local_notifications` v22 documents.
- **Not verified:** no APK was built and no device/emulator run in this environment, and the app has not been exercised against a live Supabase project. Expect to run `flutter pub get` and `flutter build apk` locally; anything device-specific (alarm delivery, realtime chat) needs a real run.
