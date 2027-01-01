import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/subpage.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  DateTime _selectedDate = dateOnly(DateTime.now());

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() => _selectedDate = dateOnly(picked));
  }

  void _shiftDay(int days) {
    setState(() => _selectedDate = dateOnly(_selectedDate.add(Duration(days: days))));
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final overall = state.overallAttendancePercent;
    final presentHours = state.attendancePresentHours as double;
    final totalHours = state.attendanceTotalHours as double;

    if (state.loading && state.entries.isEmpty) {
      return const SubPage(
        title: 'Attendance',
        child: Center(child: Loader()),
      );
    }

    if (state.error != null && state.entries.isEmpty) {
      return SubPage(
        title: 'Attendance',
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load attendance',
          message: '${state.error}',
          action: TextButton(
            onPressed: () => state.loadAll(),
            child: const Text('Try again'),
          ),
        ),
      );
    }

    final key = dayKey(_selectedDate);
    final scheduled = (state.entriesForDate(_selectedDate) as List<TimetableEntry>)
        .where((e) => e.kind == 'class')
        .toList();
    final bySubject = <String, List<TimetableEntry>>{};
    for (final entry in scheduled) {
      bySubject.putIfAbsent(entry.subject, () => <TimetableEntry>[]).add(entry);
    }
    final dayRecords = (state.attendance as List<AttendanceRecord>)
        .where((r) => dayKey(r.date) == key)
        .toList();

    return SubPage(
      title: 'Attendance',
      subtitle: totalHours > 0
          ? '${fmtHours(presentHours)} of ${fmtHours(totalHours)} attended'
          : '${state.attendance.length} marks logged',
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _OverallCard(percent: overall, totalHours: totalHours),
          const SizedBox(height: 18),
          _DaySelector(
            date: _selectedDate,
            onPrev: () => _shiftDay(-1),
            onNext: () => _shiftDay(1),
            onPick: _pickDate,
            onToday: () => setState(() => _selectedDate = dateOnly(DateTime.now())),
          ),
          const SizedBox(height: 14),
          SectionLabel('Scheduled classes · ${DateFormat('EEE d MMM').format(_selectedDate)}'),
          if (bySubject.isEmpty)
            EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'No classes scheduled for this date',
              message: 'Pick another day or add a class slot to your timetable.',
              action: TextButton(
                onPressed: _pickDate,
                child: const Text('Choose a date'),
              ),
            )
          else
            ...bySubject.entries.map((group) {
              final subject = group.key;
              final entries = group.value;
              final scheduledHours =
                  entries.fold<double>(0, (sum, e) => sum + e.hours);
              final subjectSummary = (state.attendanceSummary as List<AttendanceSummary>)
                  .firstWhere(
                (s) => s.subject == subject,
                orElse: () => AttendanceSummary(subject, 0, 0),
              );
              final marked = dayRecords.where((r) => r.subject == subject).toList();
              return _SubjectRow(
                subject: subject,
                entries: entries,
                scheduledHours: scheduledHours,
                summary: subjectSummary,
                todayStatus: marked.isEmpty ? null : marked.first.status,
                onMark: (status) =>
                    _mark(context, subject, _selectedDate, scheduledHours, status),
              );
            }),
          if (state.attendance.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionLabel('Recent log'),
            ...(state.attendance as List<AttendanceRecord>)
                .take(12)
                .map((r) => _LogRow(record: r)),
          ],
        ],
      ),
    );
  }

  Future<void> _mark(
    BuildContext context,
    String subject,
    DateTime date,
    double hours,
    String status,
  ) async {
    final state = HiveScope.of(context);
    try {
      await state.markAttendance(
        subject: subject,
        date: date,
        status: status,
        hours: hours,
      );
      if (!context.mounted) return;
      showToast(
        context,
        status == 'present'
            ? 'Marked present · ${fmtHours(hours)} · +5 points'
            : 'Marked $status · ${fmtHours(hours)}',
      );
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not save attendance.', isError: true);
    }
  }
}

class _DaySelector extends StatelessWidget {
  const _DaySelector({
    required this.date,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
    required this.onToday,
  });

