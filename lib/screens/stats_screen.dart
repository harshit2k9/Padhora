import 'package:flutter/material.dart';

import '../models.dart';
import '../models_extra.dart';
import '../services/focus_native.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'screen_time_screen.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());

    final subjects = state.subjectHours;
    final thisWeek = state.pointsThisWeek;
    final lastWeek = state.pointsLastWeek;
    final average = state.sectionWeeklyAverage;
    final badges = state.achievements;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Stats')),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: state.refresh,
          color: Hive.primary,
          backgroundColor: Hive.surface,
          child: ListView(
            padding: kPage.copyWith(bottom: 32),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _StreakCard(streak: state.streak, longest: state.longestStreak),
              const SizedBox(height: 14),
              _WeekCompareCard(
                thisWeek: thisWeek,
                lastWeek: lastWeek,
                average: average.round(),
                rank: state.myRank,
              ),
              const SizedBox(height: 22),
              const SectionLabel('Streak calendar'),
              _StreakCalendar(activeDays: state.activeDays),
              const SizedBox(height: 22),
              const SectionLabel('Planned vs completed'),
              HiveCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _CompareBar(
                      label: 'Planned this week',
                      minutes: state.plannedMinutesThisWeek,
                      max: state.plannedMinutesThisWeek,
                      color: Hive.primary,
                    ),
                    const SizedBox(height: 12),
                    _CompareBar(
                      label: 'Slots completed',
                      minutes: state.completedSlotMinutesThisWeek,
                      max: state.plannedMinutesThisWeek,
                      color: Hive.blue,
                    ),
                    const SizedBox(height: 12),
                    _CompareBar(
                      label: 'Focus sessions',
                      minutes: state.focusedMinutesThisWeek,
                      max: state.plannedMinutesThisWeek,
                      color: Hive.mint,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              SectionLabel(
                'By subject',
                trailing: Text(
                  '${subjects.length} subject${subjects.length == 1 ? '' : 's'}',
                  style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                ),
              ),
              if (subjects.isEmpty)
                const EmptyState(
                  icon: Icons.insights_outlined,
                  title: 'Nothing to measure yet',
                  message:
                      'Add slots to your timetable, then complete them or start a focus timer. Planned and completed hours appear here.',
                )
              else
                HiveCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Column(
                    children: [
                      for (final subject in subjects.take(8))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _SubjectRow(subject: subject),
                        ),
                      const Text(
                        'Bar = focused time / planned timetable time.',
                        style: TextStyle(color: Hive.muted, fontSize: 9.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 22),
              const SectionLabel('Screen time'),
              const _ScreenTimeCard(),
              const SizedBox(height: 22),
              SectionLabel(
                'Badges',
                trailing: Text(
                  '${badges.where((b) => b.unlocked).length} of ${badges.length}',
                  style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                ),
              ),
              if (badges.isEmpty)
                const HiveCard(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No badges yet.',
                    style: TextStyle(color: Hive.muted, fontSize: 12, height: 1.5),
                  ),
                )
              else
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                  children: [
                    for (final badge in badges) _BadgeCard(badge: badge),
                  ],
                ),
              if (!state.badgesSynced) ...[
                const SizedBox(height: 10),
                const Text(
                  'These badges unlock automatically. Your server has not synced '
                  'them yet — run supabase/schema.sql once to save unlocks.',
                  style: TextStyle(color: Hive.muted, fontSize: 10, height: 1.45),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.streak, required this.longest});

  final int streak;
  final int longest;

  @override
  Widget build(BuildContext context) {
    return HiveCard(
      color: Hive.primary.withValues(alpha: 0.08),
      borderColor: Hive.primary.withValues(alpha: 0.28),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Hive.orange.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.local_fire_department_rounded,
                color: Hive.orange, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$streak day${streak == 1 ? '' : 's'} in a row',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  streak == 0
                      ? 'Complete a slot, mark attendance or finish a focus session to start.'
                      : 'Longest streak so far: $longest days.',
                  style: const TextStyle(color: Hive.muted, fontSize: 11.5, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekCompareCard extends StatelessWidget {
  const _WeekCompareCard({
    required this.thisWeek,
    required this.lastWeek,
    required this.average,
    required this.rank,
  });

  final int thisWeek;
  final int lastWeek;
  final int average;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final diff = thisWeek - lastWeek;
    final up = diff >= 0;
    return HiveCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Points',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const Spacer(),
              Pill(
                label: up ? '+$diff vs last week' : '$diff vs last week',
                color: up ? Hive.mint : Hive.danger,
                icon: up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _Figure(value: '$thisWeek', label: 'this week')),
              Expanded(child: _Figure(value: '$lastWeek', label: 'last week')),
              Expanded(child: _Figure(value: '$average', label: 'section avg')),
              Expanded(
                child: _Figure(value: rank == null ? '—' : '#$rank', label: 'your rank'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 1),
        Text(label, style: const TextStyle(color: Hive.muted, fontSize: 9.5)),
      ],
    );
  }
}

class _StreakCalendar extends StatelessWidget {
  const _StreakCalendar({required this.activeDays});

  final Set<String> activeDays;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final start = startOfWeek(today).subtract(const Duration(days: 7 * 11));
    const weeks = 12;
    final cells = <Widget>[];
    for (var w = 0; w < weeks; w++) {
      final weekStart = start.add(Duration(days: w * 7));
      cells.add(Column(
        children: [
          for (var d = 0; d < 7; d++)
            Builder(builder: (context) {
              final day = weekStart.add(Duration(days: d));
              final active = activeDays.contains(dayKey(day));
              final future = day.isAfter(DateTime(today.year, today.month, today.day));
              final isToday = dayKey(day) == dayKey(today);
              return Container(
                width: 15,
                height: 15,
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: future
                      ? Colors.transparent
                      : active
                          ? Hive.mint
                          : Hive.line.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(4),
                  border: isToday ? Border.all(color: Hive.primary, width: 1.4) : null,
                ),
              );
            }),
        ],
      ));
    }
    return HiveCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Last $weeks weeks · ${activeDays.length} active day${activeDays.length == 1 ? '' : 's'}',
            style: const TextStyle(color: Hive.muted, fontSize: 10.5),
          ),
          const SizedBox(height: 10),
          FittedBox(
            child: Row(children: cells),
          ),
        ],
      ),
    );
  }
}

