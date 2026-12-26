import 'dart:convert';

import 'package:share_plus/share_plus.dart';

import '../models.dart';

/// A single calendar entry in the export.
class IcsEvent {
  final String uid;
  final String title;
  final String description;
  final String location;
  final DateTime start;
  final DateTime end;
  /// Full RRULE value, e.g. "FREQ=WEEKLY;BYDAY=MO" or "FREQ=DAILY".
  /// Empty for one-off events.
  final String rrule;

  const IcsEvent({
    required this.uid,
    required this.title,
    required this.description,
    required this.location,
    required this.start,
    required this.end,
    this.rrule = '',
  });
}

String _utc(DateTime d) {
  final u = d.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}T'
      '${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

String _escape(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\n', r'\n');

/// RFC 5545 line folding: no physical line longer than 75 octets.
List<String> _fold(String line) {
  final out = <String>[];
  var current = line;
  while (current.length > 73) {
    out.add('${current.substring(0, 73)}');
    current = ' ${current.substring(73)}';
  }
  out.add(current);
  return out;
}

/// Builds a valid VCALENDAR document. Kept pure so it can be unit tested.
String buildIcs({
  required List<TimetableEntry> entries,
  required List<Exam> exams,
  DateTime? now,
  String calendarName = 'Padhora',
}) {
  final stamp = _utc(now ?? DateTime.now());
  final weekStart = startOfWeek(now);
  final events = <IcsEvent>[];

  for (final e in entries) {
    // DTSTART is the start date when set, otherwise the weekday this week.
    final dayOffset = e.weekday - 1;
    final day = e.startDate == null
        ? weekStart.add(Duration(days: dayOffset))
        : dateOnly(e.startDate!);
    final start = DateTime(day.year, day.month, day.day, e.startMin ~/ 60, e.startMin % 60);
    final end = DateTime(day.year, day.month, day.day, e.endMin ~/ 60, e.endMin % 60);
    const days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
    final rule = e.isStudy
        ? 'FREQ=DAILY'
        : e.isRepeating
            ? 'FREQ=WEEKLY;BYDAY=${days[(e.weekday - 1).clamp(0, 6)]}'
            : '';
    events.add(IcsEvent(
      uid: 'slot-${e.id}@padhora',
      title: '${e.subject}${e.topic.isEmpty ? '' : ' · ${e.topic}'}',
      description: '${e.isStudy ? 'Daily study block' : 'Class'} planned in Padhora',
      location: e.room,
      start: start,
      end: end,
      rrule: rule,
    ));
  }

  for (final exam in exams) {
    final start = exam.startsAt;
    events.add(IcsEvent(
      uid: 'exam-${exam.id}@padhora',
      title: 'Exam · ${exam.subject}${exam.title.isEmpty ? '' : ' · ${exam.title}'}',
      description: 'Exam added in Padhora',
      location: exam.room,
      start: start,
      end: start.add(Duration(minutes: exam.durationMin)),
    ));
  }

  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Padhora//Study planner//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:${_escape(calendarName)}',
    ...events.expand((event) {
      final body = <String>[
        'BEGIN:VEVENT',
        'UID:${event.uid}',
        'DTSTAMP:$stamp',
        'DTSTART:${_utc(event.start)}',
        'DTEND:${_utc(event.end)}',
        'SUMMARY:${_escape(event.title)}',
        if (event.description.isNotEmpty) 'DESCRIPTION:${_escape(event.description)}',
        if (event.location.isNotEmpty) 'LOCATION:${_escape(event.location)}',
        if (event.rrule.isNotEmpty) 'RRULE:${event.rrule}',
        'END:VEVENT',
      ];
      return body;
    }),
    'END:VCALENDAR',
    '',
  ];

  return lines.expand(_fold).join('\r\n');
}

/// Opens the native share sheet with the .ics file attached.
Future<void> exportCalendar({
  required List<TimetableEntry> entries,
  required List<Exam> exams,
  String calendarName = 'Padhora timetable',
}) async {
  final ics = buildIcs(entries: entries, exams: exams, calendarName: calendarName);
  final bytes = utf8.encode(ics);
  await SharePlus.instance.share(ShareParams(
    subject: calendarName,
    text: 'Your Padhora timetable and exam dates.',
    files: [
      XFile.fromData(
        bytes,
        mimeType: 'text/calendar',
        name: 'padhora.ics',
      ),
    ],
    fileNameOverrides: const ['padhora.ics'],
  ));
}
