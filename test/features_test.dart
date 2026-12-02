import 'package:flutter_test/flutter_test.dart';
import 'package:padhora/models.dart';
import 'package:padhora/services/ics.dart';
import 'package:padhora/services/revision.dart';

void main() {
  test('ICS export is a valid weekly calendar with exams', () {
    final entry = TimetableEntry(
      id: 'slot-1',
      ownerId: 'u1',
      sectionId: null,
      subject: 'DBMS',
      topic: 'Normalisation, keys',
      weekday: 1,
      startMin: 9 * 60,
      endMin: 10 * 60,
      kind: 'study',
      room: 'Library',
      isShared: false,
    );
    final exam = Exam(
      id: 'exam-1',
      sectionId: 1,
      subject: 'DBMS',
      title: 'Mid sem',
      date: DateTime(2026, 12, 10),
      startMin: 9 * 60,
      durationMin: 90,
      room: 'Hall 2',
    );

    final ics = buildIcs(
      entries: [entry],
      exams: [exam],
      now: DateTime(2026, 12, 2),
    );

    expect(ics.startsWith('BEGIN:VCALENDAR\r\n'), isTrue);
    expect(ics.trimRight().endsWith('END:VCALENDAR'), isTrue);
    expect(ics, contains('RRULE:FREQ=WEEKLY;BYDAY=MO'));
    expect(ics, contains('DTSTART:'));
    expect(ics, contains('SUMMARY:DBMS · Normalisation\\, keys'));
    expect(ics, contains('LOCATION:Library'));
    expect(ics, contains('SUMMARY:Exam · DBMS · Mid sem'));
    // Every physical line stays within the RFC 5545 limit.
    for (final line in ics.split('\r\n')) {
      expect(line.length, lessThanOrEqualTo(75));
    }
  });

  test('revision planner spreads topics over free days before the exam', () {
    final slots = planRevision(
      topics: const ['Normalisation', 'Transactions', 'Indexing', 'Joins', 'Views'],
      examDate: DateTime(2026, 12, 6),
      entries: const [],
      now: DateTime(2026, 12, 2),
      maxSessionsPerDay: 2,
    );

    // Only 3 usable days (3rd, 4th, 5th) at 2 sessions a day.
    expect(slots.length, 5);
    expect(slots.first.topic, 'Normalisation');
    expect(slots.last.topic, 'Views');
    expect(slots.every((s) => s.endMin - s.startMin == 45), isTrue);
    expect(slots.map((s) => s.weekday).toSet().length, 3);
    expect(slots.any((s) => s.weekday == DateTime.sunday), isFalse);
  });

  test('revision planner avoids existing timetable blocks', () {
    final busy = TimetableEntry(
      id: 'b1',
      ownerId: 'u1',
      sectionId: null,
      subject: 'Maths',
      topic: '',
      weekday: 4,
      startMin: 9 * 60,
      endMin: 12 * 60,
      kind: 'class',
      room: '',
      isShared: false,
    );

    final slots = planRevision(
      topics: const ['Graphs'],
      examDate: DateTime(2026, 12, 6),
      entries: [busy],
      now: DateTime(2026, 12, 2),
      maxSessionsPerDay: 1,
    );

    expect(slots, hasLength(1));
    // The Thursday morning is busy, so the slot lands after that class.
    expect(slots.first.weekday, DateTime.thursday);
    expect(slots.first.startMin, 12 * 60);
  });
}
