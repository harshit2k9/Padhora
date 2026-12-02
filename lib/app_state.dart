import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'models.dart';
import 'services/alarms.dart';

class AppState extends ChangeNotifier {
  AppState(this.client);

  final sb.SupabaseClient client;

  Profile? me;
  Section? section;
  List<Section> sections = [];
  List<TimetableEntry> entries = [];
  List<Exam> exams = [];
  List<Assignment> assignments = [];
  List<AttendanceRecord> attendance = [];
  List<AppNotification> notifications = [];
  List<Profile> people = [];
  Map<String, int> weeklyPoints = {};
  Map<String, Set<String>> completedDates = {};
  List<ChatMessage> messages = [];

  bool loading = true;
  bool busy = false;

  /// True when a student without a group chose to keep using their own
  /// timetable and alarms instead of landing on "find your group".
  bool soloMode = false;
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

  Future<void> _clearSoloMode() async {
    soloMode = false;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_soloPrefix$uid');
  }

  Future<void> boot() async {
    await _loadSoloMode();
    _authSub ??= client.auth.onAuthStateChange.listen((state) {
      if (state.event == sb.AuthChangeEvent.signedOut) {
        _reset();
      } else if (state.session != null && me == null) {
        loadAll();
      }
    });
    if (signedIn) {
      await loadAll();
    } else {
      loading = false;
      notifyListeners();
    }
  }

  void _reset() {
    me = null;
    section = null;
    soloMode = false;
    entries = [];
    exams = [];
    assignments = [];
    attendance = [];
    notifications = [];
    messages = [];
    completedDates = {};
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
      await _loadEverything();
      await loadChat();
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
  }

