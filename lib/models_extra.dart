import 'package:flutter/material.dart';

import 'models.dart';

class ResourceItem {
  final String id;
  final String subject;
  final String category; // notes | pyqs | syllabus
  final String title;
  final String fileName;
  final String fileUrl;
  final String uploaderName;
  final String uploaderId;
  final int upvotes;
  final bool upvoted;
  /// The group the file was shared in. Set when the list is merged from
  /// several groups.
  final int? sectionId;
  final DateTime createdAt;

  const ResourceItem({
    required this.id,
    required this.subject,
    required this.category,
    required this.title,
    required this.fileName,
    required this.fileUrl,
    required this.uploaderName,
    required this.uploaderId,
    required this.upvotes,
    required this.upvoted,
    this.sectionId,
    required this.createdAt,
  });

  factory ResourceItem.fromMap(Map<String, dynamic> m, {bool upvoted = false}) =>
      ResourceItem(
        id: asString(m['id']),
        subject: asString(m['subject']),
        category: asString(m['category'], 'notes'),
        title: asString(m['title']),
        fileName: asString(m['file_name']),
        fileUrl: asString(m['file_url']),
        uploaderId: asString(m['uploaded_by']),
        uploaderName:
            asString((m['profiles'] is Map ? (m['profiles'] as Map)['name'] : null), 'Classmate'),
        upvotes: asInt(m['upvotes']),
        upvoted: asBool(m['upvoted'], upvoted),
        sectionId: m['section_id'] == null ? null : asInt(m['section_id']),
        createdAt: asDate(m['created_at']) ?? DateTime.now(),
      );

  String get label => title.trim().isEmpty ? fileName : title;
}

class Doubt {
  final String id;
  final String userId;
  final String authorName;
  final String subject;
  final String title;
  final String body;
  final String? imageUrl;
  final String? acceptedAnswerId;
  /// The group the question was asked in (useful when boards are merged).
  final int? sectionId;
  final DateTime createdAt;

  const Doubt({
    required this.id,
    required this.userId,
    required this.authorName,
    required this.subject,
    required this.title,
    required this.body,
    required this.imageUrl,
    required this.acceptedAnswerId,
    this.sectionId,
    required this.createdAt,
  });

  bool get isResolved => acceptedAnswerId != null;

  factory Doubt.fromMap(Map<String, dynamic> m, Map<String, Profile> people) => Doubt(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        authorName: people[asString(m['user_id'])]?.name ?? 'Student',
        subject: asString(m['subject']),
        title: asString(m['title']),
        body: asString(m['body']),
        imageUrl: m['image_url'] == null ? null : asString(m['image_url']),
        acceptedAnswerId:
            m['accepted_answer_id'] == null ? null : asString(m['accepted_answer_id']),
        sectionId: m['section_id'] == null ? null : asInt(m['section_id']),
        createdAt: asDate(m['created_at']) ?? DateTime.now(),
      );
}

class DoubtAnswer {
  final String id;
  final String doubtId;
  final String userId;
  final String authorName;
  final String body;
  final DateTime createdAt;

  const DoubtAnswer({
    required this.id,
    required this.doubtId,
    required this.userId,
    required this.authorName,
    required this.body,
    required this.createdAt,
  });

  factory DoubtAnswer.fromMap(Map<String, dynamic> m, Map<String, Profile> people) => DoubtAnswer(
        id: asString(m['id']),
        doubtId: asString(m['doubt_id']),
        userId: asString(m['user_id']),
        authorName: people[asString(m['user_id'])]?.name ?? 'Student',
        body: asString(m['body']),
        createdAt: asDate(m['created_at']) ?? DateTime.now(),
      );
}

class Achievement {
  final String code;
  final String title;
  final String description;
  final String icon;
  final int sort;
  final bool unlocked;

  const Achievement({
    required this.code,
    required this.title,
    required this.description,
    required this.icon,
    required this.sort,
    required this.unlocked,
  });