  final DateTime date;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onPick;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final isToday = dayKey(today) == dayKey(date);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left_rounded, color: Hive.muted),
            tooltip: 'Previous day',
          ),
          Expanded(
            child: GestureDetector(
              onTap: onPick,
              behavior: HitTestBehavior.opaque,
              child: Column(
                children: [
                  Text(
                    prettyDate(date),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('EEEE, d MMMM').format(date),
                    style: const TextStyle(color: Hive.muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          if (!isToday)
            TextButton(
              onPressed: onToday,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Today', style: TextStyle(fontSize: 11.5)),
            ),
          IconButton(
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, color: Hive.muted),
            tooltip: 'Next day',
          ),
        ],
      ),
    );
  }
}

class _OverallCard extends StatelessWidget {
  const _OverallCard({required this.percent, required this.totalHours});

  final int percent;
  final double totalHours;

  @override
  Widget build(BuildContext context) {
    final safe = percent >= 75;
    final color = totalHours <= 0
        ? Hive.muted
        : safe
            ? Hive.mint
            : Hive.orange;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          ProgressRing(percent: totalHours <= 0 ? 0 : percent, size: 84, stroke: 8, color: color),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  totalHours <= 0
                      ? 'Start marking'
                      : safe
                          ? 'You are safe'
                          : 'Attendance at risk',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: totalHours <= 0 ? Hive.text : color,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  totalHours <= 0
                      ? 'Mark your first class below to start calculating your percentage.'
                      : safe
                          ? '75% is the usual cutoff. Keep marking every class to stay above it.'
                          : 'You are below 75%. Attend the next few classes to recover.',
                  style: const TextStyle(color: Hive.muted, fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.info_outline, size: 12, color: Hive.muted),
                    const SizedBox(width: 5),
                    Text(
                      '${fmtHours(totalHours)} of classes logged',
                      style: const TextStyle(color: Hive.muted, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({
    required this.subject,
    required this.entries,
    required this.scheduledHours,
    required this.summary,
    required this.todayStatus,
    required this.onMark,
  });

  final String subject;
  final List<TimetableEntry> entries;
  final double scheduledHours;
  final AttendanceSummary summary;
  final String? todayStatus;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    final color = summary.total <= 0
        ? Hive.muted
        : summary.percent >= 75
            ? Hive.mint
            : summary.percent >= 65
                ? Hive.orange
                : Hive.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Hive.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ProgressRing(percent: summary.total <= 0 ? 0 : summary.percent, size: 46, stroke: 5, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subject,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      summary.total <= 0
                          ? 'Not marked yet · ${fmtHours(scheduledHours)} scheduled'
                          : '${fmtHours(summary.present)} of ${fmtHours(summary.total)} hrs attended'
                              '${summary.percent < 75 && summary.total > 0 ? ' · attend ${fmtHours(summary.neededTo75.toDouble())} more' : ''}',
                      style: const TextStyle(color: Hive.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (summary.total > 0 && summary.percent >= 75)
                Pill(label: '${summary.percent}%', color: Hive.mint),
            ],
          ),
          const SizedBox(height: 8),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 12, color: Hive.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${fmtTimeRange(entry.startMin, entry.endMin)}'
                      '${entry.room.isEmpty ? '' : ' · ${entry.room}'}',
                      style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                    ),
                  ),
                  Text(
                    fmtHours(entry.hours),
                    style: const TextStyle(
                      color: Hive.primary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MarkButton(
                  label: 'Present · ${fmtHours(scheduledHours)}',
                  icon: Icons.check_rounded,
                  active: todayStatus == 'present',
                  color: Hive.mint,
                  onTap: () => onMark('present'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MarkButton(
                  label: 'Absent · ${fmtHours(scheduledHours)}',
                  icon: Icons.close_rounded,
                  active: todayStatus == 'absent',
                  color: Hive.danger,
                  onTap: () => onMark('absent'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MarkButton(
                  label: 'Cancelled',
                  icon: Icons.remove_rounded,
                  active: todayStatus == 'cancelled',
                  color: Hive.muted,
                  onTap: () => onMark('cancelled'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: active ? color : Hive.line),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: active ? color : Hive.muted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? color : Hive.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.record});

  final AttendanceRecord record;

  @override
  Widget build(BuildContext context) {
    final present = record.status == 'present';
    final color = present
        ? Hive.mint
        : record.status == 'absent'
            ? Hive.danger
            : Hive.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              record.subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Text(
            DateFormat('d MMM').format(record.date),
            style: const TextStyle(color: Hive.muted, fontSize: 11),
          ),
          const SizedBox(width: 8),
          Text(
            fmtHours(record.hours),
            style: const TextStyle(color: Hive.muted, fontSize: 11),
          ),
          const SizedBox(width: 8),
          Text(
            record.status,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
