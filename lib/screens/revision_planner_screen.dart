import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

class RevisionPlannerScreen extends StatefulWidget {
  const RevisionPlannerScreen({super.key, required this.exam});

  final Exam exam;

  @override
  State<RevisionPlannerScreen> createState() => _RevisionPlannerScreenState();
}

class _RevisionPlannerScreenState extends State<RevisionPlannerScreen> {
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final topics = state.topicsFor(widget.exam.id);
    final pending = topics.where((t) => !t.done).length;
    final daysLeft = widget.exam.date
        .difference(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day))
        .inDays;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text('Revise ${widget.exam.subject}')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: kPage.copyWith(bottom: 32),
          children: [
            HiveCard(
              color: Hive.orange.withValues(alpha: 0.07),
              borderColor: Hive.orange.withValues(alpha: 0.28),
              child: Row(
                children: [
                  const Icon(Icons.event_note_outlined, color: Hive.orange, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.exam.subject} · ${prettyDate(widget.exam.date)}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          daysLeft <= 0
                              ? 'The exam is today or in the past.'
                              : '$daysLeft day${daysLeft == 1 ? '' : 's'} left · $pending topic${pending == 1 ? '' : 's'} to schedule',
                          style: const TextStyle(color: Hive.muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SectionLabel(
              'Syllabus checklist',
              trailing: TextButton.icon(
                onPressed: topics.length >= 40 ? null : () => _addTopics(context),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add topics', style: TextStyle(fontSize: 11.5)),
              ),
            ),
            if (topics.isEmpty)
              const EmptyState(
                icon: Icons.checklist_rounded,
                title: 'No topics yet',
                message:
                    'Paste your syllabus (one topic per line) and Padhora spreads the unfinished topics across free study windows before the exam.',
                action: SizedBox(),
              )
            else
              HiveCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    for (final topic in topics)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: topic.done,
                        activeColor: Hive.mint,
                        title: Text(
                          topic.title,
                          style: TextStyle(
                            fontSize: 12.5,
                            decoration: topic.done ? TextDecoration.lineThrough : null,
                            color: topic.done ? Hive.muted : Hive.text,
                          ),
                        ),
                        subtitle: topic.scheduledEntryId != null
                            ? const Text('Scheduled in your timetable',
                                style: TextStyle(color: Hive.muted, fontSize: 9.5))
                            : null,
                        onChanged: (_) => state.toggleExamTopic(topic),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: pending == 0 || _working ? null : _generate,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(pending == 0
                  ? 'All topics are done'
                  : 'Plan $pending topic${pending == 1 ? '' : 's'} in free slots'),
            ),
            const SizedBox(height: 10),
            const Text(
              'Creates personal study blocks (45 min each, up to 2 a day) in the free time before the exam. '
              'Their alarms are scheduled automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addTopics(BuildContext context) async {
    final state = HiveScope.of(context);
    final controller = TextEditingController();
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Add syllabus topics'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'One topic per line\nNormalisation\nTransactions\nIndexing',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add')),
        ],
      ),
    );
    if (added != true) return;
    final topics = controller.text
        .split('\n')
        .map((t) => t.replaceFirst(RegExp(r'^[-*\d.\s]+'), '').trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (topics.isEmpty) return;
    try {
      await state.addExamTopics(widget.exam.id, topics);
      if (context.mounted) showToast(context, '${topics.length} topics added');
    } catch (_) {
      if (context.mounted) showToast(context, 'Could not save topics. Re-run the schema?', isError: true);
    }
  }

  Future<void> _generate() async {
    final state = HiveScope.of(context);
    setState(() => _working = true);
    try {
      final count = await state.generateRevisionPlan(widget.exam);
      if (!mounted) return;
      showToast(
        context,
        count == 0
            ? 'No free study windows before the exam. Free up a day first.'
            : '$count revision slot${count == 1 ? '' : 's'} added with alarms',
        isError: count == 0,
      );
    } catch (_) {
      if (!mounted) return;
      showToast(context, 'Could not create the plan. Try again.', isError: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}
