import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/subpage.dart';

class AssignmentsScreen extends StatelessWidget {
  const AssignmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final pending = state.pendingAssignments;
    final done = state.visibleAssignments.where((a) => a.submitted).toList()
      ..sort((a, b) => b.dueAt.compareTo(a.dueAt));
    final canAdd = state.me?.sectionId != null;

    return SubPage(
      title: 'Assignments',
      subtitle: '${pending.length} pending · ${state.groupScopeLabel}',
      actions: [
        if (canAdd)
          IconButton(
            onPressed: () => showHiveSheet(context, const AddAssignmentSheet()),
            icon: const Icon(Icons.add_circle_outline, color: Hive.primary),
          ),
      ],
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const GroupFilterBar(),
          if (pending.isEmpty)
            EmptyState(
              icon: Icons.assignment_turned_in_outlined,
              title: 'Nothing pending',
              message: canAdd
                  ? 'You are on top of it. Add an assignment yourself with +, or wait for the ones your group posts — reminders are automatic.'
                  : 'Join a group to see its assignments and reminders.',
            )
          else ...[
            const SectionLabel('Pending'),
            ...pending.map((a) => _AssignmentCard(assignment: a)),
          ],
          if (done.isNotEmpty) ...[
            const SizedBox(height: 18),
            SectionLabel('Submitted'),
            ...done.map((a) => _SubmittedRow(assignment: a)),
          ],
        ],
      ),
    );
  }
}

class _AssignmentCard extends StatefulWidget {
  const _AssignmentCard({required this.assignment});

  final Assignment assignment;

  @override
  State<_AssignmentCard> createState() => _AssignmentCardState();
}

class _AssignmentCardState extends State<_AssignmentCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final a = widget.assignment;
    final color = a.isOverdue
        ? Hive.danger
        : a.isUrgent
            ? Hive.orange
            : Hive.blue;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: a.isUrgent || a.isOverdue ? color.withValues(alpha: 0.45) : Hive.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Pill(label: a.subject, color: Hive.subjectColor(a.subject), filled: false),
              const Spacer(),
              Pill(label: humanIn(a.remaining), color: color, icon: Icons.timer_outlined),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            a.title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
          if (a.details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              a.details,
              style: const TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.5),
            ),
          ],
          if (state.groupNameFor(a.sectionId) != null) ...[
            const SizedBox(height: 6),
            Text(
              state.groupNameFor(a.sectionId)!,
              style: const TextStyle(color: Hive.primary, fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.event_outlined, size: 13, color: Hive.muted),
              const SizedBox(width: 5),
              Text(
                'Due ${DateFormat('EEE d MMM').format(a.dueAt)} · ${DateFormat('h:mm a').format(a.dueAt)}',
                style: const TextStyle(color: Hive.muted, fontSize: 11.5),
              ),
              const Spacer(),
              const Icon(Icons.alarm_add, size: 13, color: Hive.muted),
              const SizedBox(width: 4),
              const Text(
                '24h · 12h · 6h',
                style: TextStyle(color: Hive.muted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await state.submitAssignment(a);
                            if (!context.mounted) return;
                            showToast(context, 'Submitted · +25 points');
                          } catch (e) {
                            if (!context.mounted) return;
                            showToast(context, 'Could not submit. Try again.', isError: true);
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    backgroundColor: Hive.primary,
                    side: BorderSide.none,
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child:
                              CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text(
                          'Mark as submitted',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SubmittedRow extends StatelessWidget {
  const _SubmittedRow({required this.assignment});

  final Assignment assignment;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final groupName = state.groupNameFor(assignment.sectionId);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Hive.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle, color: Hive.mint, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assignment.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Hive.muted,
                  ),
                ),
                Text(
                  '${assignment.subject} · ${assignment.isOverdue ? 'late' : 'on time'}'
                  '${groupName == null ? '' : ' · $groupName'}',
                  style: const TextStyle(fontSize: 10.5, color: Hive.muted),
                ),
              ],
            ),
          ),
          const Text('+25', style: TextStyle(color: Hive.mint, fontSize: 12)),
        ],
      ),
    );
  }
}

class AddAssignmentSheet extends StatefulWidget {
  const AddAssignmentSheet({super.key});

  @override
  State<AddAssignmentSheet> createState() => _AddAssignmentSheetState();
}

class _AddAssignmentSheetState extends State<AddAssignmentSheet> {
  final _subject = TextEditingController();
  final _title = TextEditingController();
  final _details = TextEditingController();
  DateTime _due = DateTime.now().add(const Duration(days: 2));
  int _dueMin = 23 * 60;
  bool _saving = false;
  int? _targetSectionId;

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
    _details.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_subject.text.trim().isEmpty || _title.text.trim().isEmpty) {
      showToast(context, 'Subject and title are required.', isError: true);
      return;
    }
    final state = HiveScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await state.addAssignment(
        subject: _subject.text,
        title: _title.text,
        details: _details.text,
        dueAt: DateTime(_due.year, _due.month, _due.day, _dueMin ~/ 60, _dueMin % 60),
        sectionId: _targetSectionId,
      );
      if (!mounted) return;
      showToast(context, 'Assignment added for your group');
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
              const Expanded(
                child: Text(
                  'New assignment',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Hive.muted),
              ),
            ],
          ),
          const Text(
            'Everyone in your group sees it and gets a reminder 24 hours, 12 hours and '
            '6 hours before the deadline.',
            style: TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _subject,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Subject'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            decoration: const InputDecoration(hintText: 'Title (e.g. Lab record — unit 3)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _details,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Details (optional)',
              alignLabelWithHint: true,
            ),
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
          const SectionLabel('Deadline'),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _due,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 200)),
                      builder: (context, child) => Theme(
                        data: Theme.of(context).copyWith(
                          datePickerTheme:
                              const DatePickerThemeData(backgroundColor: Hive.surfaceHi),
                        ),
                        child: child!,
                      ),
                    );
                    if (picked != null) setState(() => _due = picked);
                  },
                  child: _Box(
                    label: 'Date',
                    value: DateFormat('d MMM yyyy').format(_due),
                    icon: Icons.calendar_today_outlined,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: _dueMin ~/ 60, minute: _dueMin % 60),
                    );
                    if (picked != null) {
                      setState(() => _dueMin = picked.hour * 60 + picked.minute);
                    }
                  },
                  child: _Box(
                    label: 'By',
                    value: fmtMinutes(_dueMin),
                    icon: Icons.schedule,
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
                : const Text('Add assignment'),
          ),
        ],
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Hive.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Hive.muted, fontSize: 10.5)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              Icon(icon, size: 15, color: Hive.muted),
            ],
          ),
        ],
      ),
    );
  }
}
