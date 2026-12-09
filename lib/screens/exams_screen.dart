import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/subpage.dart';
import 'revision_planner_screen.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  bool _showPast = false;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final now = DateTime.now();
    final upcoming = state.visibleExams
        .where((e) => e.startsAt.add(Duration(minutes: e.durationMin)).isAfter(now))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final past = state.visibleExams
        .where((e) => e.startsAt.add(Duration(minutes: e.durationMin)).isBefore(now))
        .toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    final list = _showPast ? past : upcoming;
    final isAdmin = state.isAdminOf(state.section?.id);
    final canAdd = state.me?.sectionId != null;

    return SubPage(
      title: 'Exam schedule',
      subtitle: state.groupScopeLabel,
      actions: [
        if (canAdd)
          IconButton(
            onPressed: () => showHiveSheet(context, const AddExamSheet()),
            icon: const Icon(Icons.add_circle_outline, color: Hive.primary),
          ),
      ],
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const GroupFilterBar(),
          if (upcoming.isNotEmpty) _NextExamBanner(exam: upcoming.first),
          const SizedBox(height: 14),
          _Tabs(
            showPast: _showPast,
            onChanged: (v) => setState(() => _showPast = v),
            upcomingCount: upcoming.length,
            pastCount: past.length,
          ),
          const SizedBox(height: 16),
          if (list.isEmpty)
            EmptyState(
              icon: Icons.event_note_outlined,
              title: _showPast ? 'No past exams yet' : 'No exams scheduled',
              message: _showPast
                  ? 'Exams you have written will show up here.'
                  : !canAdd
                      ? 'Join a group to see its exam schedule.'
                      : isAdmin
                          ? 'No exams yet. Tap + to publish the schedule for the whole group, '
                              'or add your own from the same button.'
                          : 'No exams yet. Tap + to add one manually for the group.',
            )
          else
            ...list.map(
              (exam) => _ExamCard(
                exam: exam,
                past: _showPast,
                groupName: state.groupNameFor(exam.sectionId),
                canManage: state.canManageExam(exam),
                onEdit: () => showHiveSheet(context, AddExamSheet(exam: exam)),
                onDelete: () => _delete(context, exam),
                onRevise: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => RevisionPlannerScreen(exam: exam)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, Exam exam) async {
    final state = HiveScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Delete exam?'),
        content: Text('${exam.subject} · ${DateFormat('d MMM').format(exam.date)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Hive.danger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await state.deleteExam(exam.id);
      if (!context.mounted) return;
      showToast(context, 'Exam removed');
    }
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.showPast,
    required this.onChanged,
    required this.upcomingCount,
    required this.pastCount,
  });

  final bool showPast;
  final ValueChanged<bool> onChanged;
  final int upcomingCount;
  final int pastCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _tab('Upcoming · $upcomingCount', !showPast, () => onChanged(false)),
        const SizedBox(width: 8),
        _tab('Past · $pastCount', showPast, () => onChanged(true)),
      ],
    );
  }

  Widget _tab(String label, bool active, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? Hive.primary : Hive.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: active ? Hive.primary : Hive.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : Hive.muted,
            ),
          ),
        ),
      );
}