class _CompareBar extends StatelessWidget {
  const _CompareBar({
    required this.label,
    required this.minutes,
    required this.max,
    required this.color,
  });

  final String label;
  final int minutes;
  final int max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = max <= 0 ? 0.0 : (minutes / max).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(fontSize: 11.5, color: Hive.muted)),
            ),
            Text(hoursLabel(minutes),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            backgroundColor: Hive.line,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.subject});

  final SubjectHours subject;

  @override
  Widget build(BuildContext context) {
    final color = Hive.subjectColor(subject.subject);
    final focused = subject.focusedMinutes;
    final planned = subject.plannedMinutes;
    final larger = planned > focused ? planned : focused;
    final ratio = larger == 0 ? 0.0 : focused / larger;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                subject.subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${hoursLabel(focused)} focused',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: focused == 0 ? Hive.muted : Hive.text,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  planned > 0 ? 'of ${hoursLabel(planned)} planned' : 'no planned slot',
                  style: const TextStyle(fontSize: 9.5, color: Hive.muted),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: Hive.line,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _ScreenTimeCard extends StatefulWidget {
  const _ScreenTimeCard();

  @override
  State<_ScreenTimeCard> createState() => _ScreenTimeCardState();
}

class _ScreenTimeCardState extends State<_ScreenTimeCard>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _granted = false;
  List<AppUsage> _usage = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    if (!FocusNative.isAndroid) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final granted = await FocusNative.usageAccessGranted();
    final usage = granted ? await FocusNative.usageToday() : <AppUsage>[];
    if (!mounted) return;
    setState(() {
      _granted = granted;
      _usage = usage;
      _loading = false;
    });
  }

  void _open() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ScreenTimeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!FocusNative.isAndroid) return const SizedBox.shrink();
    if (_loading) {
      return const HiveCard(
        padding: EdgeInsets.all(16),
        child: SizedBox(
          height: 42,
          child: Center(child: Loader()),
        ),
      );
    }
    if (!_granted) {
      return HiveCard(
        onTap: _open,
        padding: const EdgeInsets.all(16),
        child: const Row(
          children: [
            Icon(Icons.hourglass_bottom_rounded, size: 18, color: Hive.blue),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Allow usage access to see today\'s screen time here.',
                style: TextStyle(fontSize: 12, height: 1.4),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: Hive.muted),
          ],
        ),
      );
    }

    final state = HiveScope.of(context);
    final allowed = state.allowedApps;
    final total = _usage.fold<int>(0, (sum, a) => sum + a.minutes);
    final study = _usage
        .where((a) => allowed.contains(a.package))
        .fold<int>(0, (sum, a) => sum + a.minutes);
    final other = total - study;
    final goal = state.screenTimeGoalMinutes;
    final over = goal > 0 && other > goal;

    return HiveCard(
      onTap: _open,
      padding: const EdgeInsets.all(16),
      color: over ? Hive.danger.withValues(alpha: 0.07) : null,
      borderColor: over ? Hive.danger.withValues(alpha: 0.3) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Today', style: TextStyle(color: Hive.muted, fontSize: 11)),
              const Spacer(),
              Text(
                hoursLabel(total),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const Icon(Icons.chevron_right, size: 18, color: Hive.muted),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Row(
              children: [
                Expanded(
                  flex: total == 0
                      ? 1
                      : (study / total * 1000).round().clamp(1, 999).toInt(),
                  child: Container(
                    height: 7,
                    color: total == 0 ? Hive.line : Hive.mint,
                  ),
                ),
                if (total > 0)
                  Expanded(
                    flex: (1000 -
                            (study / total * 1000).round().clamp(1, 999).toInt())
                        .clamp(1, 999),
                    child: Container(
                      height: 7,
                      color: Hive.danger.withValues(alpha: 0.75),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${hoursLabel(study)} in allowed apps · ${hoursLabel(other)} other apps',
            style: const TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4),
          ),
          if (goal > 0) ...[
            const SizedBox(height: 4),
            Text(
              over
                  ? '${hoursLabel(other - goal)} over your ${hoursLabel(goal)} limit'
                  : '${hoursLabel(goal - other)} left of your ${hoursLabel(goal)} limit',
              style: TextStyle(
                color: over ? Hive.danger : Hive.muted,
                fontSize: 10.5,
                fontWeight: over ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard({required this.badge});

  final Achievement badge;

  @override
  Widget build(BuildContext context) {
    final color = badge.unlocked ? Hive.gold : Hive.muted;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: badge.unlocked ? Hive.gold.withValues(alpha: 0.45) : Hive.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(badge.iconData, size: 20, color: color),
              const Spacer(),
              Icon(
                badge.unlocked ? Icons.verified_rounded : Icons.lock_outline_rounded,
                size: 13,
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            badge.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: badge.unlocked ? Hive.text : Hive.muted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            badge.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Hive.muted, fontSize: 9.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}
