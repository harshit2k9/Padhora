import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';

/// Schedules real OS-level alarms for study slots, classes, assignment
/// deadlines and exams. These fire even when the app is closed.
class AlarmService {
  AlarmService._();
  static final AlarmService instance = AlarmService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _scheduled = 0;

  int get scheduledCount => _scheduled;

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Falls back to the timezone package default (UTC) — alarms still fire,
      // only the wall clock mapping would drift for unusual zones.
    }
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: android),
      );
    } catch (_) {
      // Notifications unavailable (e.g. tests / desktop preview).
    }
    _ready = true;
  }

  Future<void> requestPermissions() async {
    if (!Platform.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    try {
      await android?.requestNotificationsPermission();
    } catch (_) {}
    try {
      await android?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } catch (_) {}
    _scheduled = 0;
  }

  /// Rebuilds every upcoming alarm. Safe to call after any timetable change.
  Future<int> scheduleAll({
    required List<TimetableEntry> entries,
    required List<Assignment> assignments,
    required List<Exam> exams,
    Map<String, bool> skipped = const {},
    Map<String, TimetableEntry> overrides = const {},
  }) async {
    await init();
    await cancelAll();

    var id = 1000;
    final now = DateTime.now();
    var scheduled = 0;
    final today = DateTime(now.year, now.month, now.day);

    // Look ahead 14 days. Study blocks run daily, classes run on their
    // weekdays; start/end dates and one-day edits are respected.
    for (var offset = 0; offset < 14; offset++) {
      final day = today.add(Duration(days: offset));
      final key = dayKey(day);
      for (final base in entries) {
        final exceptionKey = '${base.id}|$key';
        if (skipped[exceptionKey] == true) continue;
        final entry = overrides[exceptionKey] ?? base;
        if (!entry.occursOn(day) && overrides[exceptionKey] == null) continue;
        final when = DateTime(
          day.year,
          day.month,
          day.day,
          entry.startMin ~/ 60,
          entry.startMin % 60,
        );
        if (entry.isStudy) {
          scheduled += await _schedule(
            id: id++,
            title: '📚 Study time · ${entry.subject}',
            body: entry.topic.isEmpty
                ? 'Your study block starts now. You earn 10 points for showing up.'
                : '${entry.topic} · starts now. You earn 10 points for showing up.',
            when: when,
            channel: 'study_alarms',
            channelName: 'Study alarms',
          );
        } else {
          scheduled += await _schedule(
            id: id++,
            title: '⏰ ${entry.subject} in 30 minutes',
            body: '${entry.topic.isEmpty ? 'Class' : entry.topic}'
                '${entry.room.isEmpty ? '' : ' · ${entry.room}'} · starts at ${fmtMinutes(entry.startMin)}',
            when: when.subtract(const Duration(minutes: 30)),
            channel: 'class_reminders',
            channelName: 'Class reminders',
          );
          scheduled += await _schedule(
            id: id++,
            title: '🔔 ${entry.subject} is starting',
            body: '${entry.room.isEmpty ? 'Your class' : entry.room} · ${fmtTimeRange(entry.startMin, entry.endMin)}',
            when: when,
            channel: 'class_reminders',
            channelName: 'Class reminders',
          );
        }
      }
    }

    for (final assignment in assignments) {
      if (assignment.submitted) continue;
      final offsets = {
        24: '⏳ 24 hours left',
        12: '⏳ 12 hours left',
        6: '🔥 6 hours left',
      };
      for (final pair in offsets.entries) {
        final when = assignment.dueAt.subtract(Duration(hours: pair.key));
        if (when.isBefore(now)) continue;
        scheduled += await _schedule(
          id: id++,
          title: '${pair.value} · ${assignment.subject}',
          body: '${assignment.title} — due ${fmtMinutes(assignment.dueAt.hour * 60 + assignment.dueAt.minute)}. '
              'Submit for +25 points.',
          when: when,
          channel: 'assignments',
          channelName: 'Assignment deadlines',
        );
      }
    }

    for (final exam in exams) {
      final start = exam.startsAt;
      if (start.isBefore(now)) continue;
      scheduled += await _schedule(
        id: id++,
        title: '📝 ${exam.subject} exam tomorrow',
        body: '${exam.title.isEmpty ? 'Exam' : exam.title} · '
            '${fmtMinutes(exam.startMin)}${exam.room.isEmpty ? '' : ' · ${exam.room}'}',
        when: start.subtract(const Duration(hours: 20)),
        channel: 'exams',
        channelName: 'Exam reminders',
      );
      scheduled += await _schedule(
        id: id++,
        title: '📝 ${exam.subject} exam in 2 hours',
        body: 'Hall ticket, ID card and calculator. Room ${exam.room.isEmpty ? 'TBA' : exam.room}.',
        when: start.subtract(const Duration(hours: 2)),
        channel: 'exams',
        channelName: 'Exam reminders',
      );
    }

    _scheduled = scheduled;
    return scheduled;
  }

  Future<int> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String channel,
    required String channelName,
  }) async {
    if (when.isBefore(DateTime.now())) return 0;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        channelName,
        channelDescription: 'Padhora reminders',
        importance: Importance.max,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(body),
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
      ),
    );
    final target = tz.TZDateTime.from(when, tz.local);
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: target,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
      return 1;
    } on PlatformException {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: target,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        return 1;
      } catch (_) {
        return 0;
      }
    } catch (_) {
      return 0;
    }
  }

  /// Fires an immediate notification so students can confirm alarms work.
  Future<void> showTest() async {
    await init();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'study_alarms',
        'Study alarms',
        channelDescription: 'Padhora reminders',
        importance: Importance.max,
        priority: Priority.high,
      ),
    );
    try {
      await _plugin.show(
        id: 42,
        title: '🔔 Alarms are working',
        body: 'You will be reminded 30 minutes before class and right when your study block starts.',
        notificationDetails: details,
      );
    } catch (_) {}
  }
}
