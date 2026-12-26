import '../models.dart';

class RevisionSlot {
  final int weekday; // 1 = Monday
  final DateTime date;
  final int startMin;
  final int endMin;
  final String topic;

  const RevisionSlot({
    required this.weekday,
    required this.date,
    required this.startMin,
    required this.endMin,
    required this.topic,
  });
}

/// Spreads [topics] over free study windows between tomorrow and [examDate].
///
/// A window is free when it does not overlap any existing timetable slot on
/// that weekday. Each day gets up to [maxSessionsPerDay] blocks of
/// [sessionMinutes], inside [dayStartMin]..[dayEndMin]. Returns fewer slots
/// than topics when the calendar is full; the caller falls back to
/// scheduling an extra block on the busiest free day only if it asks again.
List<RevisionSlot> planRevision({
  required List<String> topics,
  required DateTime examDate,
  required List<TimetableEntry> entries,
  DateTime? now,
  int sessionMinutes = 45,
  int dayStartMin = 9 * 60,
  int dayEndMin = 22 * 60,
  int maxSessionsPerDay = 2,
}) {
  final pending = topics.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  if (pending.isEmpty) return const [];

  final today = now ?? DateTime.now();
  final start = DateTime(today.year, today.month, today.day).add(const Duration(days: 1));
  final end = DateTime(examDate.year, examDate.month, examDate.day);
  final slots = <RevisionSlot>[];
  var topicIndex = 0;

  for (var day = start; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
    if (topicIndex >= pending.length) break;
    // Never plan study blocks on exam day itself.
    if (day.isAtSameMomentAs(end)) break;

    final dayEntries = entries.where((e) => e.occursOn(day)).toList()
      ..sort((a, b) => a.startMin.compareTo(b.startMin));
    var cursor = dayStartMin;
    var placed = 0;

    for (final entry in dayEntries) {
      if (placed >= maxSessionsPerDay) break;
      while (cursor + sessionMinutes <= entry.startMin && placed < maxSessionsPerDay) {
        if (topicIndex >= pending.length) break;
        slots.add(RevisionSlot(
          weekday: day.weekday,
          date: dateOnly(day),
          startMin: cursor,
          endMin: cursor + sessionMinutes,
          topic: pending[topicIndex++],
        ));
        cursor += sessionMinutes + 15;
        placed++;
      }
      cursor = cursor > entry.endMin ? cursor : entry.endMin;
    }
    while (cursor + sessionMinutes <= dayEndMin &&
        placed < maxSessionsPerDay &&
        topicIndex < pending.length) {
      slots.add(RevisionSlot(
        weekday: day.weekday,
        date: dateOnly(day),
        startMin: cursor,
        endMin: cursor + sessionMinutes,
        topic: pending[topicIndex++],
      ));
      cursor += sessionMinutes + 15;
      placed++;
    }
  }

  return slots;
}
