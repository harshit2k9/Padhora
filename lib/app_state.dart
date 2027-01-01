import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'models.dart';
import 'models_extra.dart';
import 'services/alarms.dart';
import 'services/home_widget_sync.dart';
import 'services/local_cache.dart';
import 'services/push.dart';
import 'services/revision.dart';

class AppState extends ChangeNotifier {
  AppState(this.client);

  final sb.SupabaseClient client;

  Profile? me;
  Section? section;
  List<Section> sections = [];
  /// Every group this student belongs to (the active one first).
  List<Section> myGroups = [];
  List<TimetableEntry> entries = [];

  /// Occurrences hidden for one day only: entry id -> set of day keys.
  Map<String, Set<String>> skippedDates = {};

  /// One-day edits: `${entryId}|${dayKey}` -> edited slot for that day only.
  Map<String, TimetableEntry> dayOverrides = {};
  static const _timetableExceptionsKey = 'timetable_exceptions_';
  List<Exam> exams = [];
  List<Assignment> assignments = [];
  List<AttendanceRecord> attendance = [];
  List<AppNotification> notifications = [];
  List<Profile> people = [];
  Map<String, int> weeklyPoints = {};
  Map<String, Set<String>> completedDates = {};
  List<FocusSession> focusSessions = [];
  List<ChatMessage> messages = [];
  List<ResourceItem> resources = [];
  List<Doubt> doubts = [];
  Map<String, List<DoubtAnswer>> answersByDoubt = {};
  List<Achievement> achievements = [];
  List<ExamTopic> examTopics = [];
  List<SectionMemberInfo> members = [];
  List<SemesterArchive> archives = [];
  Map<String, int> pointsByDay = {};
  bool offline = false;
  bool _flushing = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _syncingAttendance = false;
  bool _badgesRefreshed = false;

  /// False when the server has no badges tables, so the app shows its own
  /// built-in badge list instead of an error message.
  bool badgesSynced = true;

  /// Apps the student allows during focus. Time in them is not counted as
  /// distraction on the screen-time screen.
  Set<String> allowedApps = <String>{};
  static const _allowedAppsKey = 'focus_allowed_apps';

  /// Daily limit in minutes for time outside the focus allow-list.
  /// Zero means no limit.
  int screenTimeGoalMinutes = 120;
  static const _screenTimeGoalKey = 'screen_time_goal';

  bool loading = true;
  bool busy = false;

  /// True when a student without a group chose to keep using their own
  /// timetable and alarms instead of landing on "find your group".
  bool soloMode = false;

  /// Groups whose items the merged screens show. Empty means every group.
  Set<int> groupFilter = <int>{};

  /// Group whose chat is open on the Section tab (defaults to the active one).
  int? chatSectionId;

  /// Messages posted in your groups since you last opened their chat.
  int chatUnread = 0;

  String? error;
  int alarmsScheduled = 0;

  StreamSubscription<sb.AuthState>? _authSub;
  StreamSubscription<List<Map<String, dynamic>>>? _chatSub;

  sb.User? get authUser => client.auth.currentUser;
  bool get signedIn => client.auth.currentSession != null;
  bool get ready => me != null;

  int get points => me?.points ?? 0;
  int get unread => notifications.where((n) => !n.isRead).length;

  static const _soloPrefix = 'solo_mode_';

