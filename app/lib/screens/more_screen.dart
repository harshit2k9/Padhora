import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/alarms.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'assignments_screen.dart';
import 'attendance_screen.dart';
import 'exams_screen.dart';
import 'notifications_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());
    final me = state.me!;
    final sectionName = state.section?.name ?? 'No section';
    final rank = state.myRank;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: kPage,
          children: [
            const Text(
              'You',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6),
            ),
            const SizedBox(height: 16),
            HiveCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Row(
                    children: [
                      Avatar(name: me.name, color: colorFromHex(me.color), size: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    me.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (me.isAdmin) ...[
                                  const SizedBox(width: 6),
                                  const Pill(label: 'ADMIN', color: Hive.orange, filled: true),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              me.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(Icons.school_outlined, size: 12, color: Hive.muted),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    sectionName,
                                    style: const TextStyle(
                                      color: Hive.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: _Stat(value: '${me.points}', label: 'points')),
                      Container(width: 1, height: 28, color: Hive.line),
                      Expanded(
                        child: _Stat(value: rank == null ? '—' : '#$rank', label: 'rank'),
                      ),
                      Container(width: 1, height: 28, color: Hive.line),
                      Expanded(child: _Stat(value: '${state.streak}d', label: 'streak')),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _ReferralCard(code: me.referralCode),
            const SizedBox(height: 22),
            const SectionLabel('Study'),
            _MenuTile(
              icon: Icons.event_note_outlined,
              color: Hive.orange,
              title: 'Exam schedule',
              subtitle: state.upcomingExams.isEmpty
                  ? 'No exams scheduled'
                  : 'Next: ${state.upcomingExams.first.subject} · ${prettyDate(state.upcomingExams.first.date)}',
              onTap: () => _push(context, const ExamsScreen()),
            ),
            _MenuTile(
              icon: Icons.assignment_outlined,
              color: Hive.blue,
              title: 'Assignments',
              subtitle: state.pendingAssignments.isEmpty
                  ? 'Nothing pending'
                  : '${state.pendingAssignments.length} pending with 24h/12h/6h reminders',
              onTap: () => _push(context, const AssignmentsScreen()),
            ),
            _MenuTile(
              icon: Icons.fact_check_outlined,
              color: Hive.mint,
              title: 'Attendance',
              subtitle: state.attendance.isEmpty
                  ? 'Start marking your classes'
                  : '${state.overallAttendancePercent}% overall · 75% required',
              onTap: () => _push(context, const AttendanceScreen()),
            ),
            _MenuTile(
              icon: Icons.notifications_outlined,
              color: Hive.pink,
              title: 'Notifications',
              subtitle: state.unread == 0 ? 'All caught up' : '${state.unread} unread',
              badge: state.unread,
              onTap: () => _push(context, const NotificationsScreen()),
            ),
            const SizedBox(height: 18),
            const SectionLabel('Settings'),
            _MenuTile(
              icon: Icons.alarm_on_outlined,
              color: Hive.primary,
              title: 'Alarms & permissions',
              subtitle: '${state.alarmsScheduled} alarms armed · tap to test',
              onTap: () => _alarms(context, state),
            ),
            _MenuTile(
              icon: Icons.edit_outlined,
              color: Hive.muted,
              title: 'Edit display name',
              onTap: () => _editName(context, state),
            ),
            _MenuTile(
              icon: Icons.groups_outlined,
              color: Hive.blue,
              title: 'Change section',
              subtitle: sectionName,
              onTap: () => _changeSection(context, state),
            ),
            _MenuTile(
              icon: Icons.info_outline,
              color: Hive.muted,
              title: 'About StudyHive',
              subtitle: 'Version 1.0.0',
              onTap: () => _about(context),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => _signOut(context, state),
              icon: const Icon(Icons.logout, size: 17, color: Hive.danger),
              label: const Text('Sign out', style: TextStyle(color: Hive.danger)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Hive.danger.withValues(alpha: 0.4)),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _alarms(BuildContext context, dynamic state) async {
    await AlarmService.instance.requestPermissions();
    if (!context.mounted) return;
    final count = await AlarmService.instance.scheduleAll(
      entries: state.entries as List<TimetableEntry>,
      assignments: state.assignments as List<Assignment>,
      exams: state.exams as List<Exam>,
    );
    await AlarmService.instance.showTest();
    if (!context.mounted) return;
    showToast(context, '$count alarms scheduled. Test notification sent.');
  }

  Future<void> _editName(BuildContext context, dynamic state) async {
    final controller = TextEditingController(text: state.me!.name as String);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Display name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Your name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await state.updateName(name);
    if (!context.mounted) return;
    showToast(context, 'Name updated');
  }

  Future<void> _changeSection(BuildContext context, dynamic state) async {
    final sections = state.sections as List<Section>;
    await showHiveSheet(
      context,
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Change section',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Your timetable, exams, assignments and chat switch to this section.',
                style: TextStyle(color: Hive.muted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: sections.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final s = sections[i];
                    final active = s.id == state.me?.sectionId;
                    return GestureDetector(
                      onTap: () async {
                        Navigator.pop(context);
                        await state.updateSection(s.id);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: active ? Hive.primarySoft : Hive.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: active ? Hive.primary : Hive.line),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.name,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (active)
                              const Icon(Icons.check_circle,
                                  color: Hive.primary, size: 19),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut(BuildContext context, dynamic state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Sign out?'),
        content: const Text('Your timetable stays safe in the cloud.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out', style: TextStyle(color: Hive.danger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await state.signOut();
    }
  }

  void _about(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('StudyHive'),
        content: const Text(
          'A study planner built around real habits: plan the week, get alarms automatically, '
          'earn points for showing up, and stay connected with your section.\n\n'
          'Version 1.0.0',
          style: TextStyle(height: 1.55),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(color: Hive.muted, fontSize: 10.5)),
      ],
    );
  }
}

class _ReferralCard extends StatelessWidget {
  const _ReferralCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF243A34), Color(0xFF16241F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Hive.mint.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.card_giftcard, color: Hive.mint, size: 18),
              const SizedBox(width: 8),
              const Text(
                'REFER A CLASSMATE',
                style: TextStyle(
                  color: Hive.mint,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Pill(label: '+100 each', color: Hive.mint),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Hive.mint.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    code.isEmpty ? '——————' : code,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 3,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (!context.mounted) return;
                  showToast(context, 'Referral code copied');
                },
                child: Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: Hive.mint.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Hive.mint.withValues(alpha: 0.35)),
                  ),
                  child: const Icon(Icons.copy_rounded, color: Hive.mint, size: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: 'Join me on StudyHive — plan your timetable, get alarms automatically '
                      'and earn points with your section. Use my code $code when you sign up. '
                      'We both get 100 points!',
                ),
              );
              if (!context.mounted) return;
              showToast(context, 'Invite message copied — paste it in your class group');
            },
            child: const Row(
              children: [
                Icon(Icons.ios_share, size: 13, color: Hive.muted),
                SizedBox(width: 6),
                Text(
                  'Copy invite message',
                  style: TextStyle(color: Hive.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.badge = 0,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HiveCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                    ),
                  ],
                ],
              ),
            ),
            if (badge > 0)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Hive.pink,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$badge',
                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
              ),
            const Icon(Icons.chevron_right, size: 18, color: Hive.muted),
          ],
        ),
      ),
    );
  }
}
