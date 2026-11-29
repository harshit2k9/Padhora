import 'package:flutter_test/flutter_test.dart';
import 'package:studyhive/models.dart';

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
}
