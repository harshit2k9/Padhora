import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/subpage.dart';

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final summary = state.attendanceSummary;
    final subjects = <String>{
      ...state.entries.map((e) => e.subject),
      ...state.attendance.map((a) => a.subject),
      ...state.exams.map((e) => e.subject),
    }.toList()
      ..sort();
    final overall = state.overallAttendancePercent;
    final today = DateTime.now();
    final todayRecords = state.attendance.where((r) => dayKey(r.date) == dayKey(today)).toList();

    return SubPage(
      title: 'Attendance',
      subtitle: '${state.attendance.length} classes marked',
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _OverallCard(percent: overall, total: state.attendance.length),
          const SizedBox(height: 18),
          SectionLabel('Mark today · ${DateFormat('EEE d MMM').format(today)}'),
          if (subjects.isEmpty)
            const EmptyState(
              icon: Icons.fact_check_outlined,
              title: 'No subjects yet',
              message: 'Add slots to your timetable and your subjects will appear here.',
            )
          else
            ...subjects.map((subject) {
              final subjectSummary = summary.firstWhere(
                (s) => s.subject == subject,
                orElse: () => AttendanceSummary(subject, 0, 0),
              );
              final marked = todayRecords.where((r) => r.subject == subject).toList();
              return _SubjectRow(
                subject: subject,
                summary: subjectSummary,
                todayStatus: marked.isEmpty ? null : marked.first.status,
                onMark: (status) => _mark(context, subject, today, status),
              );
            }),
          if (state.attendance.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionLabel('Recent log'),
            ...state.attendance.take(12).map((r) => _LogRow(record: r)),
          ],
        ],
      ),
    );
  }

  Future<void> _mark(BuildContext context, String subject, DateTime date, String status) async {
    final state = HiveScope.of(context);
    try {
      await state.markAttendance(subject: subject, date: date, status: status);
      if (!context.mounted) return;
      showToast(
        context,
        status == 'present' ? 'Marked present · +5 points' : 'Marked absent',
      );
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not save attendance.', isError: true);
    }
  }
}

class _OverallCard extends StatelessWidget {
  const _OverallCard({required this.percent, required this.total});

  final int percent;
  final int total;

  @override
  Widget build(BuildContext context) {
    final safe = percent >= 75;
    final color = total == 0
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
          ProgressRing(percent: total == 0 ? 0 : percent, size: 84, stroke: 8, color: color),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  total == 0
                      ? 'Start marking'
                      : safe
                          ? 'You are safe'
                          : 'Attendance at risk',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: total == 0 ? Hive.text : color,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  total == 0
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
                      '$total classes marked',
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
    required this.summary,
    required this.todayStatus,
    required this.onMark,
  });

  final String subject;
  final AttendanceSummary summary;
  final String? todayStatus;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    final color = summary.total == 0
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
              ProgressRing(percent: summary.total == 0 ? 0 : summary.percent, size: 46, stroke: 5, color: color),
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
                      summary.total == 0
                          ? 'Not marked yet'
                          : '${summary.present}/${summary.total} attended'
                              '${summary.percent < 75 && summary.total > 0 ? ' · attend ${summary.neededTo75} more' : ''}',
                      style: TextStyle(color: color == Hive.muted ? Hive.muted : Hive.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (summary.total > 0 && summary.percent >= 75)
                Pill(label: 'safe', color: Hive.mint),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MarkButton(
                  label: 'Present',
                  icon: Icons.check_rounded,
                  active: todayStatus == 'present',
                  color: Hive.mint,
                  onTap: () => onMark('present'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MarkButton(
                  label: 'Absent',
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
        padding: const EdgeInsets.symmetric(vertical: 9),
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
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? color : Hive.muted,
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
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Text(
            DateFormat('d MMM').format(record.date),
            style: const TextStyle(color: Hive.muted, fontSize: 11),
          ),
          const SizedBox(width: 10),
          Text(
            record.status,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