  Future<void> _loadSoloMode() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      soloMode = false;
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    soloMode = prefs.getBool('$_soloPrefix$uid') ?? false;
  }

  /// "Continue without a group": personal slots and their alarms still work.
  Future<void> continueWithoutGroup() async {
    if (soloMode) return;
    soloMode = true;
    notifyListeners();
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_soloPrefix$uid', true);
  }

  Future<void> loadAllowedApps() async {
    final prefs = await SharedPreferences.getInstance();
    allowedApps = (prefs.getStringList(_allowedAppsKey) ?? const []).toSet();
    notifyListeners();
  }

  /// Saves the focus allow-list. It is stored on the device, not the server.
  Future<void> setAllowedApps(Set<String> packages) async {
    allowedApps = packages.toSet();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_allowedAppsKey, allowedApps.toList());
  }

  Future<void> loadScreenTimeGoal() async {
    final prefs = await SharedPreferences.getInstance();
    screenTimeGoalMinutes = prefs.getInt(_screenTimeGoalKey) ?? 120;
    notifyListeners();
  }

  /// Saves the daily distraction limit. Zero turns the limit off.
  Future<void> setScreenTimeGoal(int minutes) async {
    screenTimeGoalMinutes = minutes < 0 ? 0 : minutes;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_screenTimeGoalKey, screenTimeGoalMinutes);
  }

  Future<void> _clearSoloMode() async {
    soloMode = false;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_soloPrefix$uid');
  }

  Future<void> boot() async {
    await _loadSoloMode();
    await _loadTimetableExceptions();
    await _loadGroupFilter();
    await loadAllowedApps();
    await loadScreenTimeGoal();
    _bindConnectivity();
    _authSub ??= client.auth.onAuthStateChange.listen((state) {
      if (state.event == sb.AuthChangeEvent.signedOut) {
        _reset();
      } else if (state.session != null && me == null) {
        loadAll();
      }
    });
    if (signedIn) {
      await loadAll();
      unawaited(flushPending());
    } else {
      loading = false;
      notifyListeners();
    }
  }

  void _reset() {
    me = null;
    section = null;
    sections = [];
    myGroups = [];
    groupFilter = <int>{};
    chatSectionId = null;
    chatUnread = 0;
    soloMode = false;
    entries = [];
    skippedDates = {};
    dayOverrides = {};
    exams = [];
    assignments = [];
    attendance = [];
    notifications = [];
    messages = [];
    completedDates = {};
    focusSessions = [];
    resources = [];
    doubts = [];
    answersByDoubt = {};
    achievements = [];
    examTopics = [];
    members = [];
    archives = [];
    pointsByDay = {};
    _chatSub?.cancel();
    _chatSub = null;
    loading = false;
    notifyListeners();
  }

  Future<void> loadAll() async {
    if (!signedIn) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      await _loadProfile();
      await _loadTimetableExceptions();
      await _loadEverything();
      // Keep the chat on the group the student chose, unless they left it.
      final chatTarget = (chatSectionId != null && groupIds.contains(chatSectionId))
          ? chatSectionId
          : me?.sectionId;
      await loadChat(sectionId: chatTarget);
      if (me != null) {
        unawaited(PushService.registerToken(client, me!.id));
        PushService.onTokenRefresh(client, () => me?.id ?? '');
        unawaited(refreshChatUnread());
      }
    } catch (e) {
      error = _friendly(e);
    } finally {
      loading = false;
      notifyListeners();
      unawaited(_rescheduleAlarms());
    }
  }

  Future<void> _loadProfile() async {
    final uid = client.auth.currentUser!.id;
    Map<String, dynamic>? row;
    for (var attempt = 0; attempt < 4 && row == null; attempt++) {
      row = await client.from('profiles').select().eq('id', uid).maybeSingle();
      if (row == null) {
        await Future.delayed(const Duration(milliseconds: 400));
      }
    }
    if (row == null) {
      // Signup trigger not installed yet — create the profile from metadata.
      final user = client.auth.currentUser!;
      final meta = user.userMetadata ?? {};
      await client.from('profiles').upsert({
        'id': uid,
        'name': meta['name'] ?? user.email?.split('@').first ?? 'Student',
        'email': user.email,
        'section_id': meta['section_id'],
        'referral_code': 'HIVE${uid.substring(0, 6).toUpperCase()}',
      });
      row = await client.from('profiles').select().eq('id', uid).single();
    }
    me = Profile.fromMap(row);

    // The sections table is not readable (invite codes stay secret), so the
    // directory function is the only way in. It returns your own group's
    // invite code and leaves other groups' codes blank.
    final sectionRows = await client.rpc('section_directory', params: {'p_query': ''});
    sections = (sectionRows as List)
        .map((r) => Section.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
    if (me!.sectionId != null) {
      try {
        section = sections.firstWhere((s) => s.id == me!.sectionId);
      } catch (_) {
        section = null;
      }
    }

    // Membership list: you can belong to several groups and switch between
    // them, so this is separate from the active group above.
    try {
      final mine = await client.rpc('my_groups');
      myGroups = (mine as List)
          .map((r) => Section.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();
      if (section == null) {
        try {
          section = myGroups.firstWhere((s) => s.isActive);
        } catch (_) {
          section = null;
        }
      }
    } catch (_) {
      // Older schema without section_memberships: keep the single group.
      myGroups = section == null
          ? []
          : [Section(
              id: section!.id,
              name: section!.name,
              branch: section!.branch,
              year: section!.year,
              description: section!.description,
              inviteCode: section!.inviteCode,
              memberCount: section!.memberCount,
              isMember: true,
              isAdmin: section!.isAdmin,
              role: section!.isAdmin ? 'admin' : 'student',
              isActive: true,
            )];
    }
  }

  Future<void> _loadEverything() async {
    final uid = client.auth.currentUser!.id;
    final mySection = me?.sectionId;

    // Offline-first: paint the last known data immediately, then refresh.
    await _hydrateCache();

    // Merged view: your personal slots plus every shared slot from all the
    // groups you belong to (the database policies from schema section 24
    // allow reading each of them).
    final scopeIds = groupIds;
    final entryRows = await client
        .from('timetable')
        .select()
        .or(scopeIds.isEmpty
            ? 'owner_id.eq.$uid'
            : 'owner_id.eq.$uid,and(is_shared.eq.true,section_id.in.(${scopeIds.join(',')}))')
        .order('weekday')
        .order('start_min');
    entries = entryRows.map((r) => TimetableEntry.fromMap(r)).toList();

    final completionRows = await client
        .from('completions')
        .select('entry_id, on_date, done')
        .eq('user_id', uid);
    final map = <String, Set<String>>{};
    for (final row in completionRows) {
      if (!asBool(row['done'], true)) continue;
      final key = asString(row['entry_id']);
      map.putIfAbsent(key, () => <String>{}).add(
            asString(row['on_date']).split('T').first,
          );
    }
    completedDates = map;

    // Older databases may not have this table yet: the app still works,
    // it just shows no focus history until the schema is re-run.
    try {
      final focusRows = await client
          .from('focus_sessions')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(500);
      focusSessions = focusRows.map((r) => FocusSession.fromMap(r)).toList();
    } catch (_) {
      focusSessions = [];
    }

    if (scopeIds.isNotEmpty) {
      final examRows = await client
          .from('exams')
          .select()
          .inFilter('section_id', scopeIds)
          .order('exam_date');
      exams = examRows.map((r) => Exam.fromMap(r)).toList();

      final assignmentRows = await client
          .from('assignments')
          .select()
          .inFilter('section_id', scopeIds)
          .order('due_at');
      final submissionRows =
          await client.from('submissions').select('assignment_id').eq('user_id', uid);
      final submitted = submissionRows.map((r) => asString(r['assignment_id'])).toSet();
      assignments = assignmentRows
          .map((r) => Assignment.fromMap(r,
              submitted: submitted.contains(asString(r['id']))))
          .toList();
    }

    final attendanceRows = await client
        .from('attendance')
        .select()
        .eq('user_id', uid)
        .order('on_date', ascending: false);
    attendance = attendanceRows.map((r) => AttendanceRecord.fromMap(r)).toList();

    final notificationRows = await client
        .from('notifications')
        .select()
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(60);
    notifications = notificationRows.map((r) => AppNotification.fromMap(r)).toList();

    final peopleRows = await client.from('profiles').select().order('points', ascending: false);
    people = peopleRows.map((r) => Profile.fromMap(r)).toList();

    try {
      final weekly = await client.rpc('weekly_points');
      weeklyPoints = {
        for (final row in (weekly as List))
          asString((row as Map)['user_id']): asInt(row['points']),
      };
    } catch (_) {
      weeklyPoints = {};
    }

    // Day-by-day points for the this-week vs last-week comparison.
    try {
      final since = dayKey(DateTime.now().subtract(const Duration(days: 14)));
      final events = await client
          .from('points_events')
          .select('delta, created_at')
          .eq('user_id', uid)
          .gte('created_at', since);
      final byDay = <String, int>{};
      for (final row in events) {
        final created = asDate(row['created_at']);
        if (created == null) continue;
        final key = dayKey(created.toLocal());
        byDay[key] = (byDay[key] ?? 0) + asInt(row['delta']);
      }
      pointsByDay = byDay;
    } catch (_) {
      pointsByDay = {};
    }

    await _loadResources(uid, scopeIds);
    await _loadDoubts(uid, scopeIds);
    await _loadAchievements(uid);
    await _loadExamTopics(uid);
    await _loadArchives(uid);
    if (mySection != null) await loadMembers();

    await _persistCache();
    await syncPendingAttendance();
    unawaited(_syncWidget());
  }

  // ------------------------------------------------------- offline cache
  Future<void> _hydrateCache() async {
    try {
      final cachedEntries = await LocalCache.instance.readTable('timetable');
      if (cachedEntries.isNotEmpty) {
        entries = cachedEntries.map((r) => TimetableEntry.fromMap(r)).toList();
      }
      final cachedExams = await LocalCache.instance.readTable('exams');
      if (cachedExams.isNotEmpty) {
        exams = cachedExams.map((r) => Exam.fromMap(r)).toList();
      }
      final cachedAssignments = await LocalCache.instance.readTable('assignments');
      if (cachedAssignments.isNotEmpty) {
        assignments =
            cachedAssignments.map((r) => Assignment.fromMap(r)).toList();
      }
      final cachedAttendance = await LocalCache.instance.readTable('attendance');
      if (cachedAttendance.isNotEmpty) {
        attendance =
            cachedAttendance.map((r) => AttendanceRecord.fromMap(r)).toList();
      }
      final cachedResources = await LocalCache.instance.readTable('resources');
      if (cachedResources.isNotEmpty) {
        resources = cachedResources
            .map((r) => ResourceItem.fromMap(r))
            .toList();
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistCache() async {
    await LocalCache.instance.replaceTable(
        'timetable', entries.map((e) => _entryJson(e)).toList());
    await LocalCache.instance.replaceTable(
        'exams', exams.map((e) => _examJson(e)).toList());
    await LocalCache.instance.replaceTable(
        'assignments', assignments.map((a) => _assignmentJson(a)).toList());
    await LocalCache.instance.replaceTable(
        'attendance',
        attendance
            .map((a) => {
                  'id': a.id,
                  'subject': a.subject,
                  'on_date': dayKey(a.date),
                  'status': a.status,
                })
            .toList());
    await LocalCache.instance.replaceTable(
        'resources',
        resources
            .map((r) => {
                  'id': r.id,
                  'subject': r.subject,
                  'category': r.category,
                  'title': r.title,
                  'file_name': r.fileName,
                  'file_url': r.fileUrl,
                  'uploaded_by': r.uploaderId,
                  'upvotes': r.upvotes,
                  'section_id': r.sectionId,
                  'created_at': r.createdAt.toUtc().toIso8601String(),
                })
            .toList());
  }

  Map<String, dynamic> _entryJson(TimetableEntry e) => {
        'id': e.id,
        'owner_id': e.ownerId,
        'section_id': e.sectionId,
        'subject': e.subject,
        'topic': e.topic,
        'weekday': e.weekday,
        'start_min': e.startMin,
        'end_min': e.endMin,
        'kind': e.kind,
        'room': e.room,
        'is_shared': e.isShared,
        'is_repeating': e.isRepeating,
        'start_date': e.startDate == null ? null : dayKey(e.startDate!),
        'end_date': e.endDate == null ? null : dayKey(e.endDate!),
      };

  Future<void> _loadTimetableExceptions() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      skippedDates = {};
      dayOverrides = {};
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_timetableExceptionsKey$uid');
      if (raw == null || raw.isEmpty) {
        skippedDates = {};
        dayOverrides = {};
        return;
      }
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final skipped = <String, Set<String>>{};
      final skippedRaw = data['skipped'] as Map<String, dynamic>? ?? const {};
      for (final entry in skippedRaw.entries) {
        skipped[entry.key] = (entry.value as List)
            .map((v) => v.toString())
            .toSet();
      }
      final overrides = <String, TimetableEntry>{};
      final overridesRaw = data['overrides'] as Map<String, dynamic>? ?? const {};
      for (final entry in overridesRaw.entries) {
        overrides[entry.key] =
            TimetableEntry.fromMap(Map<String, dynamic>.from(entry.value as Map));
      }
      skippedDates = skipped;
      dayOverrides = overrides;
    } catch (_) {
      skippedDates = {};
      dayOverrides = {};
    }
  }

  Future<void> _saveTimetableExceptions() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_timetableExceptionsKey$uid',
      jsonEncode({
        'skipped': {
          for (final e in skippedDates.entries) e.key: e.value.toList(),
        },
        'overrides': {
          for (final e in dayOverrides.entries) e.key: _entryJson(e.value),
        },
      }),
    );
  }

  Future<void> _insertTimetableRows(List<Map<String, dynamic>> rows) async {
    try {
      await client.from('timetable').insert(rows);
      return;
    } catch (_) {
      // Older databases may not have start_date/end_date yet.
      final stripped = rows
          .map((r) => Map<String, dynamic>.from(r)
            ..remove('start_date')
            ..remove('end_date'))
          .toList();
      try {
        await client.from('timetable').insert(stripped);
        return;
      } catch (_) {
        for (final row in stripped) {
          await queuePending('timetable', 'insert', row);
        }
        rethrow;
      }
    }
  }

  Map<String, dynamic> _examJson(Exam e) => {
        'id': e.id,
        'section_id': e.sectionId,
        'subject': e.subject,
        'title': e.title,
        'exam_date': dayKey(e.date),
        'start_time':
            '${(e.startMin ~/ 60).toString().padLeft(2, '0')}:${(e.startMin % 60).toString().padLeft(2, '0')}:00',
        'duration_min': e.durationMin,
        'room': e.room,
        'created_by': e.createdBy,
      };

  Map<String, dynamic> _assignmentJson(Assignment a) => {
        'id': a.id,
        'section_id': a.sectionId,
        'subject': a.subject,
        'title': a.title,
        'details': a.details,
        'due_at': a.dueAt.toUtc().toIso8601String(),
        'created_by': a.createdBy,
      };

  void _bindConnectivity() {
    _connectivitySub ??= Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      offline = !online;
      if (online) unawaited(flushPending());
      notifyListeners();
    });
  }

  Future<void> queuePending(
      String table, String op, Map<String, dynamic> payload) async {
    await LocalCache.instance.enqueue(table, op, payload);
    offline = true;
    notifyListeners();
  }

  /// Replays queued offline writes. Called when connectivity returns and on
  /// every successful load.
  Future<void> flushPending() async {
    if (!signedIn || _flushing) return;
    _flushing = true;
    final ops = await LocalCache.instance.pending();
    if (ops.isEmpty) {
      _flushing = false;
      return;
    }
    for (final op in ops) {
      try {
        switch (op.op) {
          case 'insert':
            await client.from(op.table).insert(op.payload);
            break;
          case 'upsert':
            await client.from(op.table).upsert(
                op.payload,
                onConflict: op.table == 'attendance'
                    ? 'user_id,subject,on_date'
                    : 'id');
            break;
          case 'update':
            final match = Map<String, dynamic>.from(op.payload['match'] as Map);
            final row = Map<String, dynamic>.from(op.payload['row'] as Map);
            var query = client.from(op.table).update(row);
            for (final entry in match.entries) {
              query = query.eq(entry.key, entry.value);
            }
            await query;
            break;
          case 'delete':
            await client.from(op.table).delete().eq('id', op.payload['id']);
            break;
        }
        await LocalCache.instance.remove(op.id);
      } catch (_) {
        _flushing = false;
        return; // Still offline; keep the queue for the next reconnect.
      }
    }
    offline = false;
    _flushing = false;
    await loadAll();
  }

  // ----------------------------------------------------------------- auth
  Future<String?> signIn(String email, String password) async {
    try {
      await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      await _loadSoloMode();
      await _loadGroupFilter();
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<String?> signUp({
    required String name,
    required String email,
    required String password,
    required String referralCode,
  }) async {
    try {
      final res = await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'name': name.trim(),
          if (referralCode.trim().isNotEmpty)
            'referral_code': referralCode.trim().toUpperCase(),
        },
      );
      if (res.session == null) {
        return 'Almost there! Confirm the link we emailed to ${email.trim()}, then sign in.';
      }
      await _loadSoloMode();
      await _loadGroupFilter();
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  // ---------------------------------------------------------------- chat
  /// Loads the conversation of [sectionId], or of the active group when it is
  /// not given. Every group you belong to has its own chat, so the Section tab
  /// can show one group and post to it without switching the whole app.
  Future<void> loadChat({int? sectionId}) async {
    final target = sectionId ?? me?.sectionId;
    if (target == null) {
      chatSectionId = null;
      messages = [];
      _chatSub?.cancel();
      _chatSub = null;
      notifyListeners();
      return;
    }
    chatSectionId = target;
    try {
      final rows = await client
          .from('messages')
          .select()
          .eq('section_id', target)
          .order('created_at', ascending: false)
          .limit(120);
      final byId = {for (final p in people) p.id: p};
      messages = rows
          .map((r) => ChatMessage.fromMap(r, byId))
          .toList()
          .reversed
          .toList();
    } catch (_) {
      messages = [];
    }
    _listenChat();
    unawaited(markChatSeen(target));
    notifyListeners();
  }

  /// Open another of your groups' chats from the Section tab.
  Future<void> openChat(int sectionId) async {
    if (!groupIds.contains(sectionId) || chatSectionId == sectionId) return;
    chatUnread = 0;
    await loadChat(sectionId: sectionId);
    unawaited(refreshChatUnread());
  }

  void _listenChat() {
    final target = chatSectionId ?? me?.sectionId;
    if (target == null) return;
    _chatSub?.cancel();
    _chatSub = client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('section_id', target)
        .order('created_at', ascending: true)
        .limit(150)
        .listen((rows) {
      final byId = {for (final p in people) p.id: p};
      messages = rows.map((r) => ChatMessage.fromMap(r, byId)).toList();
      notifyListeners();
    });
  }

  Future<void> sendMessage(String text, {int? sectionId}) async {
    final target = sectionId ?? chatSectionId ?? me?.sectionId;
    if (me == null || target == null || text.trim().isEmpty) return;
    await client.from('messages').insert({
      'section_id': target,
      'user_id': me!.id,
      'body': text.trim(),
    });
  }

  Future<void> sendFile({
    required String fileName,
    required List<int> bytes,
    required String contentType,
    String note = '',
    int? sectionId,
  }) async {
    final target = sectionId ?? chatSectionId ?? me?.sectionId;
    if (me == null || target == null) return;
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '$target/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await client.storage.from('materials').uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: sb.FileOptions(contentType: contentType, upsert: true),
        );
    final url = client.storage.from('materials').getPublicUrl(path);
    await client.from('messages').insert({
      'section_id': target,
      'user_id': me!.id,
      'body': note,
      'file_url': url,
      'file_name': fileName,
    });
  }

  static const _chatSeenPrefix = 'chat_seen_';

  Future<void> markChatSeen(int sectionId) async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_chatSeenPrefix${uid}_$sectionId',
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  /// Counts chat messages posted since you last opened each group's chat, so
  /// the Section tab can show an unread badge for all of them.
  Future<void> refreshChatUnread() async {
    if (me == null) return;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    var total = 0;
    for (final id in groupIds) {
      try {
        final raw = prefs.getString('$_chatSeenPrefix${uid}_$id');
        final seen = raw == null ? null : DateTime.tryParse(raw);
        final query = client.from('messages').select('id').eq('section_id', id);
        final rows = await (seen == null
                ? query
                : query.gt('created_at', seen.toUtc().toIso8601String()))
            .limit(50);
        total += rows.length;
      } catch (_) {
        // A missing policy or offline: leave the badge as it is.
      }
    }
    chatUnread = total;
    notifyListeners();
  }

  // ----------------------------------------------------------- timetable
  Future<void> addEntry({
    required String subject,
    required String topic,
    required List<int> weekdays,
    required int startMin,
    required int endMin,
    required String kind,
    required String room,
    required bool shareWithSection,
    List<int>? sectionIds,
    bool repeating = true,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (me == null) return;
    busy = true;
    notifyListeners();
    try {
      final start = dateOnly(startDate ?? DateTime.now());
      final days = kind == 'study' ? [start.weekday] : weekdays;
      // A shared slot can be published to every group you administer; a
      // personal slot stays with you inside the open group.
      final shared = shareWithSection && me!.sectionId != null;
      final chosen = (sectionIds ?? const <int>[])
          .where((id) => isAdminOf(id))
          .toList();
      final targets = shared
          ? (chosen.isEmpty ? <int?>[me!.sectionId] : chosen.map<int?>((id) => id).toList())
          : <int?>[me!.sectionId];
      final rows = <Map<String, dynamic>>[];
      for (final day in days) {
        for (final target in targets) {
          rows.add({
            'owner_id': shared ? null : me!.id,
            'section_id': target,
            'subject': subject.trim(),
            'topic': topic.trim(),
            'weekday': day,
            'start_min': startMin,
            'end_min': endMin,
            'kind': kind,
            'room': room.trim(),
            'is_shared': shared,
            // Only classes can be weekly repeating. Study blocks run daily.
            'is_repeating': kind == 'class' ? repeating : false,
            'start_date': dayKey(start),
            'end_date': endDate == null ? null : dayKey(dateOnly(endDate)),
          });
        }
      }
      await _insertTimetableRows(rows);
      await _loadEverything();
      await _refreshPoints();
      await _rescheduleAlarms();
      unawaited(_syncWidget());
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> updateEntry(
    String id, {
    required String subject,
    required String topic,
    required int weekday,
    required int startMin,
    required int endMin,
    required String kind,
    required String room,
    bool? repeating,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (me == null) return;
    final row = <String, dynamic>{
      'subject': subject.trim(),
      'topic': topic.trim(),
      'weekday': weekday,
      'start_min': startMin,
      'end_min': endMin,
      'kind': kind,
      'room': room.trim(),
      'is_repeating': kind == 'class' ? (repeating ?? true) : false,
      if (startDate != null) 'start_date': dayKey(dateOnly(startDate)),
      if (startDate != null)
        'end_date': endDate == null ? null : dayKey(dateOnly(endDate)),
    };
    busy = true;
    notifyListeners();
    try {
      try {
        await client.from('timetable').update(row).eq('id', id);
      } catch (_) {
        final stripped = Map<String, dynamic>.from(row)
          ..remove('start_date')
          ..remove('end_date');
        try {
          await client.from('timetable').update(stripped).eq('id', id);
        } catch (_) {
          await queuePending('timetable', 'update', {
            'match': {'id': id},
            'row': stripped,
          });
          rethrow;
        }
      }
      // Editing all occurrences clears per-day exceptions for this series.
      skippedDates.remove(id);
      dayOverrides.removeWhere((key, _) => key.startsWith('$id|'));
      await _saveTimetableExceptions();
      await _loadEverything();
      await _rescheduleAlarms();
      unawaited(_syncWidget());
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Edits one day of a repeating slot without touching the other days.
  Future<void> updateEntryOccurrence(
    TimetableEntry entry,
    DateTime date, {
    required String subject,
    required String topic,
    required int startMin,
    required int endMin,
    required String kind,
    required String room,
  }) async {
    final key = '${entry.id}|${dayKey(date)}';
    dayOverrides[key] = entry.copyWith(
      subject: subject.trim(),
      topic: topic.trim(),
      weekday: date.weekday,
      startMin: startMin,
      endMin: endMin,
      kind: kind,
      room: room.trim(),
    );
    skippedDates[entry.id]?.remove(dayKey(date));
    await _saveTimetableExceptions();
    entries = [...entries];
    notifyListeners();
    await _rescheduleAlarms();
    unawaited(_syncWidget());
  }

  Future<void> deleteEntry(String id) async {
    try {
      await client.from('timetable').delete().eq('id', id);
    } catch (_) {
      await queuePending('timetable', 'delete', {'id': id});
    }
    entries = entries.where((e) => e.id != id).toList();
    skippedDates.remove(id);
    dayOverrides.removeWhere((key, _) => key.startsWith('$id|'));
    await _saveTimetableExceptions();
    notifyListeners();
    await _rescheduleAlarms();
    unawaited(_syncWidget());
  }

  /// Removes one day of a repeating slot only.
  Future<void> deleteEntryOccurrence(TimetableEntry entry, DateTime date) async {
    final key = dayKey(date);
    skippedDates.putIfAbsent(entry.id, () => <String>{}).add(key);
    dayOverrides.remove('${entry.id}|$key');
    await _saveTimetableExceptions();
    entries = [...entries];
    notifyListeners();
    await _rescheduleAlarms();
    unawaited(_syncWidget());
  }

  Future<bool> toggleComplete(TimetableEntry entry, DateTime date) async {
    if (me == null) return false;
    final key = dayKey(date);
    final set = completedDates[entry.id] ?? <String>{};
    final isDone = set.contains(key);
    busy = true;
    notifyListeners();
    try {
      if (isDone) {
        // Toggle off without deleting: the row keeps the points it already
        // awarded, so flicking the checkbox can't farm points.
        await client
            .from('completions')
            .update({'done': false})
            .eq('user_id', me!.id)
            .eq('entry_id', entry.id)
            .eq('on_date', key);
        set.remove(key);
      } else {
        await client.from('completions').upsert({
          'user_id': me!.id,
          'entry_id': entry.id,
          'on_date': key,
          'done': true,
        }, onConflict: 'user_id,entry_id,on_date');
        set.add(key);
      }
      completedDates[entry.id] = set;
      await _refreshPoints();
      return !isDone;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  // -------------------------------------------------------- focus timer
  /// Saves a Pomodoro session. The database computes the points from the
  /// minutes (and caps the daily reward), so the client can't choose them.
  Future<int> logFocusSession({
    TimetableEntry? entry,
    String subject = '',
    required int minutes,
  }) async {
    if (me == null || minutes < 5) return 0;
    await client.from('focus_sessions').insert({
      'user_id': me!.id,
      if (entry != null) 'entry_id': entry.id,
      'subject': entry?.subject ?? subject,
      'on_date': dayKey(DateTime.now()),
      'minutes': minutes,
    });
    final rows = await client
        .from('focus_sessions')
        .select()
        .eq('user_id', me!.id)
        .order('created_at', ascending: false)
        .limit(500);
    focusSessions = rows.map((r) => FocusSession.fromMap(r)).toList();
    await _refreshPoints();
    notifyListeners();
    return focusSessions.isEmpty ? 0 : focusSessions.first.points;
  }

  // -------------------------------------------------------------- exams
  /// Any group member can add an exam manually; the author or an admin of the
  /// group the exam belongs to can edit or remove it later.
  bool canManageExam(Exam exam) =>
      me != null &&
          (exam.createdBy == me!.id || isAdminOf(exam.sectionId));

  Future<void> addExam({
    required String subject,
    required String title,
    required DateTime date,
    required int startMin,
    required int durationMin,
    required String room,
    int? sectionId,
  }) async {
    final target = sectionId ?? me?.sectionId;
    if (me == null || target == null) return;
    await client.from('exams').insert({
      'section_id': target,
      'subject': subject.trim(),
      'title': title.trim(),
      'exam_date': dayKey(date),
      'start_time':
          '${(startMin ~/ 60).toString().padLeft(2, '0')}:${(startMin % 60).toString().padLeft(2, '0')}:00',
      'duration_min': durationMin,
      'room': room.trim(),
      'created_by': me!.id,
    });
    await _loadEverything();
    await _rescheduleAlarms();
    notifyListeners();
  }

  Future<void> updateExam({
    required String id,
    required String subject,
    required String title,
    required DateTime date,
    required int startMin,
    required int durationMin,
    required String room,
    int? sectionId,
  }) async {
    // An exam can belong to a group that is not the open one, so the check is
    // on membership of the exam's group, not on profiles.section_id.
    if (me == null) return;
    if (sectionId != null && !groupIds.contains(sectionId)) return;
    await client.from('exams').update({
      'subject': subject.trim(),
      'title': title.trim(),
      'exam_date': dayKey(date),
      'start_time':
          '${(startMin ~/ 60).toString().padLeft(2, '0')}:${(startMin % 60).toString().padLeft(2, '0')}:00',
      'duration_min': durationMin,
      'room': room.trim(),
    }).eq('id', id);
    await _loadEverything();
    await _rescheduleAlarms();
    notifyListeners();
  }

  Future<void> deleteExam(String id) async {
    await client.from('exams').delete().eq('id', id);
    exams = exams.where((e) => e.id != id).toList();
    notifyListeners();
    await _rescheduleAlarms();
  }

  // -------------------------------------------------------- assignments
  Future<void> addAssignment({
    required String subject,
    required String title,
    required String details,
    required DateTime dueAt,
    int? sectionId,
  }) async {
    final target = sectionId ?? me?.sectionId;
    if (me == null || target == null) return;
    await client.from('assignments').insert({
      'section_id': target,
      'subject': subject.trim(),
      'title': title.trim(),
      'details': details.trim(),
      'due_at': dueAt.toUtc().toIso8601String(),
      'created_by': me!.id,
    });
    await _loadEverything();
    await _rescheduleAlarms();
    notifyListeners();
  }

  Future<void> submitAssignment(Assignment assignment) async {
    if (me == null) return;
    await client.from('submissions').upsert({
      'assignment_id': assignment.id,
      'user_id': me!.id,
    }, onConflict: 'assignment_id,user_id');
    assignment.submitted = true;
    await _refreshPoints();
    notifyListeners();
  }

  // --------------------------------------------------------- attendance
  Future<void> markAttendance({
    required String subject,
    required DateTime date,
    required String status,
  }) async {
    if (me == null) return;
    final payload = {
      'user_id': me!.id,
      'subject': subject,
      'on_date': dayKey(date),
      'status': status,
    };
    try {
      await client.from('attendance').upsert(payload,
          onConflict: 'user_id,subject,on_date');
    } catch (_) {
      await queuePending('attendance', 'upsert', payload);
    }
    final rows =
        await client.from('attendance').select().eq('user_id', me!.id).order('on_date', ascending: false);
    attendance = rows.map((r) => AttendanceRecord.fromMap(r)).toList();
    await _refreshPoints();
    notifyListeners();
    unawaited(_syncWidget());
  }

  // ------------------------------------------------- attendance automation
  List<AttendanceRecord> get pendingAttendanceToday => attendance
      .where((r) => r.status == 'pending' && dayKey(r.date) == dayKey(DateTime.now()))
      .toList();

  /// Creates a "pending" row for every class slot that already ended today, so
  /// the student only has to confirm present/absent with one tap.
  Future<void> syncPendingAttendance() async {
    if (me == null || _syncingAttendance) return;
    _syncingAttendance = true;
    try {
      final now = DateTime.now();
      final nowMin = now.hour * 60 + now.minute;
      final finished =
          entriesForDate(now).where((e) => e.kind == 'class' && e.endMin <= nowMin).toList();
      if (finished.isEmpty) return;
      final today = dayKey(now);
      final marked = attendance
          .where((r) => dayKey(r.date) == today)
          .map((r) => r.subject)
          .toSet();
      final missing = finished.where((e) => !marked.contains(e.subject)).toList();
      if (missing.isEmpty) return;
      for (final entry in missing) {
        try {
          await client.from('attendance').upsert({
            'user_id': me!.id,
            'subject': entry.subject,
            'on_date': today,
            'status': 'pending',
          }, onConflict: 'user_id,subject,on_date');
        } catch (_) {
          return; // Schema without 'pending' yet: leave manual attendance.
        }
      }
      final rows = await client
          .from('attendance')
          .select()
          .eq('user_id', me!.id)
          .order('on_date', ascending: false);
      attendance = rows.map((r) => AttendanceRecord.fromMap(r)).toList();
      notifyListeners();
      unawaited(_syncWidget());
    } finally {
      _syncingAttendance = false;
    }
  }

  Future<void> confirmAttendance({
    required String subject,
    required DateTime date,
    required String status,
  }) => markAttendance(subject: subject, date: date, status: status);

  /// Hours for one attendance mark, derived from the timetable slots for that
  /// subject on that date. Falls back to 1 hour when no slot matches.
  double hoursForRecord(AttendanceRecord record) {
    final key = dayKey(record.date);
    double total = 0;
    for (final entry in entries) {
      if (entry.kind != 'class' || entry.subject != record.subject) continue;
      final override = dayOverrides['${entry.id}|$key'];
      if (override == null && (skippedDates[entry.id]?.contains(key) ?? false)) {
        continue;
      }
      final slot = override ?? entry;
      if (slot.occursOn(record.date)) total += slot.hours;
    }
    return total > 0 ? total : 1;
  }

  List<AttendanceSummary> get lowAttendanceSubjects => attendanceSummary
      .where((s) => s.total > 0 && s.percent < 75)
      .toList();

  // ------------------------------------------------------------ resources
  Future<void> _loadResources(String uid, List<int> sectionIds) async {
    if (sectionIds.isEmpty) {
      resources = [];
      return;
    }
    try {
      final rows = await client
          .from('resources')
          .select('*, profiles(name)')
          .inFilter('section_id', sectionIds)
          .order('created_at', ascending: false);
      final votes = await client
          .from('resource_upvotes')
          .select('resource_id')
          .eq('user_id', uid);
      final upvoted = votes.map((r) => asString(r['resource_id'])).toSet();
      resources = rows
          .map((r) => ResourceItem.fromMap(Map<String, dynamic>.from(r),
              upvoted: upvoted.contains(asString(r['id']))))
          .toList();
    } catch (_) {
      // Keep whatever the offline mirror had.
    }
  }

  Future<void> loadResources() async {
    if (me == null) return;
    await _loadResources(me!.id, groupIds);
    notifyListeners();
  }

  Future<void> uploadResource({
    required String subject,
    required String category,
    required String title,
    required String fileName,
    required List<int> bytes,
    required String contentType,
  }) async {
    if (me?.sectionId == null) return;
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path =
        'resources/${me!.sectionId}/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await client.storage.from('materials').uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: sb.FileOptions(contentType: contentType, upsert: true),
        );
    final url = client.storage.from('materials').getPublicUrl(path);
    await client.from('resources').insert({
      'section_id': me!.sectionId,
      'uploaded_by': me!.id,
      'subject': subject.trim(),
      'category': category,
      'title': title.trim(),
      'file_path': path,
      'file_name': fileName,
      'file_url': url,
    });
    await loadResources();
  }

  Future<void> toggleResourceUpvote(ResourceItem item) async {
    if (me == null) return;
    try {
      if (item.upvoted) {
        await client
            .from('resource_upvotes')
            .delete()
            .eq('resource_id', item.id)
            .eq('user_id', me!.id);
      } else {
        await client.from('resource_upvotes').insert({
          'resource_id': item.id,
          'user_id': me!.id,
        });
      }
      await loadResources();
    } catch (_) {
      await queuePending('resource_upvotes', 'insert', {
        'resource_id': item.id,
        'user_id': me!.id,
      });
    }
  }

  // --------------------------------------------------------------- doubts
  Future<void> _loadDoubts(String uid, List<int> sectionIds) async {
    if (sectionIds.isEmpty) {
      doubts = [];
      answersByDoubt = {};
      return;
    }
    try {
      final rows = await client
          .from('doubts')
          .select()
          .inFilter('section_id', sectionIds)
          .order('created_at', ascending: false)
          .limit(100);
      final peopleById = {for (final p in people) p.id: p};
      doubts = rows
          .map((r) => Doubt.fromMap(Map<String, dynamic>.from(r), peopleById))
          .toList();
      if (doubts.isEmpty) {
        answersByDoubt = {};
        return;
      }
      final answerRows = await client
          .from('doubt_answers')
          .select()
          .inFilter('doubt_id', doubts.map((d) => d.id).toList())
          .order('created_at');
      final grouped = <String, List<DoubtAnswer>>{};
      for (final row in answerRows) {
        final answer =
            DoubtAnswer.fromMap(Map<String, dynamic>.from(row), peopleById);
        grouped.putIfAbsent(answer.doubtId, () => []).add(answer);
      }
      answersByDoubt = grouped;
    } catch (_) {
      // Keep the cached board when offline.
    }
  }

  Future<void> loadDoubts() async {
    await _loadDoubts(me?.id ?? '', groupIds);
    notifyListeners();
  }

  List<DoubtAnswer> answersFor(String doubtId) => answersByDoubt[doubtId] ?? const [];

  Future<void> askDoubt({
    required String subject,
    required String title,
    required String body,
    String? imageUrl,
    int? sectionId,
  }) async {
    final target = sectionId ?? me?.sectionId;
    if (me == null || target == null) return;
    await client.from('doubts').insert({
      'section_id': target,
      'user_id': me!.id,
      'subject': subject.trim(),
      'title': title.trim(),
      'body': body.trim(),
      if (imageUrl != null) 'image_url': imageUrl,
    });
    await loadDoubts();
  }

  Future<void> answerDoubt(String doubtId, String body) async {
    if (me == null || body.trim().isEmpty) return;
    await client.from('doubt_answers').insert({
      'doubt_id': doubtId,
      'user_id': me!.id,
      'body': body.trim(),
    });
    await loadDoubts();
  }

  Future<void> acceptDoubtAnswer(String doubtId, String answerId) async {
    await client.rpc('accept_doubt_answer', params: {
      'p_doubt': doubtId,
      'p_answer': answerId,
    });
    await loadDoubts();
  }

  bool canAcceptAnswer(Doubt doubt) =>
      me != null &&
          (doubt.userId == me!.id || isAdminOf(doubt.sectionId));

  // -------------------------------------------------------------- badges
  Future<void> _loadAchievements(String uid) async {
    try {
      final badgeRows = await client.from('badges').select().order('sort');
      final mine = await client
          .from('user_badges')
          .select('badge_code')
          .eq('user_id', uid);
      final unlocked = mine.map((r) => asString(r['badge_code'])).toSet();
      achievements = badgeRows
          .map((r) => Achievement.fromMap(Map<String, dynamic>.from(r),
              unlocked: unlocked.contains(asString(r['code']))))
          .toList();
      badgesSynced = true;
    } catch (_) {
      achievements = defaultAchievements;
      badgesSynced = false;
    }

    if (!_badgesRefreshed) {
      _badgesRefreshed = true;
      try {
        await client.rpc('refresh_weekly_rank_badge');
        final mine = await client
            .from('user_badges')
            .select('badge_code')
            .eq('user_id', uid);
        final unlocked = mine.map((r) => asString(r['badge_code'])).toSet();
        achievements = achievements
            .map((a) => Achievement(
                  code: a.code,
                  title: a.title,
                  description: a.description,
                  icon: a.icon,
                  sort: a.sort,
                  unlocked: a.unlocked || unlocked.contains(a.code),
                ))
            .toList();
      } catch (_) {}
    }
  }

  // --------------------------------------------------- exam revision plan
  Future<void> _loadExamTopics(String uid) async {
    try {
      final rows = await client.from('exam_topics').select().eq('user_id', uid);
      examTopics = rows.map((r) => ExamTopic.fromMap(r)).toList();
    } catch (_) {
      examTopics = [];
    }
  }

  List<ExamTopic> topicsFor(String examId) =>
      examTopics.where((t) => t.examId == examId).toList();

  Future<void> addExamTopics(String examId, List<String> titles) async {
    if (me == null) return;
    final clean = titles.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    if (clean.isEmpty) return;
    await client.from('exam_topics').insert(clean
        .map((t) => {'exam_id': examId, 'user_id': me!.id, 'title': t})
        .toList());
    await _loadExamTopics(me!.id);
    notifyListeners();
  }

  Future<void> toggleExamTopic(ExamTopic topic) async {
    await client.from('exam_topics').update({'done': !topic.done}).eq('id', topic.id);
    if (me == null) return;
    await _loadExamTopics(me!.id);
    notifyListeners();
  }

  /// Distributes unfinished syllabus topics into free study slots and creates
  /// them in the timetable (which also schedules their alarms).
  Future<int> generateRevisionPlan(Exam exam) async {
    if (me == null) return 0;
    final pending = topicsFor(exam.id).where((t) => !t.done).toList();
    if (pending.isEmpty) return 0;
    final slots = planRevision(
      topics: pending.map((t) => t.title).toList(),
      examDate: exam.date,
      entries: entries,
    );
    if (slots.isEmpty) return 0;
    final rows = slots
        .map((s) => {
              'owner_id': me!.id,
              'section_id': me!.sectionId,
              'subject': exam.subject,
              'topic': s.topic,
              'weekday': s.weekday,
              'start_min': s.startMin,
              'end_min': s.endMin,
              'kind': 'study',
              'room': '',
              'is_shared': false,
              'is_repeating': false,
              'start_date': dayKey(s.date),
              'end_date': dayKey(s.date),
            })
        .toList();
    List<Map<String, dynamic>> inserted;
    try {
      final res = await client.from('timetable').insert(rows).select();
      inserted = res.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (_) {
      final stripped = rows
          .map((r) => Map<String, dynamic>.from(r)
            ..remove('start_date')
            ..remove('end_date'))
          .toList();
      final res = await client.from('timetable').insert(stripped).select();
      inserted = res.map((r) => Map<String, dynamic>.from(r)).toList();
    }
    for (var i = 0; i < inserted.length && i < pending.length; i++) {
      try {
        await client
            .from('exam_topics')
            .update({'scheduled_entry_id': inserted[i]['id']}).eq('id', pending[i].id);
      } catch (_) {}
    }
    await _loadEverything();
    await _refreshPoints();
    await _rescheduleAlarms();
    return inserted.length;
  }

  // ----------------------------------------------------- admin + archives
  Future<void> loadMembers() async {
    if (me?.sectionId == null) return;
    try {
      final rows = await client.rpc('section_members', params: {'p_section': me!.sectionId});
      members = (rows as List)
          .map((r) => SectionMemberInfo.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();
    } catch (_) {
      members = [];
    }
  }

  bool get isSectionOwner =>
      me != null && section != null && members.any((m) => m.isMe && m.role == 'admin') && me!.isAdmin;

  Future<String?> setMemberRole(String userId, String role) async {
    if (me?.sectionId == null) return 'Join a group first.';
    try {
      await client.rpc('set_member_role', params: {
        'p_section': me!.sectionId,
        'p_user': userId,
        'p_role': role,
      });
      await loadMembers();
      notifyListeners();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<String?> removeMember(String userId) async {
    if (me?.sectionId == null) return 'Join a group first.';
    try {
      await client.rpc('remove_section_member', params: {
        'p_section': me!.sectionId,
        'p_user': userId,
      });
      await loadMembers();
      notifyListeners();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<String?> transferOwnership(String userId) async {
    if (me?.sectionId == null) return 'Join a group first.';
    try {
      await client.rpc('transfer_section_ownership', params: {
        'p_section': me!.sectionId,
        'p_user': userId,
      });
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<void> _loadArchives(String uid) async {
    try {
      final rows = await client
          .from('semester_archives')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      archives = rows.map((r) => SemesterArchive.fromMap(r)).toList();
    } catch (_) {
      archives = [];
    }
  }

  Future<String?> archiveSemester(String label) async {
    try {
      await client.rpc('archive_semester', params: {'p_label': label.trim()});
      await LocalCache.instance.clear();
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  // --------------------------------------------------------------- search
  List<SearchGroup> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    bool hit(String value) => value.toLowerCase().contains(q);

    final slotHits = entries
        .where((e) => hit(e.subject) || hit(e.topic) || hit(e.room))
        .map((e) => SearchHit(
              e.subject + (e.topic.isEmpty ? '' : ' · ${e.topic}'),
              '${weekdayFull[e.weekday - 1]} · ${fmtTimeRange(e.startMin, e.endMin)}',
              'slot'))
        .toList();
    final examHits = exams
        .where((e) => hit(e.subject) || hit(e.title) || hit(e.room))
        .map((e) => SearchHit(e.subject + (e.title.isEmpty ? '' : ' · ${e.title}'),
            '${prettyDate(e.date)} · ${fmtMinutes(e.startMin)}', 'exam'))
        .toList();
    final assignmentHits = assignments
        .where((a) => hit(a.subject) || hit(a.title) || hit(a.details))
        .map((a) => SearchHit('${a.subject} · ${a.title}',
            'Due ${prettyDate(a.dueAt)}', 'assignment'))
        .toList();
    final messageHits = messages
        .where((m) => hit(m.body))
        .take(20)
        .map((m) => SearchHit(m.body, '${m.authorName} · chat', 'message'))
        .toList();
    final resourceHits = resources
        .where((r) => hit(r.subject) || hit(r.label) || hit(r.fileName))
        .map((r) => SearchHit(r.label, '${r.subject} · ${r.category}', 'resource'))
        .toList();
    final doubtHits = doubts
        .where((d) => hit(d.subject) || hit(d.title) || hit(d.body))
        .map((d) => SearchHit(d.title, '${d.subject} · ${d.authorName}', 'doubt'))
        .toList();

    return [
      if (slotHits.isNotEmpty) SearchGroup('Timetable', slotHits),
      if (examHits.isNotEmpty) SearchGroup('Exams', examHits),
      if (assignmentHits.isNotEmpty) SearchGroup('Assignments', assignmentHits),
      if (messageHits.isNotEmpty) SearchGroup('Chat', messageHits),
      if (resourceHits.isNotEmpty) SearchGroup('Resources', resourceHits),
      if (doubtHits.isNotEmpty) SearchGroup('Doubts', doubtHits),
    ];
  }

  // ------------------------------------------------------ notifications
  Future<void> markNotificationsRead() async {
    if (me == null) return;
    final unreadIds = notifications.where((n) => !n.isRead).map((n) => n.id).toList();
    if (unreadIds.isEmpty) return;
    for (final n in notifications) {
      n.isRead = true;
    }
    notifyListeners();
    await client.from('notifications').update({'is_read': true}).inFilter('id', unreadIds);
  }

  Future<void> refresh() async {
    await loadAll();
  }

  // ------------------------------------------------------------ profile
  // ---------------------------------------------------------------- groups
  bool get hasGroup => me?.sectionId != null;

  static const _groupFilterPrefix = 'group_filter_';

  Future<void> _loadGroupFilter() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      groupFilter = <int>{};
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_groupFilterPrefix$uid') ?? '';
    groupFilter = raw
        .split(',')
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
  }

  Future<void> _saveGroupFilter() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (groupFilter.isEmpty) {
      await prefs.remove('$_groupFilterPrefix$uid');
    } else {
      await prefs.setString('$_groupFilterPrefix$uid', groupFilter.join(','));
    }
  }

  /// Picks the groups whose items the merged screens show. An empty filter
  /// means every group. Tapping a group adds it to the filter; tapping the
  /// only selected group again goes back to all groups.
  void selectGroupFilter(int? sectionId) {
    if (sectionId == null) {
      if (groupFilter.isEmpty) return;
      groupFilter = <int>{};
    } else if (groupFilter.isEmpty) {
      groupFilter = <int>{sectionId};
    } else {
      final next = Set<int>.from(groupFilter);
      if (next.contains(sectionId)) {
        next.remove(sectionId);
      } else {
        next.add(sectionId);
      }
      if (next.isNotEmpty && next.containsAll(groupIds)) next.clear();
      groupFilter = next;
    }
    unawaited(_saveGroupFilter());
    notifyListeners();
  }

  /// True when a row from [sectionId] should be visible with the current
  /// filter. Personal slots (no group) are always visible.
  bool isGroupVisible(int? sectionId) =>
      sectionId == null || groupFilter.isEmpty || groupFilter.contains(sectionId);

  List<TimetableEntry> get visibleEntries => groupFilter.isEmpty
      ? entries
      : entries.where((e) => isGroupVisible(e.sectionId)).toList();

  List<Exam> get visibleExams => groupFilter.isEmpty
      ? exams
      : exams.where((e) => isGroupVisible(e.sectionId)).toList();

  List<Assignment> get visibleAssignments => groupFilter.isEmpty
      ? assignments
      : assignments.where((a) => isGroupVisible(a.sectionId)).toList();

  List<ResourceItem> get visibleResources => groupFilter.isEmpty
      ? resources
      : resources.where((r) => isGroupVisible(r.sectionId)).toList();

  List<Doubt> get visibleDoubts => groupFilter.isEmpty
      ? doubts
      : doubts.where((d) => isGroupVisible(d.sectionId)).toList();

  /// Every group the student belongs to. The active group is always included,
  /// so an older database without section_memberships still works.
  List<int> get groupIds {
    final ids = <int>{...myGroups.map((g) => g.id)};
    final active = me?.sectionId;
    if (active != null) ids.add(active);
    return ids.toList()..sort();
  }

  /// True when the signed-in user is an admin of [sectionId] (possibly a
  /// non-active group they belong to).
  bool isAdminOf(int? sectionId) {
    if (sectionId == null || me == null) return false;
    if (sectionId == me!.sectionId && me!.isAdmin) return true;
    return myGroups.any((g) => g.id == sectionId && g.isAdmin);
  }

  /// Name of the group a merged row came from, or null when it belongs to the
  /// group that is currently open.
  String? groupNameFor(int? sectionId) {
    if (sectionId == null || sectionId == me?.sectionId) return null;
    for (final group in myGroups) {
      if (group.id == sectionId) return group.name;
    }
    return null;
  }

  /// The group whose chat is on screen.
  Section? get chatSection {
    final id = chatSectionId ?? me?.sectionId;
    if (id == null) return null;
    for (final group in myGroups) {
      if (group.id == id) return group;
    }
    if (section?.id == id) return section;
    return null;
  }

  /// Every group with a chat you can open, with the active one first.
  List<Section> get chatGroups {
    if (myGroups.isEmpty) return section == null ? <Section>[] : <Section>[section!];
    final sorted = List<Section>.from(myGroups)
      ..sort((a, b) {
        if (a.id == me?.sectionId) return -1;
        if (b.id == me?.sectionId) return 1;
        return a.name.compareTo(b.name);
      });
    return sorted;
  }

  /// Header line for the merged screens. The chat follows [chatSectionId].
  String get groupScopeLabel {
    final count = groupIds.length;
    if (count <= 1) return section?.name ?? 'No group yet';
    final shown = groupFilter.isEmpty ? count : groupFilter.length;
    final scope = groupFilter.isEmpty ? 'all $count groups' : '$shown of $count groups';
    return '$scope · chat: ${chatSection?.name ?? '—'}';
  }

  /// Community groups are created by a section admin; the creator becomes
  /// the admin of the new group and everyone else joins by invite.
  Future<String?> createSection({
    required String name,
    required String branch,
    required int year,
    String description = '',
  }) async {
    try {
      await client.rpc('create_section', params: {
        'p_name': name.trim(),
        'p_branch': branch.trim(),
        'p_year': year,
        'p_description': description.trim(),
      });
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  /// Accepts the invite code or the whole invite link.
  Future<String?> joinSection(String codeOrLink) async {
    if (codeOrLink.trim().isEmpty) return 'Enter the invite code first.';
    busy = true;
    notifyListeners();
    try {
      await client.rpc('join_section', params: {'p_code': codeOrLink.trim()});
      await _clearSoloMode();
      // Show the new group straight away instead of a filter that hides it.
      groupFilter = <int>{};
      chatSectionId = null;
      await _saveGroupFilter();
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Switch to another group you already belong to.
  Future<String?> switchSection(Section group) async {
    if (group.isActive) return null;
    busy = true;
    notifyListeners();
    try {
      await client.rpc('switch_section', params: {'p_section': group.id});
      // The open chat follows the group you switch to.
      chatSectionId = group.id;
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Leave one group. Your other groups and their data stay untouched.
  Future<String?> leaveSection(Section group) async {
    busy = true;
    notifyListeners();
    try {
      await client.rpc('leave_section', params: {'p_section': group.id});
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<List<Section>> searchSections(String query) async {
    final rows = await client.rpc('section_directory', params: {'p_query': query.trim()});
    return (rows as List)
        .map((r) => Section.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  Future<String?> regenerateInviteCode() async {
    final id = me?.sectionId;
    if (id == null) return 'Join a group first.';
    try {
      await client.rpc('regenerate_invite_code', params: {'p_section': id});
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<void> updateName(String name) async {
    if (me == null || name.trim().isEmpty) return;
    await client.from('profiles').update({'name': name.trim()}).eq('id', me!.id);
    me = Profile(
      id: me!.id,
      name: name.trim(),
      email: me!.email,
      sectionId: me!.sectionId,
      role: me!.role,
      points: me!.points,
      referralCode: me!.referralCode,
      color: me!.color,
    );
    notifyListeners();
  }

  Future<void> signOut() async {
    final uid = client.auth.currentUser?.id;
    if (uid != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_soloPrefix$uid');
    }
    await client.auth.signOut();
    _reset();
  }

  Future<void> _refreshPoints() async {
    if (me == null) return;
    final row = await client.from('profiles').select().eq('id', me!.id).maybeSingle();
    if (row != null) me = Profile.fromMap(row);
    try {
      final weekly = await client.rpc('weekly_points');
      weeklyPoints = {
        for (final r in (weekly as List))
          asString((r as Map)['user_id']): asInt(r['points']),
      };
    } catch (_) {}
  }

  Future<void> _rescheduleAlarms() async {
    if (me == null) return;
    alarmsScheduled = await AlarmService.instance.scheduleAll(
      entries: entries,
      assignments: assignments,
      exams: exams,
      skipped: {
        for (final e in skippedDates.entries)
          for (final d in e.value) '${e.key}|$d': true,
      },
      overrides: dayOverrides,
    );
    notifyListeners();
  }

  // ------------------------------------------------------------ getters
  DateTime get today => DateTime.now();

  /// Effective slots for [date]: start/end dates, weekly or daily repeats,
  /// one-day skips and one-day edits are all applied here.
  List<TimetableEntry> entriesForDate(DateTime date) {
    final key = dayKey(date);
    final out = <TimetableEntry>[];
    for (final e in visibleEntries) {
      final override = dayOverrides['${e.id}|$key'];
      if (override != null) {
        out.add(override);
        continue;
      }
      if (skippedDates[e.id]?.contains(key) ?? false) continue;
      if (e.occursOn(date)) out.add(e);
    }
    out.sort((a, b) => a.startMin.compareTo(b.startMin));
    return out;
  }

  List<TimetableEntry> get todayEntries => entriesForDate(DateTime.now());

  bool isCompleted(TimetableEntry entry, [DateTime? date]) {
    final key = dayKey(date ?? DateTime.now());
    return completedDates[entry.id]?.contains(key) ?? false;
  }

  int get todayDoneCount =>
      todayEntries.where((e) => isCompleted(e)).length;

  TimetableEntry? get nextEntry {
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    for (final e in todayEntries) {
      if (e.endMin > nowMin) return e;
    }
    return null;
  }

  /// Slots for a weekday in the current week (kept for older callers).
  List<TimetableEntry> entriesFor(int weekday) {
    final monday = startOfWeek();
    return entriesForDate(monday.add(Duration(days: weekday - 1)));
  }

  List<Exam> get upcomingExams {
    final now = DateTime.now();
    return visibleExams
        .where((e) => e.startsAt.isAfter(now.subtract(const Duration(hours: 3))))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Exam? get nextExam => upcomingExams.isEmpty ? null : upcomingExams.first;

  List<Assignment> get pendingAssignments {
    final list = visibleAssignments.where((a) => !a.submitted).toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return list;
  }

  List<AttendanceSummary> get attendanceSummary {
    final map = <String, List<AttendanceRecord>>{};
    for (final r in attendance) {
      map.putIfAbsent(r.subject, () => []).add(r);
    }
    final out = map.entries.map((e) {
      final present = e.value
          .where((r) => r.status == 'present')
          .fold<double>(0, (sum, r) => sum + hoursForRecord(r));
      final total = e.value
          .where((r) => r.status != 'cancelled' && r.status != 'pending')
          .fold<double>(0, (sum, r) => sum + hoursForRecord(r));
      return AttendanceSummary(e.key, present, total);
    }).toList()
      ..sort((a, b) => a.percent.compareTo(b.percent));
    return out;
  }

  int get overallAttendancePercent {
    final present = attendance
        .where((r) => r.status == 'present')
        .fold<double>(0, (sum, r) => sum + hoursForRecord(r));
    final total = attendance
        .where((r) => r.status != 'cancelled' && r.status != 'pending')
        .fold<double>(0, (sum, r) => sum + hoursForRecord(r));
    return total <= 0 ? 0 : ((present / total) * 100).round();
  }

  /// Total attended hours across all marked records.
  double get attendancePresentHours => attendance
      .where((r) => r.status == 'present')
      .fold<double>(0, (sum, r) => sum + hoursForRecord(r));

  /// Total counted hours across all marked records.
  double get attendanceTotalHours => attendance
      .where((r) => r.status != 'cancelled' && r.status != 'pending')
      .fold<double>(0, (sum, r) => sum + hoursForRecord(r));

  // -------------------------------------------------------- score windows
  int get pointsThisWeek {
    final since = dayKey(startOfWeek());
    return pointsByDay.entries
        .where((e) => e.key.compareTo(since) >= 0)
        .fold(0, (sum, e) => sum + e.value);
  }

  int get pointsLastWeek {
    final thisStart = startOfWeek();
    final lastStart = thisStart.subtract(const Duration(days: 7));
    final start = dayKey(lastStart);
    final end = dayKey(thisStart);
    return pointsByDay.entries
        .where((e) => e.key.compareTo(start) >= 0 && e.key.compareTo(end) < 0)
        .fold(0, (sum, e) => sum + e.value);
  }

  double get sectionWeeklyAverage {
    if (me?.sectionId == null) return 0;
    final ids = sectionMembers.map((p) => p.id).toList();
    if (ids.isEmpty) return 0;
    final total = ids.fold<int>(0, (sum, id) => sum + (weeklyPoints[id] ?? 0));
    return total / ids.length;
  }

  Future<void> _syncWidget() async {
    if (me == null) return;
    final pending = pendingAttendanceToday;
    await HomeWidgetSync.update(
      next: nextEntry,
      pendingAttendance: pending.length,
      pendingSubject: pending.isEmpty ? '' : pending.first.subject,
      pendingDate: pending.isEmpty ? '' : dayKey(pending.first.date),
      sectionName: section?.name ?? 'No group',
    );
  }

  /// Every day with something to show: a completed slot, an attendance mark
  /// or a saved focus session.
  Set<String> get activeDays => <String>{
        ...completedDates.values.expand((s) => s),
        ...attendance.map((r) => dayKey(r.date)),
        ...focusSessions.map((s) => dayKey(s.date)),
      };

  int get streak {
    final days = activeDays;
    var count = 0;
    var cursor = DateTime.now();
    // Allow today to be empty without breaking yesterday's streak.
    if (!days.contains(dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (days.contains(dayKey(cursor))) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  int get longestStreak {
    final sorted = activeDays.toList()..sort();
    if (sorted.isEmpty) return 0;
    var best = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      final prev = DateTime.tryParse(sorted[i - 1]);
      final next = DateTime.tryParse(sorted[i]);
      if (prev == null || next == null) continue;
      if (next.difference(prev).inDays == 1) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  // ------------------------------------------------------------- stats
  List<FocusSession> get thisWeekFocus {
    final start = startOfWeek();
    return focusSessions.where((s) => !s.date.isBefore(start)).toList();
  }

  int get focusedMinutesThisWeek =>
      thisWeekFocus.fold(0, (sum, s) => sum + s.minutes);

  int get focusedMinutesTotal =>
      focusSessions.fold(0, (sum, s) => sum + s.minutes);

  /// Focused minutes for Monday..Sunday of the current week.
  List<int> get weeklyFocusByDay {
    final start = startOfWeek();
    final out = List<int>.filled(7, 0);
    for (final s in focusSessions) {
      final day = DateTime(s.date.year, s.date.month, s.date.day);
      final diff = day.difference(start).inDays;
      if (diff >= 0 && diff < 7) out[diff] += s.minutes;
    }
    return out;
  }

  /// Minutes of timetable slots planned for a normal week. Daily study
  /// blocks count once for each day of the week.
  int get plannedMinutesThisWeek => entries.fold(
      0,
      (sum, e) =>
          sum + (e.endMin - e.startMin) * (e.isStudy ? 7 : 1));

  /// Minutes of slots marked done at least once during this week.
  int get completedSlotMinutesThisWeek {
    final since = dayKey(startOfWeek());
    var total = 0;
    for (final e in entries) {
      final days = completedDates[e.id];
      if (days == null) continue;
      if (days.any((d) => d.compareTo(since) >= 0)) {
        total += e.endMin - e.startMin;
      }
    }
    return total;
  }

  int get completedSlotsThisWeek {
    final since = dayKey(startOfWeek());
    return entries
        .where((e) => completedDates[e.id]?.any((d) => d.compareTo(since) >= 0) ?? false)
        .length;
  }

  /// Planned vs focused minutes per subject for the current week.
  List<SubjectHours> get subjectHours {
    final planned = <String, int>{};
    for (final e in entries) {
      final perWeek = e.endMin - e.startMin;
      planned[e.subject] =
          (planned[e.subject] ?? 0) + perWeek * (e.isStudy ? 7 : 1);
    }
    final focused = <String, int>{};
    for (final s in thisWeekFocus) {
      final name = s.subject.trim().isEmpty ? 'Study' : s.subject;
      focused[name] = (focused[name] ?? 0) + s.minutes;
    }
    final names = {...planned.keys, ...focused.keys};
    return names
        .map((n) => SubjectHours(n, planned[n] ?? 0, focused[n] ?? 0))
        .toList()
      ..sort((a, b) => b.totalMinutes.compareTo(a.totalMinutes));
  }

  List<LeaderRow> leaderboard({required bool sectionOnly, required bool weekly}) {
    final scope = sectionOnly
        ? people.where((p) => p.sectionId != null && p.sectionId == me?.sectionId)
        : people;
    final rows = scope
        .map((p) => LeaderRow(
              profile: p,
              points: weekly ? (weeklyPoints[p.id] ?? 0) : p.points,
            ))
        .toList()
      ..sort((a, b) => b.points.compareTo(a.points));
    for (var i = 0; i < rows.length; i++) {
      rows[i].rank = i + 1;
    }
    return rows;
  }

  int? get myRank {
    final rows = leaderboard(sectionOnly: false, weekly: false);
    for (final r in rows) {
      if (r.profile.id == me?.id) return r.rank;
    }
    return null;
  }

  List<Profile> get sectionMembers =>
      people.where((p) => p.sectionId == me?.sectionId).toList();

  List<AppNotification> get recentNotifications => notifications.take(20).toList();

  String get greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _friendly(Object e) {
    final text = e.toString();
    if (text.contains('SocketException') || text.contains('Failed host lookup')) {
      return 'No internet connection. Check your network and pull to refresh.';
    }
    if (text.contains('Invalid login credentials')) {
      return 'That email and password don\'t match.';
    }
    if (text.contains('already registered')) {
      return 'This email is already registered. Try signing in.';
    }
    if (text.contains('row-level security')) {
      return 'You don\'t have permission for that action.';
    }
    if (text.contains('duplicate key')) {
      return 'A group with that name already exists. Try another name.';
    }
    return text.replaceFirst('Exception: ', '');
  }
}
