import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
  /// 0 = this week, -1 = last week, 1 = next week.
  int _weekOffset = 0;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = startOfWeek(now).add(Duration(days: 7 * _weekOffset));
    final selectedDate = monday.add(Duration(days: _day - 1));
    final isFuture = selectedDate.isAfter(today);
    final dayEntries = state.entriesForDate(selectedDate);
    final shared = dayEntries.where((e) => e.isShared).length;
    final personal = dayEntries.length - shared;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddSheet(context, selectedDate),
        backgroundColor: Hive.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Plan slot'),
        extendedPadding: const EdgeInsets.symmetric(horizontal: 18),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: kPage.copyWith(bottom: 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Study plan',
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
                      const SizedBox(height: 5),
                      const Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.wb_sunny_outlined, size: 11, color: Hive.mint),
                              SizedBox(width: 4),
                              Text(
                                'Study blocks run daily',
                                style: TextStyle(color: Hive.mint, fontSize: 10.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.repeat_rounded, size: 11, color: Hive.blue),
                              SizedBox(width: 4),
                              Text(
                                'classes repeat weekly',
                                style: TextStyle(color: Hive.blue, fontSize: 10.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Pill(
                  label: '${dayEntries.length} today',
                  color: Hive.primary,
                  icon: Icons.menu_book_rounded,
                ),
              ],
            ),
            const SizedBox(height: 8),
            const GroupFilterBar(),
            const SizedBox(height: 8),
            _WeekNav(
              monday: monday,
              offset: _weekOffset,
              onPrev: () => setState(() => _weekOffset--),
              onNext: () => setState(() => _weekOffset++),
              onToday: () => setState(() {
                _weekOffset = 0;
                _day = DateTime.now().weekday;
              }),
            ),
            const SizedBox(height: 10),
            _WeekStrip(
              monday: monday,
              selected: _day,
              todayWeekday: _weekOffset == 0 ? now.weekday : 0,
              countFor: (day) =>
                  state.entriesForDate(monday.add(Duration(days: day - 1))).length,
              doneFor: (day) {
                final date = monday.add(Duration(days: day - 1));
                return state
                    .entriesForDate(date)
                    .where((e) => state.isCompleted(e, date))
                    .length;
              },
              onSelect: (day) => setState(() => _day = day),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${weekdayFull[_day - 1]} ${selectedDate.day} ${DateFormat('MMM').format(selectedDate)} · ${dayEntries.length} slot${dayEntries.length == 1 ? '' : 's'}',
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
                    'Add a daily study block with a topic, or a weekly class. The alarm is created for you automatically.',
                action: ElevatedButton(
                  onPressed: () => _openAddSheet(context, selectedDate),
                  child: const Text('Plan a slot'),
                ),
              )
            else
              ...dayEntries.map(
                (entry) => EntryTile(
                  entry: entry,
                  done: state.isCompleted(entry, selectedDate),
                  busy: state.busy,
                  onToggle: () => _toggle(context, entry, selectedDate, isFuture),
                  onEdit: entry.ownerId == state.me?.id ||
                          (entry.isShared && state.isAdminOf(entry.sectionId))
                      ? () => _openEditSheet(context, entry, selectedDate)
                      : null,
                  onFocus: () => _startFocus(context, entry),
                  onDelete: () => _confirmDelete(context, entry, selectedDate),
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
            _WeekOverview(
              state: state,
              monday: monday,
              selectedDay: _day,
              todayWeekday: _weekOffset == 0 ? now.weekday : 0,
              onSelect: (day) => setState(() => _day = day),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddSheet(BuildContext context, DateTime date) async {
    await showHiveSheet(
      context,
      AddEntrySheet(initialDate: date, occurrenceDate: date),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openEditSheet(
    BuildContext context,
    TimetableEntry entry,
    DateTime date,
  ) async {
    await showHiveSheet(
      context,
      AddEntrySheet(
        initialDate: date,
        entry: entry,
        occurrenceDate: date,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _toggle(
    BuildContext context,
    TimetableEntry entry,
    DateTime date,
    bool isFuture,
  ) async {
    if (isFuture) {
      showToast(context, 'You can mark this done on its day or later.');
      return;
    }
    final state = HiveScope.of(context);
    try {
      final done = await state.toggleComplete(entry, date);
      if (!context.mounted) return;
      showToast(
        context,
        done == true
            ? '✅ Done · +${entry.isStudy ? 10 : 8} points'
            : 'Marked as not done',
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

  Future<void> _confirmDelete(
    BuildContext context,
    TimetableEntry entry,
    DateTime date,
  ) async {
    final state = HiveScope.of(context);
    final mine = entry.ownerId == state.me?.id;
    final canDelete = mine || state.isAdminOf(entry.sectionId);
    if (!canDelete) {
      showToast(context, 'Only the creator or a section admin can remove this.', isError: true);
      return;
    }
    final series = entry.isStudy || entry.isRepeating;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(entry.isStudy ? 'Remove study block?' : 'Remove class?'),
        content: Text(
          '${entry.subject} · ${fmtMinutes(entry.startMin)}${entry.topic.isEmpty ? '' : ' · ${entry.topic}'}\n\n'
          '${series ? (entry.isStudy ? 'This study block runs every day. Remove only ${DateFormat('EEE, d MMM').format(date)} or every day?' : 'This class repeats. Remove only ${DateFormat('EEE, d MMM').format(date)} or the whole series?') : 'This one-off slot will be removed.'}'
          '${entry.isShared ? '\n\nShared section slots disappear for everyone.' : ''}',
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
              child: const Text('This day only'),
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
    try {
      if (choice == 'day') {
        await state.deleteEntryOccurrence(entry, date);
      } else {
        await state.deleteEntry(entry.id);
      }
      if (!context.mounted) return;
      showToast(context, choice == 'day' ? 'Removed for this day only' : 'Slot removed');
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, 'Could not remove this slot.', isError: true);
    }
  }
}

class _WeekNav extends StatelessWidget {
  const _WeekNav({
    required this.monday,
    required this.offset,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
  });

  final DateTime monday;
  final int offset;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final sunday = monday.add(const Duration(days: 6));
    final fmt = DateFormat('d MMM');
    final title = offset == 0
        ? 'This week'
        : '${fmt.format(monday)} – ${fmt.format(sunday)}';
    return Row(
      children: [
        _NavArrow(icon: Icons.chevron_left_rounded, onTap: onPrev),
        Expanded(
          child: Column(
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                offset == 0
                    ? '${fmt.format(monday)} – ${fmt.format(sunday)}'
                    : offset == -1
                        ? 'Previous week'
                        : offset == 1
                            ? 'Next week'
                            : offset < 0
                                ? '${-offset} weeks ago'
                                : 'In $offset weeks',
                style: const TextStyle(fontSize: 10.5, color: Hive.muted),
              ),
            ],
          ),
        ),
        if (offset != 0)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: onToday,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Hive.primarySoft,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Hive.primary.withValues(alpha: 0.4)),
                ),
                child: const Text(
                  'Today',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Hive.primary,
                  ),
                ),
              ),
            ),
          ),
        _NavArrow(icon: Icons.chevron_right_rounded, onTap: onNext),
      ],
    );
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Hive.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Hive.line),
        ),
        child: Icon(icon, size: 20, color: Hive.text),
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.monday,
    required this.selected,
    required this.todayWeekday,
    required this.countFor,
    required this.doneFor,
    required this.onSelect,
  });

  final DateTime monday;
  final int selected;
  final int todayWeekday;
  final int Function(int day) countFor;
  final int Function(int day) doneFor;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final today = todayWeekday;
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
                            : doneFor(i + 1) == countFor(i + 1)
                                ? (selected == i + 1 ? Colors.white : Hive.mint)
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
  const _WeekOverview({
    required this.state,
    required this.monday,
    required this.selectedDay,
    required this.todayWeekday,
    required this.onSelect,
  });

  final dynamic state;
  final DateTime monday;
  final int selectedDay;
  final int todayWeekday;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final dateFor = (int day) => monday.add(Duration(days: day - 1));
    return HiveCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              '${DateFormat('d MMM').format(monday)} – ${DateFormat('d MMM').format(monday.add(const Duration(days: 6)))}',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Hive.muted),
            ),
          ),
          for (var day = 1; day <= 7; day++)
            Builder(builder: (context) {
              final entries = state.entriesForDate(dateFor(day)) as List<TimetableEntry>;
              final date = dateFor(day);
              final isSelected = day == selectedDay;
              final isToday = day == todayWeekday;
              final color = isSelected || isToday ? Hive.primary : Hive.muted;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: isSelected ? Hive.primarySoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onSelect(day),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? Hive.primary.withValues(alpha: 0.45)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 44,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                weekdayNames[day - 1],
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                                  color: color,
                                ),
                              ),
                              if (isToday && !isSelected)
                                Container(
                                  margin: const EdgeInsets.only(left: 3),
                                  width: 4,
                                  height: 4,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Hive.primary,
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            '${date.day}',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                              color: color.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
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
                              children: entries.map((e) {
                                final done = state.isCompleted(e, date) == true;
                                final c = Hive.subjectColor(e.subject);
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.withValues(
                                        alpha: done ? 0.10 : (e.isStudy ? 0.12 : 0.22)),
                                    borderRadius: BorderRadius.circular(6),
                                    border: done
                                        ? Border.all(color: c.withValues(alpha: 0.45))
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (done) ...[
                                        Icon(Icons.check_rounded, size: 11, color: c),
                                        const SizedBox(width: 2),
                                      ],
                                      Text(
                                        '${fmtMinutes(e.startMin).replaceAll(':00', '')} ${e.subject}',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: done ? c.withValues(alpha: 0.75) : c,
                                          fontWeight: FontWeight.w600,
                                          decoration: done ? TextDecoration.lineThrough : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                  ],
                ),
                      ),
                    ),
                  ),
                );
            }),
        ],
      ),
    );
  }
}
