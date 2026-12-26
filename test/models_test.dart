import 'package:flutter_test/flutter_test.dart';
import 'package:padhora/models.dart';
import 'package:padhora/models_extra.dart';

void main() {
  test('formats minutes into a 12-hour clock', () {
    expect(fmtMinutes(19 * 60), '7:00 PM');
    expect(fmtMinutes(9 * 60 + 5), '9:05 AM');
    expect(fmtMinutes(0), '12:00 AM');
    expect(fmtMinutes(12 * 60 + 30), '12:30 PM');
  });

  test('nextOccurrence lands on the right weekday and after now', () {
    final from = DateTime(2026, 11, 27, 8, 0); // a Friday, before the slot
    final next = nextOccurrence(1, 9 * 60, from: from); // Monday
    expect(next.weekday, 1);
    expect(next.hour, 9);
    expect(next.isAfter(from), isTrue);
    expect(next.difference(from).inDays, 3);
  });

  test('attendance maths keeps the 75% cutoff honest', () {
    final summary = AttendanceSummary('DBMS', 9, 10);
    expect(summary.percent, 90);
    expect(summary.neededTo75, 0);
    expect(summary.canSkip, 2);

    final low = AttendanceSummary('OS', 6, 10);
    expect(low.percent, 60);
    expect(low.neededTo75, greaterThan(0));
  });

  test('humanIn reads naturally', () {
    expect(humanIn(const Duration(hours: 30)), 'in 1d 6h');
    expect(humanIn(const Duration(minutes: -20)), '20m overdue');
  });

  test('startOfWeek lands on Monday at midnight', () {
    final monday = startOfWeek(DateTime(2026, 12, 2, 15, 40)); // a Wednesday
    expect(monday, DateTime(2026, 11, 30));
    expect(monday.weekday, 1);
    // A Monday is already the start of its own week.
    expect(startOfWeek(DateTime(2026, 11, 30, 9)), DateTime(2026, 11, 30));
  });

  test('focus points mirror the database trigger', () {
    expect(focusPointsFor(0), 0);
    expect(focusPointsFor(4), 0);
    expect(focusPointsFor(5), 2);
    expect(focusPointsFor(25), 10);
    expect(focusPointsFor(60), 24);
  });

  test('hoursLabel stays compact for stat tiles', () {
    expect(hoursLabel(0), '0h');
    expect(hoursLabel(45), '45m');
    expect(hoursLabel(120), '2h');
    expect(hoursLabel(150), '2.5h');
  });

  test('slots respect start dates, end dates and daily study blocks', () {
    final study = TimetableEntry(
      id: 's1',
      ownerId: 'u1',
      sectionId: null,
      subject: 'DBMS',
      topic: 'Normalisation',
      weekday: 1,
      startMin: 9 * 60,
      endMin: 10 * 60,
      kind: 'study',
      room: '',
      isShared: false,
      startDate: DateTime(2026, 12, 25),
    );
    expect(study.occursOn(DateTime(2026, 12, 24)), isFalse);
    expect(study.occursOn(DateTime(2026, 12, 25)), isTrue);
    expect(study.occursOn(DateTime(2026, 12, 27)), isTrue); // Sunday

    final repeatClass = TimetableEntry(
      id: 'c1',
      ownerId: 'u1',
      sectionId: null,
      subject: 'OS',
      topic: '',
      weekday: 1,
      startMin: 11 * 60,
      endMin: 12 * 60,
      kind: 'class',
      room: 'A1',
      isShared: false,
      startDate: DateTime(2026, 12, 23),
      endDate: DateTime(2026, 12, 31),
    );
    expect(repeatClass.occursOn(DateTime(2026, 12, 21)), isFalse); // before start
    expect(repeatClass.occursOn(DateTime(2026, 12, 28)), isTrue); // Monday
    expect(repeatClass.occursOn(DateTime(2027, 1, 4)), isFalse); // after end
    expect(repeatClass.occursOn(DateTime(2026, 12, 29)), isFalse); // Tuesday
  });

  test('group names follow the standard format', () {
    expect(
      standardGroupName(section: 'MCE-2', college: 'DTU', gradYear: "'30"),
      "Section(MCE-2) - College (DTU) - Grad Year ('30)",
    );
    expect(
      standardGroupName(section: 'Section MCE-2', college: 'College DTU', gradYear: '2030'),
      "Section(MCE-2) - College (DTU) - Grad Year ('30)",
    );
  });

  test('merged rows remember which group they came from', () {
    final resource = ResourceItem.fromMap({
      'id': 'r1',
      'subject': 'DBMS',
      'category': 'notes',
      'title': 'Unit 3 notes',
      'file_name': 'unit3.pdf',
      'file_url': 'https://example.test/unit3.pdf',
      'uploaded_by': 'u1',
      'section_id': 7,
    });
    expect(resource.sectionId, 7);
    expect(resource.label, 'Unit 3 notes');

    final doubt = Doubt.fromMap({
      'id': 'd1',
      'user_id': 'u1',
      'subject': 'OS',
      'title': 'Deadlock?',
      'body': 'Why does it happen?',
      'section_id': 3,
    }, const <String, Profile>{});
    expect(doubt.sectionId, 3);
    expect(doubt.isResolved, isFalse);
  });
}
