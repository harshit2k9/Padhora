import 'package:intl/intl.dart';

int asInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? fallback;
}

double asDouble(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? fallback;
}

String asString(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

bool asBool(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == 't';
  return fallback;
}

DateTime? asDate(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString())?.toLocal();
}

const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdayFull = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String fmtMinutes(int minutes) {
  final h = (minutes ~/ 60) % 24;
  final m = minutes % 60;
  final ampm = h >= 12 ? 'PM' : 'AM';
  final hh = h % 12 == 0 ? 12 : h % 12;
  return '$hh:${m.toString().padLeft(2, '0')} $ampm';
}

String fmtTimeRange(int start, int end) => '${fmtMinutes(start)} – ${fmtMinutes(end)}';

/// Next date-time for a weekly slot. [weekday] is 1 = Monday … 7 = Sunday.
DateTime nextOccurrence(int weekday, int startMin, {DateTime? from}) {
  final now = from ?? DateTime.now();
  var candidate = DateTime(
    now.year,
    now.month,
    now.day,
    startMin ~/ 60,
    startMin % 60,
  );
  final diff = (weekday - now.weekday + 7) % 7;
  candidate = candidate.add(Duration(days: diff));
  if (!candidate.isAfter(now)) {
    candidate = candidate.add(const Duration(days: 7));
  }
  return candidate;
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Standard group name: `Section(MCE-2) - College (DTU) - Grad Year ('30)`.
String standardGroupName({
  required String section,
  required String college,
  required String gradYear,
}) {
  var year = gradYear.trim().replaceAll(RegExp(r"^['’]"), '');
  if (year.length == 4) year = year.substring(2);
  final cleanSection = section.trim().replaceAll(RegExp(r'^section\s*', caseSensitive: false), '');
  final cleanCollege = college.trim().replaceAll(RegExp(r'^college\s*', caseSensitive: false), '');
  return "Section($cleanSection) - College ($cleanCollege) - Grad Year ('$year)";
}

/// Monday 00:00 of the week that contains [from] (defaults to now).
DateTime startOfWeek([DateTime? from]) {
  final d = from ?? DateTime.now();
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

/// Mirrors the database trigger: 2 points per 5 focused minutes.
int focusPointsFor(int minutes) => (minutes ~/ 5) * 2;

/// "45m", "2h", "2.5h" — compact enough for a stat tile.
String hoursLabel(int minutes) {
  if (minutes <= 0) return '0h';
  if (minutes < 60) return '${minutes}m';
  final h = minutes / 60;
  return h == h.roundToDouble() ? '${h.toInt()}h' : '${h.toStringAsFixed(1)}h';
}

/// "1h", "1.5h", "2h" for attendance hours.
String fmtHours(double hours) {
  if (hours <= 0) return '0h';
  final rounded = (hours * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? '${rounded.toInt()}h'
      : '${rounded.toStringAsFixed(1)}h';
}

String prettyDate(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(d.year, d.month, d.day);
  final diff = target.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  return DateFormat('EEE, d MMM').format(d);
}

class Profile {
  final String id;
  final String name;
  final String email;
  final int? sectionId;
  final String role;
  final int points;
  final String referralCode;
  final String color;

  const Profile({
    required this.id,
    required this.name,
    required this.email,
    required this.sectionId,
    required this.role,
    required this.points,
    required this.referralCode,
    required this.color,
  });

  bool get isAdmin => role == 'admin';
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return 'S';
    if (parts.length == 1) return parts.first.characters1();
    return '${parts.first.characters1()}${parts.last.characters1()}';
  }

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: asString(m['id']),
        name: asString(m['name'], 'Student'),
        email: asString(m['email']),
        sectionId: m['section_id'] == null ? null : asInt(m['section_id']),
        role: asString(m['role'], 'student'),
        points: asInt(m['points']),
        referralCode: asString(m['referral_code']),
        color: asString(m['color'], '#7C5CFF'),
      );
}

extension on String {
  String characters1() => isEmpty ? 'S' : this[0].toUpperCase();
}

class Section {
  final int id;
  final String name;
  final String branch;
  final int year;
  final String description;
  final String inviteCode;
  final int memberCount;
  final bool isMember;
  final bool isAdmin;
  /// Your role in this group, when you belong to it.
  final String role;
  /// True for the group whose timetable, chat and exams the app is showing.
  final bool isActive;

  const Section({
    required this.id,
    required this.name,
    required this.branch,
    required this.year,
    this.description = '',
    this.inviteCode = '',
    this.memberCount = 0,
    this.isMember = false,
    this.isAdmin = false,
    this.role = 'student',
    this.isActive = false,
  });

  factory Section.fromMap(Map<String, dynamic> m) => Section(
        id: asInt(m['id']),
        name: asString(m['name']),
        branch: asString(m['branch']),
        year: asInt(m['year']),
        description: asString(m['description']),
        inviteCode: asString(m['invite_code']),
        memberCount: asInt(m['member_count']),
        isMember: asBool(m['is_member']),
        isAdmin: asBool(m['is_admin']),
        role: asString(m['role'], 'student'),
        isActive: asBool(m['is_active']),
      );

  String get subtitle {
    final parts = [
      if (branch.isNotEmpty) branch,
      if (year > 0) 'Year $year',
      if (memberCount > 0) '$memberCount member${memberCount == 1 ? '' : 's'}',
    ];
    return parts.join(' · ');
  }
}

class TimetableEntry {
  final String id;
  final String? ownerId;
  /// Null when the student has not joined a group: a personal timetable.
  final int? sectionId;
  final String subject;
  final String topic;
  final int weekday;
  final int startMin;
  final int endMin;
  final String kind; // 'class' | 'study'
  final String room;
  final bool isShared;
  /// Only classes repeat weekly. Study blocks run daily from [startDate].
  final bool isRepeating;
  /// First day the slot appears. Null means no start limit (older rows).
  final DateTime? startDate;
  /// Last day the slot appears. Null means it keeps going.
  final DateTime? endDate;

  const TimetableEntry({
    required this.id,
    required this.ownerId,
    required this.sectionId,
    required this.subject,
    required this.topic,
    required this.weekday,
    required this.startMin,
    required this.endMin,
    required this.kind,
    required this.room,
    required this.isShared,
    this.isRepeating = true,
    this.startDate,
    this.endDate,
  });

  bool get isStudy => kind == 'study';

  /// Scheduled length of this slot in hours. A 9:00–11:00 class is 2 hours.
  double get hours {
    final minutes = endMin - startMin;
    if (minutes <= 0) return 1;
    return (minutes / 60 * 100).round() / 100;
  }

  /// Class reminders land 30 minutes before the slot, study alarms on time.
  int get reminderMinutesBefore => isStudy ? 0 : 30;

  /// True when this slot is shown on [date].
  ///
  /// Study blocks run every day from [startDate]. A repeating class runs on
  /// its weekday from [startDate] until [endDate]. A one-off class runs only
  /// on its [startDate].
  bool occursOn(DateTime date) {
    final day = dateOnly(date);
    final start = startDate == null ? null : dateOnly(startDate!);
    final end = endDate == null ? null : dateOnly(endDate!);
    if (start != null && day.isBefore(start)) return false;
    if (end != null && day.isAfter(end)) return false;
    if (isStudy) return true;
    if (!isRepeating) {
      return start == null ? day.weekday == weekday : day.isAtSameMomentAs(start);
    }
    return day.weekday == weekday;
  }

  TimetableEntry copyWith({
    String? subject,
    String? topic,
    int? weekday,
    int? startMin,
    int? endMin,
    String? kind,
    String? room,
    bool? isRepeating,
    DateTime? startDate,
    DateTime? endDate,
  }) =>
      TimetableEntry(
        id: id,
        ownerId: ownerId,
        sectionId: sectionId,
        subject: subject ?? this.subject,
        topic: topic ?? this.topic,
        weekday: weekday ?? this.weekday,
        startMin: startMin ?? this.startMin,
        endMin: endMin ?? this.endMin,
        kind: kind ?? this.kind,
        room: room ?? this.room,
        isShared: isShared,
        isRepeating: isRepeating ?? this.isRepeating,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
      );

  factory TimetableEntry.fromMap(Map<String, dynamic> m) => TimetableEntry(
        id: asString(m['id']),
        ownerId: m['owner_id'] == null ? null : asString(m['owner_id']),
        sectionId: m['section_id'] == null ? null : asInt(m['section_id']),
        subject: asString(m['subject']),
        topic: asString(m['topic']),
        weekday: asInt(m['weekday'], 1),
        startMin: asInt(m['start_min']),
        endMin: asInt(m['end_min']),
        kind: asString(m['kind'], 'class'),
        room: asString(m['room']),
        isShared: asBool(m['is_shared']),
        isRepeating: asBool(m['is_repeating'], true),
        startDate: asDate(m['start_date']),
        endDate: asDate(m['end_date']),
      );
}

class Exam {
  final String id;
  final int sectionId;
  final String subject;
  final String title;
  final DateTime date; // date part only
  final int startMin;
  final int durationMin;
  final String room;
  final String? createdBy;

  const Exam({
    required this.id,
    required this.sectionId,
    required this.subject,
    required this.title,
    required this.date,
    required this.startMin,
    required this.durationMin,
    required this.room,
    this.createdBy,
  });

  DateTime get startsAt =>
      DateTime(date.year, date.month, date.day, startMin ~/ 60, startMin % 60);

  factory Exam.fromMap(Map<String, dynamic> m) {
    final rawDate = asString(m['exam_date']);
    final parts = rawDate.split('-');
    final date = parts.length == 3
        ? DateTime(asInt(parts[0]), asInt(parts[1]), asInt(parts[2]))
        : DateTime.now();
    final time = asString(m['start_time'], '09:00:00').split(':');
    final startMin = asInt(time[0]) * 60 + (time.length > 1 ? asInt(time[1]) : 0);
    return Exam(
      id: asString(m['id']),
      sectionId: asInt(m['section_id']),
      subject: asString(m['subject']),
      title: asString(m['title']),
      date: date,
      startMin: startMin,
      durationMin: asInt(m['duration_min'], 120),
      room: asString(m['room']),
      createdBy: m['created_by'] == null ? null : asString(m['created_by']),
    );
  }
}

class Assignment {
  final String id;
  final int sectionId;
  final String subject;
  final String title;
  final String details;
  final DateTime dueAt;
  final String? createdBy;
  bool submitted;

  Assignment({
    required this.id,
    required this.sectionId,
    required this.subject,
    required this.title,
    required this.details,
    required this.dueAt,
    this.createdBy,
    this.submitted = false,
  });

  Duration get remaining => dueAt.difference(DateTime.now());
  bool get isOverdue => remaining.isNegative;
  bool get isUrgent => !isOverdue && remaining.inHours < 12;

  factory Assignment.fromMap(Map<String, dynamic> m, {bool submitted = false}) =>
      Assignment(
        id: asString(m['id']),
        sectionId: asInt(m['section_id']),
        subject: asString(m['subject']),
        title: asString(m['title']),
        details: asString(m['details']),
        dueAt: asDate(m['due_at']) ?? DateTime.now(),
        createdBy: m['created_by'] == null ? null : asString(m['created_by']),
        submitted: submitted,
      );
}

class AttendanceRecord {
  final String id;
  final String subject;
  final DateTime date;
  final String status;

  /// Hours counted for this mark (the scheduled length of the class).
  /// Older rows without an `hours` column default to 1 hour.
  final double hours;

  const AttendanceRecord({
    required this.id,
    required this.subject,
    required this.date,
    required this.status,
    this.hours = 1,
  });

  factory AttendanceRecord.fromMap(Map<String, dynamic> m) {
    final raw = asString(m['on_date']);
    final parts = raw.split('-');
    final h = asDouble(m['hours'], 1);
    return AttendanceRecord(
      id: asString(m['id']),
      subject: asString(m['subject']),
      date: parts.length == 3
          ? DateTime(asInt(parts[0]), asInt(parts[1]), asInt(parts[2]))
          : DateTime.now(),
      status: asString(m['status'], 'present'),
      hours: h > 0 ? h : 1,
    );
  }
}

class FocusSession {
  final String id;
  final String? entryId;
  final String subject;
  final DateTime date;
  final int minutes;
  final int points;
  final DateTime createdAt;

  const FocusSession({
    required this.id,
    required this.entryId,
    required this.subject,
    required this.date,
    required this.minutes,
    required this.points,
    required this.createdAt,
  });

  factory FocusSession.fromMap(Map<String, dynamic> m) {
    final raw = asString(m['on_date']);
    final parts = raw.split('-');
    return FocusSession(
      id: asString(m['id']),
      entryId: m['entry_id'] == null ? null : asString(m['entry_id']),
      subject: asString(m['subject']),
      date: parts.length == 3
          ? DateTime(asInt(parts[0]), asInt(parts[1]), asInt(parts[2]))
          : DateTime.now(),
      minutes: asInt(m['minutes']),
      points: asInt(m['points']),
      createdAt: asDate(m['created_at']) ?? DateTime.now(),
    );
  }
}

/// Planned minutes from the timetable vs minutes actually focused, per subject.
class SubjectHours {
  final String subject;
  final int plannedMinutes;
  final int focusedMinutes;

  const SubjectHours(this.subject, this.plannedMinutes, this.focusedMinutes);

  int get totalMinutes => plannedMinutes + focusedMinutes;
}

/// Attendance totals in hours. [present] and [total] are hour sums.
class AttendanceSummary {
  final String subject;
  final double present;
  final double total;

  const AttendanceSummary(this.subject, this.present, this.total);

  int get percent => total <= 0 ? 0 : ((present / total) * 100).round();
  int get neededTo75 {
    if (total <= 0) return 0;
    var need = 0;
    var p = present;
    var t = total;
    while ((p / t) * 100 < 75 && need < 400) {
      p += 1;
      t += 1;
      need++;
    }
    return need;
  }

  int get canSkip {
    if (total <= 0) return 0;
    var skip = 0;
    while (total + skip > 0 && (present / (total + skip)) * 100 >= 75) {
      skip++;
      if (skip > 400) break;
    }
    return skip > 0 ? skip - 1 : 0;
  }
}

class ChatMessage {
  final int id;
  final String userId;
  final String body;
  final String? fileUrl;
  final String? fileName;
  final DateTime createdAt;
  final String authorName;
  final String authorColor;

  const ChatMessage({
    required this.id,
    required this.userId,
    required this.body,
    required this.fileUrl,
    required this.fileName,
    required this.createdAt,
    required this.authorName,
    required this.authorColor,
  });

  factory ChatMessage.fromMap(Map<String, dynamic> m, Map<String, Profile> people) {
    final uid = asString(m['user_id']);
    final author = people[uid];
    return ChatMessage(
      id: asInt(m['id']),
      userId: uid,
      body: asString(m['body']),
      fileUrl: m['file_url'] == null ? null : asString(m['file_url']),
      fileName: m['file_name'] == null ? null : asString(m['file_name']),
      createdAt: asDate(m['created_at']) ?? DateTime.now(),
      authorName: author?.name ?? 'Student',
      authorColor: author?.color ?? '#7C5CFF',
    );
  }
}

class AppNotification {
  final int id;
  final String title;
  final String body;
  final String kind;
  bool isRead;
  final DateTime createdAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: asInt(m['id']),
        title: asString(m['title']),
        body: asString(m['body']),
        kind: asString(m['kind'], 'system'),
        isRead: asBool(m['is_read']),
        createdAt: asDate(m['created_at']) ?? DateTime.now(),
      );
}

class LeaderRow {
  final Profile profile;
  final int points;
  int rank;

  LeaderRow({required this.profile, required this.points, this.rank = 0});
}

String humanIn(Duration d) {
  if (d.isNegative) {
    final late = d.abs();
    if (late.inDays > 0) return '${late.inDays}d overdue';
    if (late.inHours > 0) return '${late.inHours}h overdue';
    return '${late.inMinutes}m overdue';
  }
  if (d.inDays > 0) return 'in ${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours > 0) return 'in ${d.inHours}h ${d.inMinutes % 60}m';
  return 'in ${d.inMinutes}m';
}