  IconData get iconData => switch (icon) {
        'fire' => Icons.local_fire_department_rounded,
        'check' => Icons.fact_check_rounded,
        'assignment' => Icons.assignment_turned_in_rounded,
        'trophy' => Icons.emoji_events_rounded,
        _ => Icons.star_rounded,
      };

  factory Achievement.fromMap(Map<String, dynamic> m, {bool unlocked = false}) => Achievement(
        code: asString(m['code']),
        title: asString(m['title']),
        description: asString(m['description']),
        icon: asString(m['icon'], 'star'),
        sort: asInt(m['sort']),
        unlocked: unlocked,
      );
}

/// Badge list built into the app. Used when the server badge tables are not
/// reachable yet, so the stats screen always shows the real badges.
const defaultAchievements = <Achievement>[
  Achievement(
    code: 'streak_7',
    title: 'First 7-Day Streak',
    description: 'Studied on seven days in a row.',
    icon: 'fire',
    sort: 1,
    unlocked: false,
  ),
  Achievement(
    code: 'attendance_100',
    title: 'Perfect Attendance',
    description: '100% attendance in a subject (min 10 classes).',
    icon: 'check',
    sort: 2,
    unlocked: false,
  ),
  Achievement(
    code: 'assignments_10',
    title: 'Deadline Keeper',
    description: 'Submitted ten assignments on time.',
    icon: 'assignment',
    sort: 3,
    unlocked: false,
  ),
  Achievement(
    code: 'top3_week',
    title: 'Top 3 This Week',
    description: 'Finished a week in the top three of the leaderboard.',
    icon: 'trophy',
    sort: 4,
    unlocked: false,
  ),
];

class ExamTopic {
  final String id;
  final String examId;
  final String title;
  final bool done;
  final String? scheduledEntryId;

  const ExamTopic({
    required this.id,
    required this.examId,
    required this.title,
    required this.done,
    this.scheduledEntryId,
  });

  factory ExamTopic.fromMap(Map<String, dynamic> m) => ExamTopic(
        id: asString(m['id']),
        examId: asString(m['exam_id']),
        title: asString(m['title']),
        done: asBool(m['done']),
        scheduledEntryId:
            m['scheduled_entry_id'] == null ? null : asString(m['scheduled_entry_id']),
      );
}

class SectionMemberInfo {
  final String id;
  final String name;
  final String email;
  final String role;
  final int points;
  final bool isMe;

  const SectionMemberInfo({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.points,
    required this.isMe,
  });

  bool get isAdmin => role == 'admin';

  factory SectionMemberInfo.fromMap(Map<String, dynamic> m) => SectionMemberInfo(
        id: asString(m['id']),
        name: asString(m['name'], 'Student'),
        email: asString(m['email']),
        role: asString(m['role'], 'student'),
        points: asInt(m['points']),
        isMe: asBool(m['is_me']),
      );
}

class SemesterArchive {
  final String id;
  final String label;
  final DateTime createdAt;
  final Map<String, dynamic> snapshot;

  const SemesterArchive({
    required this.id,
    required this.label,
    required this.createdAt,
    required this.snapshot,
  });

  int get slotCount => (snapshot['timetable'] as List?)?.length ?? 0;
  int get examCount => (snapshot['exams'] as List?)?.length ?? 0;
  int get assignmentCount => (snapshot['assignments'] as List?)?.length ?? 0;
  int get attendanceCount => (snapshot['attendance'] as List?)?.length ?? 0;

  factory SemesterArchive.fromMap(Map<String, dynamic> m) => SemesterArchive(
        id: asString(m['id']),
        label: asString(m['label'], 'Semester'),
        createdAt: asDate(m['created_at']) ?? DateTime.now(),
        snapshot: Map<String, dynamic>.from(m['snapshot'] ?? const {}),
      );
}

/// One grouped block of global-search results.
class SearchGroup {
  final String title;
  final List<SearchHit> hits;

  const SearchGroup(this.title, this.hits);
}

class SearchHit {
  final String title;
  final String subtitle;
  final String kind; // slot | exam | assignment | message | resource | doubt

  const SearchHit(this.title, this.subtitle, this.kind);
}
