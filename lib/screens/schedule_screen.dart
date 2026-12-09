import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import 'add_entry_sheet.dart';
import 'focus_timer_screen.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late int _day = DateTime.now().weekday;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());

    final monday = DateTime.now()
        .subtract(Duration(days: DateTime.now().weekday - 1));
    final dayEntries = state.entriesFor(_day);
    final shared = dayEntries.where((e) => e.isShared).length;
    final personal = dayEntries.length - shared;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddSheet(context),
        backgroundColor: Hive.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add slot'),
        extendedPadding: const EdgeInsets.symmetric(horizontal: 18),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: kPage.copyWith(bottom: 96),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Timetable',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        state.groupScopeLabel,
                        style: const TextStyle(color: Hive.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Pill(
                  label: '${state.visibleEntries.length} slots / week',
                  color: Hive.primary,
                  icon: Icons.calendar_view_week,
                ),
              ],
            ),
            const SizedBox(height: 8),
            const GroupFilterBar(),
            const SizedBox(height: 8),
            _WeekStrip(
              monday: monday,
              selected: _day,
              countFor: (day) => state.entriesFor(day).length,
              onSelect: (day) => setState(() => _day = day),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${weekdayFull[_day - 1]} · ${dayEntries.length} slot${dayEntries.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                if (personal > 0)
                  Pill(label: '$personal mine', color: Hive.mint, icon: Icons.person_outline),
                if (personal > 0 && shared > 0) const SizedBox(width: 6),
                if (shared > 0)
                  Pill(label: '$shared section', color: Hive.blue, icon: Icons.groups_outlined),
              ],
            ),
            const SizedBox(height: 12),
            if (dayEntries.isEmpty)
              EmptyState(
                icon: Icons.event_note_outlined,
                title: 'Nothing planned for ${weekdayFull[_day - 1]}',
                message:
                    'Add a class or a study block. The alarm is created for you automatically.',
                action: ElevatedButton(
                  onPressed: () => _openAddSheet(context),
                  child: const Text('Add a slot'),
                ),
              )
            else
              ...dayEntries.map(
                (entry) => EntryTile(
                  entry: entry,
                  done: state.isCompleted(entry),
                  busy: state.busy,
                  onToggle: () => _toggle(context, entry),
                  onFocus: () => _startFocus(context, entry),
                  onDelete: () => _confirmDelete(context, entry),
                ),
              ),
            if (state.isAdminOf(state.section?.id)) ...[
              const SizedBox(height: 18),
              HiveCard(
                color: Hive.blue.withValues(alpha: 0.07),
                borderColor: Hive.blue.withValues(alpha: 0.28),
                child: Row(
                  children: [
                    const Icon(Icons.campaign_outlined, color: Hive.blue, size: 20),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'You are a section admin. Toggle “Add for whole section” when creating a slot to publish it to everyone.',
                        style: TextStyle(fontSize: 12, height: 1.45, color: Hive.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const SectionLabel('Week at a glance'),
            _WeekOverview(state: state),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddSheet(BuildContext context) async {
    await showHiveSheet(context, AddEntrySheet(initialWeekday: _day));
    if (mounted) setState(() {});
  }

  Future<void> _toggle(BuildContext context, TimetableEntry entry) async {
    final state = HiveScope.of(context);
    try {
      final done = await state.toggleComplete(entry, DateTime.now());
      if (!context.mounted) return;
      showToast(
        context,
        done == true ? '✅ Done · +${entry.isStudy ? 10 : 8} points' : 'Marked as not done',
      );
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not update. Try again.', isError: true);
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

  Future<void> _confirmDelete(BuildContext context, TimetableEntry entry) async {
    final state = HiveScope.of(context);
    final mine = entry.ownerId == state.me?.id;
    final canDelete = mine || state.isAdminOf(entry.sectionId);
    if (!canDelete) {
      showToast(context, 'Only the creator or a section admin can remove this.', isError: true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Remove slot?'),
        content: Text(
          '${entry.subject} · ${weekdayFull[entry.weekday - 1]} ${fmtMinutes(entry.startMin)}'
          '${entry.isShared ? '\n\nThis is a section slot — it will disappear for everyone.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove', style: TextStyle(color: Hive.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await state.deleteEntry(entry.id);
      if (!context.mounted) return;
      showToast(context, 'Slot removed');
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not remove this slot.', isError: true);
    }
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.monday,
    required this.selected,
    required this.countFor,
    required this.onSelect,
  });

  final DateTime monday;
  final int selected;
  final int Function(int day) countFor;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().weekday;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onSelect(i + 1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: EdgeInsets.only(right: i == 6 ? 0 : 6),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected == i + 1 ? Hive.primary : Hive.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected == i + 1
                        ? Hive.primary
                        : today == i + 1
                            ? Hive.primary.withValues(alpha: 0.4)
                            : Hive.line,
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      weekdayNames[i],
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: selected == i + 1 ? Colors.white70 : Hive.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${monday.add(Duration(days: i)).day}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: selected == i + 1 ? Colors.white : Hive.text,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: countFor(i + 1) == 0
                            ? Colors.transparent
                            : selected == i + 1
                                ? Colors.white
                                : Hive.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _WeekOverview extends StatelessWidget {
  const _WeekOverview({required this.state});

  final dynamic state;

  @override
  Widget build(BuildContext context) {
    return HiveCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: Column(
        children: [
          for (var day = 1; day <= 7; day++)
            Builder(builder: (context) {
              final entries = state.entriesFor(day) as List<TimetableEntry>;
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text(
                        weekdayNames[day - 1],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: day == DateTime.now().weekday ? Hive.primary : Hive.muted,
                        ),
                      ),
                    ),
                    Expanded(
                      child: entries.isEmpty
                          ? Text(
                              'Free',
                              style: TextStyle(
                                color: Hive.muted.withValues(alpha: 0.6),
                                fontSize: 11,
                              ),
                            )
                          : Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              children: entries
                                  .map(
                                    (e) => Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Hive.subjectColor(e.subject)
                                            .withValues(alpha: e.isStudy ? 0.12 : 0.22),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${fmtMinutes(e.startMin).replaceAll(':00', '')} ${e.subject}',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: Hive.subjectColor(e.subject),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