  Future<void> _loadEverything() async {
    final uid = client.auth.currentUser!.id;
    final mySection = me?.sectionId;

    final entryRows = await client
        .from('timetable')
        .select()
        .or('owner_id.eq.$uid${mySection == null ? '' : ',and(is_shared.eq.true,section_id.eq.$mySection)'}')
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

    if (mySection != null) {
      final examRows = await client
          .from('exams')
          .select()
          .eq('section_id', mySection)
          .order('exam_date');
      exams = examRows.map((r) => Exam.fromMap(r)).toList();

      final assignmentRows = await client
          .from('assignments')
          .select()
          .eq('section_id', mySection)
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
  }

  // ----------------------------------------------------------------- auth
  Future<String?> signIn(String email, String password) async {
    try {
      await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      await _loadSoloMode();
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
      await loadAll();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  // ---------------------------------------------------------------- chat
  Future<void> loadChat() async {
    if (me?.sectionId == null) return;
    final rows = await client
        .from('messages')
        .select()
        .eq('section_id', me!.sectionId!)
        .order('created_at', ascending: false)
        .limit(120);
    final byId = {for (final p in people) p.id: p};
    messages = rows
        .map((r) => ChatMessage.fromMap(r, byId))
        .toList()
        .reversed
        .toList();
    _listenChat();
    notifyListeners();
  }

  void _listenChat() {
    if (me?.sectionId == null) return;
    _chatSub?.cancel();
    _chatSub = client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('section_id', me!.sectionId!)
        .order('created_at', ascending: true)
        .limit(150)
        .listen((rows) {
      final byId = {for (final p in people) p.id: p};
      messages = rows.map((r) => ChatMessage.fromMap(r, byId)).toList();
      notifyListeners();
    });
  }

  Future<void> sendMessage(String text) async {
    if (me == null || me!.sectionId == null || text.trim().isEmpty) return;
    await client.from('messages').insert({
      'section_id': me!.sectionId,
      'user_id': me!.id,
      'body': text.trim(),
    });
  }

  Future<void> sendFile({
    required String fileName,
    required List<int> bytes,
    required String contentType,
    String note = '',
  }) async {
    if (me?.sectionId == null) return;
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '${me!.sectionId}/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await client.storage.from('materials').uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: sb.FileOptions(contentType: contentType, upsert: true),
        );
    final url = client.storage.from('materials').getPublicUrl(path);
    await client.from('messages').insert({
      'section_id': me!.sectionId,
      'user_id': me!.id,
      'body': note,
      'file_url': url,
      'file_name': fileName,
    });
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
  }) async {
    if (me == null) return;
    busy = true;
    notifyListeners();
    try {
      // A slot is shared only inside a group; without one it stays personal.
      final shared = shareWithSection && me!.sectionId != null;
      final rows = weekdays
          .map((day) => {
                'owner_id': shared ? null : me!.id,
                'section_id': me!.sectionId,
                'subject': subject.trim(),
                'topic': topic.trim(),
                'weekday': day,
                'start_min': startMin,
                'end_min': endMin,
                'kind': kind,
                'room': room.trim(),
                'is_shared': shared,
              })
          .toList();
      await client.from('timetable').insert(rows);
      await _loadEverything();
      await _refreshPoints();
      await _rescheduleAlarms();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> deleteEntry(String id) async {
    await client.from('timetable').delete().eq('id', id);
    entries = entries.where((e) => e.id != id).toList();
    notifyListeners();
    await _rescheduleAlarms();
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

  // -------------------------------------------------------------- exams
  /// Any group member can add an exam manually; the author or the section
  /// admin can edit or remove it later.
  bool canManageExam(Exam exam) =>
      me != null && (me!.isAdmin || exam.createdBy == me!.id);

  Future<void> addExam({
    required String subject,
    required String title,
    required DateTime date,
    required int startMin,
    required int durationMin,
    required String room,
  }) async {
    if (me?.sectionId == null) return;
    await client.from('exams').insert({
      'section_id': me!.sectionId,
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
  }) async {
    if (me?.sectionId == null) return;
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
  }) async {
    if (me?.sectionId == null) return;
    await client.from('assignments').insert({
      'section_id': me!.sectionId,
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
    await client.from('attendance').upsert({
      'user_id': me!.id,
      'subject': subject,
      'on_date': dayKey(date),
      'status': status,
    }, onConflict: 'user_id,subject,on_date');
    final rows =
        await client.from('attendance').select().eq('user_id', me!.id).order('on_date', ascending: false);
    attendance = rows.map((r) => AttendanceRecord.fromMap(r)).toList();
    await _refreshPoints();
    notifyListeners();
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
    );
    notifyListeners();
  }

  // ------------------------------------------------------------ getters
  DateTime get today => DateTime.now();

  List<TimetableEntry> get todayEntries {
    final list = entries.where((e) => e.weekday == DateTime.now().weekday).toList()
      ..sort((a, b) => a.startMin.compareTo(b.startMin));
    return list;
  }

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

  List<TimetableEntry> entriesFor(int weekday) =>
      entries.where((e) => e.weekday == weekday).toList()
        ..sort((a, b) => a.startMin.compareTo(b.startMin));

  List<Exam> get upcomingExams {
    final now = DateTime.now();
    return exams.where((e) => e.startsAt.isAfter(now.subtract(const Duration(hours: 3)))).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Exam? get nextExam => upcomingExams.isEmpty ? null : upcomingExams.first;

  List<Assignment> get pendingAssignments {
    final list = assignments.where((a) => !a.submitted).toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return list;
  }

  List<AttendanceSummary> get attendanceSummary {
    final map = <String, List<AttendanceRecord>>{};
    for (final r in attendance) {
      map.putIfAbsent(r.subject, () => []).add(r);
    }
    final out = map.entries.map((e) {
      final present = e.value.where((r) => r.status == 'present').length;
      final total = e.value.where((r) => r.status != 'cancelled').length;
      return AttendanceSummary(e.key, present, total);
    }).toList()
      ..sort((a, b) => a.percent.compareTo(b.percent));
    return out;
  }

  int get overallAttendancePercent {
    final present = attendance.where((r) => r.status == 'present').length;
    final total = attendance.where((r) => r.status != 'cancelled').length;
    return total == 0 ? 0 : ((present / total) * 100).round();
  }

  int get streak {
    final days = <String>{
      ...completedDates.values.expand((s) => s),
      ...attendance.map((r) => dayKey(r.date)),
    };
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
