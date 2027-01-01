import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import 'add_entry_sheet.dart';
import 'attendance_screen.dart';
import 'exams_screen.dart';
import 'focus_timer_screen.dart';
import 'notifications_screen.dart';
import 'search_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());

    final entries = state.todayEntries;
    final next = state.nextEntry;
    final me = state.me!;
    final pending = state.pendingAssignments;
    final nextExam = state.nextExam;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: state.refresh,
          color: Hive.primary,
          backgroundColor: Hive.surface,
          child: ListView(
            padding: kPage,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Hive.mint.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Hive.mint.withValues(alpha: 0.3)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.menu_book_rounded, size: 11, color: Hive.mint),
                                  SizedBox(width: 4),
                                  Text(
                                    'STUDY DESK',
                                    style: TextStyle(
                                      color: Hive.mint,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                state.greeting,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Hive.muted, fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          me.name.split(' ').first,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${weekdayFull[DateTime.now().weekday - 1]} · ${entries.length} slot${entries.length == 1 ? '' : 's'} planned',
                          style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  _IconButton(
                    icon: Icons.search_rounded,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SearchScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _IconButton(
                    icon: Icons.notifications_none_rounded,
                    badge: state.unread,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Avatar(name: me.name, color: colorFromHex(me.color), size: 40),
                ],
              ),
              const SizedBox(height: 20),
              const GroupFilterBar(),
              _PointsCard(state: state),
              const SizedBox(height: 14),
              _NextUpCard(entry: next),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      icon: Icons.task_alt_rounded,
                      color: Hive.mint,
                      value: '${state.todayDoneCount}/${entries.length}',
                      label: 'done today',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MiniStat(
                      icon: Icons.fact_check_outlined,
                      color: Hive.blue,
                      value: state.attendance.isEmpty
                          ? '—'
                          : '${state.overallAttendancePercent}%',
                      label: 'attendance',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AttendanceScreen()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MiniStat(
                      icon: Icons.event_note_outlined,
                      color: Hive.orange,
                      value: nextExam == null
                          ? '—'
                          : '${nextExam.startsAt.difference(DateTime.now()).inDays}d',
                      label: 'next exam',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ExamsScreen()),
                      ),
                    ),
                  ),
                ],
              ),
              if (state.pendingAttendanceToday.isNotEmpty) ...[
                const SizedBox(height: 16),
                _PendingAttendance(state: state),
              ],
              if (state.lowAttendanceSubjects.isNotEmpty) ...[
                const SizedBox(height: 12),
                _AttendanceWarning(subjects: state.lowAttendanceSubjects),
              ],
              const SizedBox(height: 26),
              SectionLabel(
                'Today · ${weekdayFull[DateTime.now().weekday - 1]}',
                trailing: Text(
                  '${entries.length} slot${entries.length == 1 ? '' : 's'}',
                  style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                ),
              ),
              if (entries.isEmpty)
                const EmptyState(
                  icon: Icons.event_available_outlined,
                  title: 'A free day',
                  message:
                      'Nothing on your timetable today. Add a study block from the Schedule tab and the alarm sets itself.',
                )
              else
                ...entries.map((entry) {
                  final now = DateTime.now();
                  final nowMin = now.hour * 60 + now.minute;
                  return EntryTile(
                    entry: entry,
                    done: state.isCompleted(entry),
                    busy: state.busy,
                    isNow: entry.startMin <= nowMin && entry.endMin > nowMin,
                    onToggle: () => _toggle(context, state, entry),
                    onFocus: () => _startFocus(context, entry),
                    onEdit: entry.ownerId == me.id ||
                            (entry.isShared && state.isAdminOf(entry.sectionId))
                        ? () => _edit(context, entry)
                        : null,
                    onDelete: entry.ownerId == me.id ||
                            (entry.isShared && state.isAdminOf(entry.sectionId))
                        ? () => _delete(context, state, entry)
                        : null,
                  );
                }),
              if (pending.isNotEmpty) ...[
                const SizedBox(height: 16),
                SectionLabel('Due soon'),
                ...pending.take(2).map(
                      (a) => _AssignmentRow(
                        assignment: a,
                        onSubmit: () => _submit(context, state, a),
                      ),
                    ),
              ],
              if (nextExam != null) ...[
                const SizedBox(height: 16),
                SectionLabel('Next exam'),
                _ExamRow(exam: nextExam),
              ],
              const SizedBox(height: 20),
              Center(
                child: Text(
                  state.alarmsScheduled == 0
                      ? 'No alarms scheduled yet'
                      : '${state.alarmsScheduled} alarms armed for the next 3 weeks',
                  style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggle(BuildContext context, dynamic state, TimetableEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final completed = await state.toggleComplete(entry, DateTime.now()) as bool;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              completed
                  ? '✅ Nice! +${entry.isStudy ? 10 : 8} points'
                  : 'Marked as not done',
            ),
          ),
        );
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not update. Try again.')));
    }
  }

  Future<void> _startFocus(BuildContext context, TimetableEntry entry) async {
    final points = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => FocusTimerScreen(entry: entry)),
    );
    if (!context.mounted || points == null) return;
    if (points > 0) {
      showToast(context, 'Focus saved · +$points points');
    } else {
      showToast(context, 'Session saved. Your daily focus reward is maxed out.');
    }
  }

  Future<void> _edit(BuildContext context, TimetableEntry entry) async {
    await showHiveSheet(
      context,
      AddEntrySheet(
        initialDate: DateTime.now(),
        entry: entry,
        occurrenceDate: DateTime.now(),
      ),
    );
  }

  Future<void> _delete(BuildContext context, dynamic state, TimetableEntry entry) async {
    final series = entry.isStudy || entry.isRepeating;
    final today = DateTime.now();
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(entry.isStudy ? 'Remove study block?' : 'Remove class?'),
        content: Text(
          '${entry.subject} · ${fmtMinutes(entry.startMin)}'
          '${entry.topic.isEmpty ? '' : ' · ${entry.topic}'}\n\n'
          '${series ? (entry.isStudy ? 'Remove it only today or stop the daily block completely?' : 'Remove it only today or the whole weekly series?') : 'Remove this one-off slot?'}',
          style: const TextStyle(height: 1.5, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'cancel'),
            child: const Text('Keep'),
          ),
          if (series)
            TextButton(
              onPressed: () => Navigator.pop(context, 'day'),
              child: const Text('Today only'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'all'),
            child: Text(
              series ? 'All days' : 'Remove',
              style: const TextStyle(color: Hive.danger),
            ),
          ),
        ],
      ),
    );
    if (choice == null || choice == 'cancel') return;
    if (choice == 'day') {
      await state.deleteEntryOccurrence(entry, today);
    } else {
      await state.deleteEntry(entry.id);
    }
    if (context.mounted) {
      showToast(context, choice == 'day' ? 'Removed for today only' : 'Slot removed');
    }
  }

  Future<void> _submit(BuildContext context, dynamic state, Assignment assignment) async {
    try {
      await state.submitAssignment(assignment);
      if (!context.mounted) return;
      showToast(context, 'Marked as submitted · +25 points');
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not submit. Try again.', isError: true);
    }
  }
}

