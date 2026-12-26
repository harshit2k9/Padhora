# Padhora

**Padhora** (*padh* + *hora*, “study hours”) is your study planner and section hub built for students. Plan topic-wise or subject-wise study blocks and classes, get automatic alarms and reminders, earn points for showing up, climb the leaderboard, chat with your classmates, share notes and PYQs, and ask or answer doubts — all while keeping your data cached so everything works smoothly even offline.

---

## Getting Started

1. **Create your account:** Open the app, swipe through the quick intro, and sign up with your name, email, and password (plus a referral code if you have one — you and your friend both get **+100 points**).


2. **Join or create a group (or start solo):**
* **Join a group:** Search by name or branch and paste the invite code your class rep or group admin shared.


* **Create a group:** Tap **Create a group**, enter the section, college and grad year. Padhora builds the standard name, like `Section(MCE-2) - College (DTU) - Grad Year ('30)`. You become that group's admin with an invite code you can share right away.


* **Go solo first:** Tap **Continue without a group** to start with a personal timetable and alarms, then join a group anytime from **More → Your group**.




3. **Belong to multiple groups:** You can join more than one group without leaving your first one. Use **More → Your groups** to switch which group is active, or use the **Group filter** chips at the top of screens to combine items from multiple groups at once.



---

## What You Can Do in Padhora

### Study Schedule, Alarms & Focus

* **Timetable & automatic alarms:** Add classes and study blocks in **Study plan**. Study blocks run every day from their start date with a topic, and ring at start time. Classes repeat weekly on chosen days from the first date (with an optional end date), and ring 30 minutes before and at start time. Edits and deletions ask whether to change only that day or every day. Alarms are scheduled ahead as real OS notifications and stay active even when the app is closed or offline.


* **Today & Next Up:** See what is coming up next, check your week strip and day timeline, and confirm attendance (Present/Absent) with one tap when a class finishes.


* **Focus mode:** Start a session from **More → Tools → Pomodoro focus timer** or directly from a timetable slot. Pick a 25/5 preset, a 50/10 preset or your own minutes. Focus mode turns Do Not Disturb on, keeps the screen on, plays a looping focus track (calm piano, lofi beats or soft rain, with its own volume slider), and shows a notification while the timer runs in the background. You can also pick the apps that are allowed; Padhora closes the other apps until the session stops. Save the session to earn points for your focused minutes.


* **Screen time:** **More → Tools → Screen time** shows today's phone time, split into time in your focus-allowed apps and time in other apps. It also shows the last seven days and a daily limit for "other apps", with a warning when you go over it. It needs Android usage access; the screen shows a checklist for that permission. Focus mode uses usage stats for reminders and never uses an accessibility service, so payment apps are not blocked.

* **Exam revision planner:** Open an exam, paste your syllabus topics (one per line), and automatically generate 45-minute study blocks — complete with alarms — in your open windows before exam day.


* **Calendar export (.ics):** Export recurring classes, study blocks, and upcoming exams from **More → Export to Calendar (.ics)** and share them to your calendar app.



### Points, Streaks, Badges & Leaderboard

* **Earn points for real progress:**
* Complete a study block: **+10**
* Complete a class: **+8**
* Confirm attendance: **+5**
* Submit an assignment on time: **+25** (late: **+5**)
* Refer a friend: **+100** each
* Focused study time: **+2 per 5 minutes** (up to 4 rewarded hours per day)
* *Note:* Deleting a completed slot or assignment deducts those points so scores stay fair, while semester archiving preserves your lifetime points.




* **Stats & badges:** Track your current and longest streaks, 12-week activity calendar, weekly point comparison, planned vs. completed hours per subject, today's screen time, and badges (such as a 7-day streak, 100% attendance across at least 10 classes, 10 on-time assignments, or a top-3 weekly finish) in the **Stats** tab.


* **Leaderboard:** Check the **Rank** tab to view section or all-section rankings for this week or all time, complete with podium standings and your live rank.



### Section Collaboration, Exams & Attendance

* **Section chat:** Chat in real time on the **Section** tab, share notes or PYQs (up to 15 MB per file), see day separators and admin tags, and switch between groups you belong to using the chips under the header.


* **Resources:** Browse or upload Notes, PYQs, and Syllabus files (up to 15 MB each) in **More → Resources**, filter by subject or group, search, and upvote helpful uploads.


* **Doubts Q&A:** Post questions by subject (with an optional image), help classmates with answers, and let the question asker or a section admin mark an **Accepted Answer** in **More → Doubts**.


* **Exams & assignments:** View countdowns, rooms, and past/upcoming exams in **More → Exam schedule** (with reminders 20 hours and 2 hours ahead), and get assignment reminders 24, 12, and 6 hours before deadlines.


* **Attendance tracker:** Log present, absent, or cancelled classes in **More → Attendance**, view per-subject and overall percentages, see how many classes you need to attend to hit 75%, and get a warning if a subject drops below 75%.


* **Global search & semester archive:** Search across your timetable, exams, assignments, chat, resources, and doubts from **Today** or **More → Search everything**, and snapshot past semesters into read-only history via **More → Semester archive**.



### Android Home Widget & Offline Support

* **Home-screen widget:** Add the Padhora widget from your phone's home screen to see your next class or study block and mark attendance with one tap without opening the full app.


* **Works offline:** Your timetable, exams, assignments, attendance, and resources are cached locally so the app opens fast with saved data and syncs changes made offline once your connection returns.



---

## Music Credits

The three focus tracks are free to use under the CC0 1.0 licence (public domain), from Freesound:

* Calm piano — "Dunes" by Andrewkn.
* Lofi beats — "Vanilla Lofi Beat" by Seth_Makes_Sounds.
* Soft rain — "light rain ambience" by seth-m.




* **Focus mode does not mute alerts or remind you about other apps:** Open the focus screen and check the **Permissions** card. Do Not Disturb access and usage access each have an **Allow** button. Padhora does not use accessibility, so there is no “Restricted setting” to unlock. When a distracting app opens, the focus guard sends a reminder notification.

* **Can't hear the focus music:** Turn the switch on in the focus screen's setup card, pick a track and raise the slider. If the slider is high and you still hear nothing, raise the phone's media volume and check that no headphones are connected.

* **Alarms or notifications aren't arriving:** Make sure Notifications and Exact Alarms / Reminders are allowed in your phone's settings for Padhora, and use **More → Alarms & permissions** to test. On some phones (such as Xiaomi, Oppo, or Vivo), also allow **Autostart** and set battery usage to **Unrestricted** so background alarms are not blocked.


* **Android says the update conflicts with an existing package:** This happens when the old APK was signed with a different key. Uninstall the very old build once, then install the new APK. From this release on, set the `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` and `ANDROID_KEY_ALIAS` GitHub secrets so every release uses the same key and updates install cleanly.

* **Old versions stop working after a release:** The app reads `version.json` from the website on start. When you release a new build, bump `version` in `pubspec.yaml`, `kAppVersionCode` in `lib/app_version.dart`, and set `minVersionCode` in `site/version.json` to the new build number. Old builds then show a blocking update screen.

* **Can't join a group with an invite code:** Double-check the code with your group admin — if they recently reset the invite code, an older code will no longer work.


* **Admin won't let you leave a group:** If you are the primary owner of a group, transfer ownership to another member in **More → Manage members** before leaving.


* **Widget shows "No upcoming slot":** Open Padhora once after installing or reinstalling so your schedule data loads into the widget.


* **Offline changes haven't synced:** Reopen the app or pull to refresh once you have an internet connection; if a specific action still fails, it may be a permission limit rather than a connection issue.
