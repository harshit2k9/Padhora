import 'package:flutter/material.dart';

import '../models.dart';
import '../models_extra.dart';
import '../theme.dart';
import '../widgets/common.dart';

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final isAdmin = state.me?.isAdmin == true;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Semester archive')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: kPage.copyWith(bottom: 32),
          children: [
            HiveCard(
              color: Hive.orange.withValues(alpha: 0.07),
              borderColor: Hive.orange.withValues(alpha: 0.28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Archive & start new semester',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(
                    isAdmin
                        ? 'Saves your timetable, your section\'s shared timetable, exams, assignments and your attendance into a read-only archive, then clears them for the new semester. Section admins archive the shared ones for everyone.'
                        : 'Saves your personal timetable and attendance into a read-only archive, then clears them. Your points and badges are never touched.',
                    style: const TextStyle(color: Hive.muted, fontSize: 11.5, height: 1.55),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: _working ? null : () => _archive(context),
                    icon: const Icon(Icons.inventory_2_outlined, size: 18),
                    label: const Text('Archive & start new semester'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            SectionLabel(
              'Past semesters',
              trailing: Text(
                '${state.archives.length} archive${state.archives.length == 1 ? '' : 's'}',
                style: const TextStyle(color: Hive.muted, fontSize: 10.5),
              ),
            ),
            if (state.archives.isEmpty)
              const EmptyState(
                icon: Icons.history_rounded,
                title: 'No archives yet',
                message:
                    'When a semester ends, archive it here. The timetable and attendance stay available as history.',
              )
            else
              ...state.archives.map((archive) => _ArchiveCard(archive: archive)),
          ],
        ),
      ),
    );
  }

  Future<void> _archive(BuildContext context) async {
    final state = HiveScope.of(context);
    final controller = TextEditingController(
      text: 'Semester ${DateTime.now().year}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Archive this semester?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Active timetable, exams and assignments are cleared after the snapshot is saved. Points and badges stay.',
              style: TextStyle(fontSize: 12.5, height: 1.5, color: Hive.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(hintText: 'Archive name'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive', style: TextStyle(color: Hive.orange)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _working = true);
    final error = await state.archiveSemester(controller.text) as String?;
    if (!mounted) return;
    setState(() => _working = false);
    showToast(context, error ?? 'Semester archived — fresh start ready', isError: error != null);
  }
}

class _ArchiveCard extends StatelessWidget {
  const _ArchiveCard({required this.archive});

  final SemesterArchive archive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: HiveCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    archive.label,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
                Pill(label: prettyDate(archive.createdAt), color: Hive.muted),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Pill(label: '${archive.slotCount} slots', color: Hive.primary),
                Pill(label: '${archive.examCount} exams', color: Hive.orange),
                Pill(label: '${archive.assignmentCount} assignments', color: Hive.blue),
                Pill(label: '${archive.attendanceCount} attendance', color: Hive.mint),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