class _PendingAttendance extends StatelessWidget {
  const _PendingAttendance({required this.state});

  final dynamic state;

  @override
  Widget build(BuildContext context) {
    return HiveCard(
      color: Hive.blue.withValues(alpha: 0.08),
      borderColor: Hive.blue.withValues(alpha: 0.32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.fact_check_outlined, size: 18, color: Hive.blue),
              SizedBox(width: 8),
              Text('Confirm today\'s classes',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'These class slots have finished. One tap keeps your attendance honest.',
            style: TextStyle(color: Hive.muted, fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 12),
          for (final record in state.pendingAttendanceToday)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      record.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  _ConfirmButton(
                    label: 'Present',
                    color: Hive.mint,
                    onTap: () => state.confirmAttendance(
                      subject: record.subject,
                      date: DateTime.now(),
                      status: 'present',
                      hours: record.hours,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _ConfirmButton(
                    label: 'Absent',
                    color: Hive.danger,
                    onTap: () => state.confirmAttendance(
                      subject: record.subject,
                      date: DateTime.now(),
                      status: 'absent',
                      hours: record.hours,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ConfirmButton extends StatelessWidget {
  const _ConfirmButton({required this.label, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
        ),
      ),
    );
  }
}

class _AttendanceWarning extends StatelessWidget {
  const _AttendanceWarning({required this.subjects});

  final List<AttendanceSummary> subjects;

  @override
  Widget build(BuildContext context) {
    final names = subjects.map((s) => '${s.subject} ${s.percent}%').join(' · ');
    return HiveCard(
      color: Hive.orange.withValues(alpha: 0.08),
      borderColor: Hive.orange.withValues(alpha: 0.32),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 18, color: Hive.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Attendance below 75%',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(names,
                    style: const TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PointsCard extends StatelessWidget {
  const _PointsCard({required this.state});

  final dynamic state;

  @override
  Widget build(BuildContext context) {
    final points = state.points as int;
    final rank = state.myRank as int?;
    final streak = state.streak as int;
    final level = (points ~/ 500) + 1;
    final progress = (points % 500) / 500;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3F7EF2), Color(0xFF1B3C7F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Hive.blue.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Hive.primary.withValues(alpha: 0.32),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Colors.white70, size: 17),
              const SizedBox(width: 6),
              Text(
                'STUDY LEVEL $level',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              if (streak > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.local_fire_department,
                          size: 13, color: Color(0xFFFFC773)),
                      const SizedBox(width: 4),
                      Text(
                        '$streak day${streak == 1 ? '' : 's'}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$points',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('points', style: TextStyle(color: Colors.white70, fontSize: 13)),
              ),
              const Spacer(),
              if (rank != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '#$rank',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text('your rank',
                          style: TextStyle(color: Colors.white70, fontSize: 10.5)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF7FF0D4)),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${500 - (points % 500)} points to level ${level + 1}',
            style: const TextStyle(color: Colors.white70, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _NextUpCard extends StatelessWidget {
  const _NextUpCard({required this.entry});

  final TimetableEntry? entry;

  @override
  Widget build(BuildContext context) {
    if (entry == null) {
      return HiveCard(
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: Hive.mint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.done_all_rounded, color: Hive.mint, size: 20),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('All caught up for today',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  SizedBox(height: 3),
                  Text('Alarms are set for the rest of the week.',
                      style: TextStyle(color: Hive.muted, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final e = entry!;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day, e.startMin ~/ 60, e.startMin % 60);
    final diff = start.difference(now);
    final color = Hive.subjectColor(e.subject);
    final started = diff.isNegative;

    return HiveCard(
      borderColor: color.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                started ? 'HAPPENING NOW' : 'NEXT UP',
                style: TextStyle(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Text(
                started
                    ? 'until ${fmtMinutes(e.endMin)}'
                    : diff.inMinutes < 60
                        ? 'in ${diff.inMinutes} min'
                        : 'in ${diff.inHours}h ${diff.inMinutes % 60}m',
                style: const TextStyle(color: Hive.muted, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            e.subject,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
          ),
          if (e.topic.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(e.topic, style: const TextStyle(color: Hive.muted, fontSize: 13)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.schedule, size: 13, color: Hive.muted),
              const SizedBox(width: 5),
              Text(
                fmtTimeRange(e.startMin, e.endMin),
                style: const TextStyle(color: Hive.muted, fontSize: 12),
              ),
              if (e.room.isNotEmpty) ...[
                const SizedBox(width: 12),
                const Icon(Icons.place_outlined, size: 13, color: Hive.muted),
                const SizedBox(width: 5),
                Text(e.room, style: const TextStyle(color: Hive.muted, fontSize: 12)),
              ],
              const Spacer(),
              const Icon(Icons.alarm, size: 13, color: Hive.muted),
              const SizedBox(width: 4),
              Text(
                e.isStudy
                    ? fmtMinutes(e.startMin)
                    : fmtMinutes((e.startMin - 30).clamp(0, 1439)),
                style: const TextStyle(color: Hive.muted, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return HiveCard(
      padding: const EdgeInsets.all(13),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Hive.muted, fontSize: 10.5)),
        ],
      ),
    );
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({required this.assignment, required this.onSubmit});

  final Assignment assignment;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final color = assignment.isOverdue
        ? Hive.danger
        : assignment.isUrgent
            ? Hive.orange
            : Hive.blue;
    return HiveCard(
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.assignment_outlined, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assignment.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '${assignment.subject} · ${humanIn(assignment.remaining)}',
                  style: TextStyle(color: color, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onSubmit,
            style: TextButton.styleFrom(
              backgroundColor: Hive.primarySoft,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Submit', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context) {
    return HiveCard(
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Hive.orange.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.event_note_outlined, color: Hive.orange, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exam.subject,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '${prettyDate(exam.date)} · ${fmtMinutes(exam.startMin)}'
                  '${exam.room.isEmpty ? '' : ' · ${exam.room}'}',
                  style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Pill(
            label: '${exam.startsAt.difference(DateTime.now()).inDays}d',
            color: Hive.orange,
          ),
        ],
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({required this.icon, required this.onTap, this.badge = 0});

  final IconData icon;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Hive.surface,
              shape: BoxShape.circle,
              border: Border.all(color: Hive.line),
            ),
            child: Icon(icon, color: Hive.text, size: 20),
          ),
          if (badge > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(color: Hive.pink, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}