class _NextExamBanner extends StatelessWidget {
  const _NextExamBanner({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final diff = exam.startsAt.difference(DateTime.now());
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3A2A6E), Color(0xFF221B3F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Hive.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Column(
            children: [
              Text(
                '${exam.date.day}',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1),
              ),
              Text(
                DateFormat('MMM').format(exam.date).toUpperCase(),
                style: const TextStyle(
                  color: Hive.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          Container(
            width: 1,
            height: 52,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            color: Hive.line,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'NEXT EXAM',
                  style: TextStyle(
                    color: Hive.muted,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  exam.subject,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  '${fmtMinutes(exam.startMin)} · ${exam.room.isEmpty ? 'Room TBA' : exam.room}',
                  style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Pill(
            label: days > 0 ? '${days}d ${hours}h' : '${diff.inHours}h',
            color: Hive.orange,
            filled: true,
          ),
        ],
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.exam,
    required this.past,
    required this.canManage,
    required this.onEdit,
    required this.onDelete,
    required this.onRevise,
    this.groupName,
  });

  final Exam exam;
  final bool past;
  final bool canManage;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRevise;
  final String? groupName;

  @override
  Widget build(BuildContext context) {
    final color = Hive.subjectColor(exam.subject);
    final diff = exam.startsAt.difference(DateTime.now());
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: past ? 0.1 : 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${exam.date.day}',
                  style: TextStyle(
                    color: past ? Hive.muted : color,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(
                  DateFormat('MMM').format(exam.date),
                  style: TextStyle(
                    color: past ? Hive.muted : color,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exam.subject,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: past ? Hive.muted : Hive.text,
                  ),
                ),
                if (exam.title.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    exam.title,
                    style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                  ),
                ],
                if (groupName != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    groupName!,
                    style: const TextStyle(color: Hive.primary, fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.schedule, size: 12, color: Hive.muted),
                    const SizedBox(width: 4),
                    Text(
                      '${fmtMinutes(exam.startMin)} · ${exam.durationMin} min',
                      style: const TextStyle(color: Hive.muted, fontSize: 11),
                    ),
                    if (exam.room.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      const Icon(Icons.place_outlined, size: 12, color: Hive.muted),
                      const SizedBox(width: 3),
                      Text(
                        exam.room,
                        style: const TextStyle(color: Hive.muted, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (past)
            const Icon(Icons.check_circle_outline, color: Hive.muted, size: 18)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onRevise,
                  tooltip: 'Revision planner',
                  icon: const Icon(Icons.auto_awesome_outlined,
                      size: 17, color: Hive.primary),
                ),
                Pill(
                  label: diff.inDays >= 1
                      ? '${diff.inDays}d'
                      : diff.inHours >= 1
                          ? '${diff.inHours}h'
                          : '${diff.inMinutes}m',
                  color: diff.inDays <= 2 ? Hive.pink : Hive.muted,
                ),
                if (canManage)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: onEdit,
                        padding: const EdgeInsets.only(top: 6),
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.edit_outlined, size: 16, color: Hive.muted),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        onPressed: onDelete,
                        padding: const EdgeInsets.only(top: 6),
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.delete_outline, size: 17, color: Hive.muted),
                      ),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class AddExamSheet extends StatefulWidget {
  const AddExamSheet({super.key, this.exam});

  /// Set to edit an existing exam; empty to add a new one.
  final Exam? exam;

  @override
  State<AddExamSheet> createState() => _AddExamSheetState();
}

class _AddExamSheetState extends State<AddExamSheet> {
  final _subject = TextEditingController();
  final _title = TextEditingController();
  final _room = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 7));
  int _startMin = 9 * 60 + 30;
  int _duration = 90;
  bool _saving = false;
  int? _targetSectionId;

  bool get _editing => widget.exam != null;

  @override
  void initState() {
    super.initState();
    final exam = widget.exam;
    if (exam != null) {
      _subject.text = exam.subject;
      _title.text = exam.title;
      _room.text = exam.room;
      _date = exam.date;
      _startMin = exam.startMin;
      _duration = exam.durationMin;
      _targetSectionId = exam.sectionId;
    }
  }

  // The inherited AppState cannot be read in initState, so the default group
  // is picked once the widget is attached to the tree.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _targetSectionId ??= HiveScope.of(context).me?.sectionId;
  }

  @override
  void dispose() {
    _subject.dispose();
    _title.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_subject.text.trim().isEmpty) {
      showToast(context, 'Enter the exam subject.', isError: true);
      return;
    }
    final state = HiveScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      if (_editing) {
        await state.updateExam(
          id: widget.exam!.id,
          subject: _subject.text,
          title: _title.text,
          date: _date,
          startMin: _startMin,
          durationMin: _duration,
          room: _room.text,
          sectionId: _targetSectionId,
        );
      } else {
        await state.addExam(
          subject: _subject.text,
          title: _title.text,
          date: _date,
          startMin: _startMin,
          durationMin: _duration,
          room: _room.text,
          sectionId: _targetSectionId,
        );
      }
      if (!mounted) return;
      showToast(
        context,
        _editing ? 'Exam updated for your group' : 'Exam added for your group',
      );
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Could not save: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _editing ? 'Edit exam' : 'Schedule an exam',
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Hive.muted),
              ),
            ],
          ),
          Text(
            _editing
                ? 'Changes reach everyone in your group. Reminders move to the new date and time.'
                : 'Visible to every member of your group, with reminders 20 hours and 2 hours '
                    'before. Anyone in the group can add an exam, and edit the ones they added.',
            style: const TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _subject,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Subject (e.g. Data Structures)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            decoration: const InputDecoration(hintText: 'Exam name (e.g. Mid-semester)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _room,
            decoration: const InputDecoration(hintText: 'Room / hall'),
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final state = HiveScope.of(context);
              final groups = state.myGroups.isNotEmpty
                  ? state.myGroups
                  : (state.section == null ? const <Section>[] : [state.section!]);
              if (groups.length <= 1) return const SizedBox.shrink();
              return DropdownButtonFormField<int>(
                value: _targetSectionId,
                decoration: const InputDecoration(labelText: 'Target group'),
                items: groups
                    .map((g) => DropdownMenuItem<int>(
                          value: g.id,
                          child: Text(g.name),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _targetSectionId = v),
              );
            },
          ),
          const SizedBox(height: 18),
          const SectionLabel('Date'),
          GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 400)),
                builder: (context, child) => Theme(
                  data: Theme.of(context).copyWith(
                    datePickerTheme: const DatePickerThemeData(
                      backgroundColor: Hive.surfaceHi,
                    ),
                  ),
                  child: child!,
                ),
              );
              if (picked != null) setState(() => _date = picked);
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Hive.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Hive.line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today_outlined, size: 17, color: Hive.muted),
                  const SizedBox(width: 12),
                  Text(DateFormat('EEE, d MMM yyyy').format(_date)),
                  const Spacer(),
                  const Icon(Icons.expand_more, color: Hive.muted, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: _startMin ~/ 60, minute: _startMin % 60),
                    );
                    if (picked != null) {
                      setState(() => _startMin = picked.hour * 60 + picked.minute);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: Hive.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Hive.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Start time',
                            style: TextStyle(color: Hive.muted, fontSize: 10.5)),
                        const SizedBox(height: 4),
                        Text(
                          fmtMinutes(_startMin),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: Hive.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Hive.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Duration',
                          style: TextStyle(color: Hive.muted, fontSize: 10.5)),
                      const SizedBox(height: 4),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: _duration,
                          isDense: true,
                          dropdownColor: Hive.surfaceHi,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: Hive.text,
                          ),
                          items: ({60, 90, 120, 180, _duration}.toList()..sort())
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m,
                                  child: Text('$m min'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _duration = v ?? 90),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : Text(_editing ? 'Save changes' : 'Publish exam'),
          ),
        ],
      ),
    );
  }
}
