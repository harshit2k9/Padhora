import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/alarms.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'assignments_screen.dart';
import 'attendance_screen.dart';
import 'exams_screen.dart';
import 'focus_timer_screen.dart';
import '../services/ics.dart';
import 'archive_screen.dart';
import 'doubts_screen.dart';
import 'groups_screen.dart';
import 'manage_members_screen.dart';
import 'notifications_screen.dart';
import 'resources_screen.dart';
import 'screen_time_screen.dart';
import 'search_screen.dart';
import 'stats_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());
    final me = state.me!;
    final sectionName = state.section?.name ?? 'No group yet';
    final rank = state.myRank;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: kPage,
          children: [
            const Text(
              'Study profile',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6),
            ),
            const SizedBox(height: 3),
            const Text(
              'Your progress, tools and section',
              style: TextStyle(color: Hive.muted, fontSize: 12.5),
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
                  if (state.achievements.any((b) => b.unlocked)) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final badge in state.achievements.where((b) => b.unlocked))
                          Pill(
                            label: badge.title,
                            color: Hive.gold,
                            icon: badge.iconData,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            _ReferralCard(code: me.referralCode),
            if (state.section == null) ...[
              const SizedBox(height: 14),
              HiveCard(
                color: Hive.primary.withValues(alpha: 0.08),
                borderColor: Hive.primary.withValues(alpha: 0.3),
                onTap: () => _push(context, const GroupsScreen()),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Hive.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.groups_outlined, size: 18, color: Hive.primary),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Studying without a group',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Timetable and alarms work solo. Join a group for chat, exams and assignments.',
                            style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 18, color: Hive.muted),
                  ],
                ),
              ),
            ],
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
              icon: Icons.folder_copy_outlined,
              color: Hive.blue,
              title: 'Resources',
              subtitle: state.hasGroup
                  ? 'Notes, PYQs and syllabus from all your groups'
                  : 'Join a group to share notes and PYQs',
              onTap: () => _push(context, const ResourcesScreen()),
            ),
            _MenuTile(
              icon: Icons.forum_outlined,
              color: Hive.pink,
              title: 'Doubts',
              subtitle: state.hasGroup
                  ? (state.doubts.isEmpty
                      ? 'Ask any of your groups a question'
                      : '${state.doubts.where((d) => d.isResolved).length} solved · ${state.doubts.length} total')
                  : 'Join a group to ask and answer doubts',
              onTap: () => _push(context, const DoubtsScreen()),
            ),
            _MenuTile(
              icon: Icons.insights_outlined,
              color: Hive.gold,
              title: 'Study stats',
              subtitle: state.focusSessions.isEmpty
                  ? 'Streaks, focus time and planned vs completed hours'
                  : '${state.streak}-day streak · ${hoursLabel(state.focusedMinutesTotal)} focused',
              onTap: () => _push(context, const StatsScreen()),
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
            const SectionLabel('Tools'),
            _MenuTile(
              icon: Icons.timer_outlined,
              color: Hive.primary,
              title: 'Pomodoro focus timer',
              subtitle: 'Focus blocks with breaks, music and a distraction guard',
              onTap: () => _push(context, const FocusTimerScreen()),
            ),
            _MenuTile(
              icon: Icons.hourglass_bottom_rounded,
              color: Hive.blue,
              title: 'Screen time',
              subtitle: state.allowedApps.isEmpty
                  ? 'Today, last 7 days and a daily limit; choose allowed apps'
                  : 'Today, last 7 days and a limit · ${state.allowedApps.length} allowed app${state.allowedApps.length == 1 ? '' : 's'}',
              onTap: () => _push(context, const ScreenTimeScreen()),
            ),
            _MenuTile(
              icon: Icons.search_rounded,
              color: Hive.primary,
              title: 'Search everything',
              subtitle: 'Timetable, exams, assignments, chat, resources and doubts',
              onTap: () => _push(context, const SearchScreen()),
            ),
            _MenuTile(
              icon: Icons.event_available_outlined,
              color: Hive.mint,
              title: 'Export to Calendar (.ics)',
              subtitle: '${state.entries.length} weekly slots + ${state.upcomingExams.length} exams',
              onTap: () => _exportCalendar(context, state),
            ),
            _MenuTile(
              icon: Icons.inventory_2_outlined,
              color: Hive.orange,
              title: 'Semester archive',
              subtitle: state.archives.isEmpty
                  ? 'Archive this semester and start fresh'
                  : '${state.archives.length} archived semester${state.archives.length == 1 ? '' : 's'}',
              onTap: () => _push(context, const ArchiveScreen()),
            ),
            if (state.isAdminOf(state.section?.id) && state.hasGroup)
              _MenuTile(
                icon: Icons.manage_accounts_outlined,
                color: Hive.blue,
                title: 'Manage members',
                subtitle: 'Promote co-admins, remove members, transfer ownership',
                onTap: () => _push(context, const ManageMembersScreen()),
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
              title: 'Your group',
              subtitle: state.section == null
                  ? 'Join or create a group'
                  : state.myGroups.length > 1
                      ? '${state.myGroups.length} groups · $sectionName open'
                      : '$sectionName · invite ${state.section!.inviteCode}',
              onTap: () => _push(context, const GroupsScreen()),
            ),
            _MenuTile(
              icon: Icons.info_outline,
              color: Hive.muted,
              title: 'About Padhora',
              subtitle: 'Version 1.1.0',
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

  Future<void> _exportCalendar(BuildContext context, dynamic state) async {
    if (state.entries.isEmpty && state.exams.isEmpty) {
      showToast(context, 'Add a slot or exam first.', isError: true);
      return;
    }
    try {
      await exportCalendar(
        entries: state.entries as List<TimetableEntry>,
        exams: state.exams as List<Exam>,
      );
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not open the share sheet on this device.', isError: true);
    }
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
        title: const Text('Padhora'),
        content: const Text(
          'A study planner built around real habits: plan the week, get alarms automatically, '
          'earn points for showing up, and stay connected with your section.\n\n'
          'Version 1.1.0',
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
                  text: 'Join me on Padhora — plan your timetable, get alarms automatically '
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
