import 'package:flutter/material.dart';

import '../models.dart';
import '../services/focus_native.dart';
import '../theme.dart';
import '../widgets/app_picker.dart';
import '../widgets/common.dart';
import '../widgets/focus_checklist.dart';

/// Today's device screen time, split into time in the focus allow-list
/// ("study apps") and the rest, plus the last seven days and a daily limit.
/// Android only: it reads usage stats.
class ScreenTimeScreen extends StatefulWidget {
  const ScreenTimeScreen({super.key});

  @override
  State<ScreenTimeScreen> createState() => _ScreenTimeScreenState();
}

class _ScreenTimeScreenState extends State<ScreenTimeScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _granted = false;
  List<AppUsage> _usage = const [];
  List<DayUsage> _week = const [];
  int _selectedDay = 6;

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
    // Coming back from the Settings page that grants usage access.
    if (state == AppLifecycleState.resumed && !_loading) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    if (!FocusNative.isAndroid) {
      setState(() {
        _loading = false;
        _granted = false;
      });
      return;
    }
    final granted = await FocusNative.usageAccessGranted();
    final usage = granted ? await FocusNative.usageToday() : <AppUsage>[];
    final week = granted ? await FocusNative.usageDaily(days: 7) : <DayUsage>[];
    if (!mounted) return;
    setState(() {
      _granted = granted;
      _usage = usage;
      _week = week;
      _selectedDay = week.isEmpty ? 6 : week.length - 1;
      _loading = false;
    });
  }

  Future<void> _chooseApps() async {
    final state = HiveScope.of(context);
    final picked = await showAppPicker(context, state.allowedApps);
    if (picked == null) return;
    await state.setAllowedApps(picked);
  }

  Future<void> _toggleApp(String package) async {
    final state = HiveScope.of(context);
    final next = {...state.allowedApps};
    if (!next.remove(package)) next.add(package);
    await state.setAllowedApps(next);
  }

  Future<void> _setGoal(int minutes) async {
    final state = HiveScope.of(context);
    await state.setScreenTimeGoal(minutes);
  }

  int _studyOf(List<AppUsage> apps, Set<String> allowed) => apps
      .where((a) => allowed.contains(a.package))
      .fold<int>(0, (sum, a) => sum + a.minutes);

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final allowed = state.allowedApps;

    return Scaffold(
      backgroundColor: Hive.bg,
      appBar: AppBar(
        title: const Text('Screen time'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _load,
          color: Hive.primary,
          backgroundColor: Hive.surface,
          child: _buildBody(allowed, state.screenTimeGoalMinutes),
        ),
      ),
    );
  }

  Widget _buildBody(Set<String> allowed, int goal) {
    if (_loading) return const Center(child: Loader());

    if (!FocusNative.isAndroid) {
      return ListView(
        padding: kPage.copyWith(bottom: 32),
        children: const [
          EmptyState(
            icon: Icons.hourglass_bottom_rounded,
            title: 'Screen time is Android only',
            message: 'Padhora reads the Android usage stats. This device does not share them.',
          ),
        ],
      );
    }

    if (!_granted) {
      return ListView(
        padding: kPage.copyWith(bottom: 32),
        children: [
          HiveCard(
            color: Hive.primary.withValues(alpha: 0.08),
            borderColor: Hive.primary.withValues(alpha: 0.3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, color: Hive.primary, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Usage access needed',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Android keeps per-app screen time behind Usage access. '
                  'Padhora only reads how many minutes each app was open today. '
                  'No accessibility access is needed.',
                  style: TextStyle(color: Hive.muted, fontSize: 12, height: 1.5),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await FocusNative.requestUsageAccess();
                    if (!mounted) return;
                    showToast(context, 'Allow usage access for Padhora, then come back.');
                  },
                  child: const Text('Allow usage access'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const FocusPermissionsCard(),
        ],
      );
    }

    final total = _usage.fold<int>(0, (sum, a) => sum + a.minutes);
    final study = _studyOf(_usage, allowed);
    final other = total - study;
    final selected = (_week.isEmpty || _selectedDay >= _week.length)
        ? null
        : _week[_selectedDay];
    final selectedTotal = selected?.totalMinutes ?? 0;
    final selectedStudy = selected == null ? 0 : _studyOf(selected.apps, allowed);
    final selectedOther = selectedTotal - selectedStudy;

    return ListView(
      padding: kPage.copyWith(bottom: 32),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        HiveCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Today', style: TextStyle(color: Hive.muted, fontSize: 11)),
              const SizedBox(height: 4),
              Text(
                hoursLabel(total),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8),
              ),
              const SizedBox(height: 14),
              _SplitBar(study: study, other: other),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Figure(
                      value: hoursLabel(study),
                      label: 'allowed apps',
                      color: Hive.mint,
                    ),
                  ),
                  Expanded(
                    child: _Figure(
                      value: hoursLabel(other),
                      label: 'other apps',
                      color: Hive.danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                allowed.isEmpty
                    ? 'No allowed apps yet. Every minute counts as "other".'
                    : 'Focus-allowed apps are taken out of your distraction time.',
                style: const TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _GoalCard(other: other, goal: goal, onPick: _setGoal),
        const SizedBox(height: 20),
        const FocusPermissionsCard(),
        const SizedBox(height: 20),
        SectionLabel(
          'Last 7 days',
          trailing: Text(
            selected == null ? '' : _dayName(selected.day),
            style: const TextStyle(color: Hive.muted, fontSize: 10.5),
          ),
        ),
        HiveCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          child: _week.isEmpty
              ? const Text(
                  'No usage history yet.',
                  style: TextStyle(color: Hive.muted, fontSize: 12),
                )
              : Column(
                  children: [
                    _WeekChart(
                      week: _week,
                      allowed: allowed,
                      selected: _selectedDay,
                      onSelect: (i) => setState(() => _selectedDay = i),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      selected == null
                          ? ''
                          : '${_dayName(selected.day)} · ${hoursLabel(selectedTotal)} total · '
                              '${hoursLabel(selectedOther)} outside allowed apps',
                      style: const TextStyle(color: Hive.muted, fontSize: 10.5),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 22),
        SectionLabel(
          'Allowed during focus',
          trailing: TextButton(
            onPressed: _chooseApps,
            child: const Text('Change', style: TextStyle(fontSize: 11.5)),
          ),
        ),
        HiveCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              const Icon(Icons.apps_rounded, size: 17, color: Hive.mint),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  allowed.isEmpty
                      ? 'Tap any app below to allow it during focus.'
                      : '${allowed.length} app${allowed.length == 1 ? '' : 's'} allowed. '
                          'Other apps trigger a focus reminder.',
                  style: const TextStyle(fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        SectionLabel(
          'Apps today',
          trailing: Text(
            '${_usage.length} app${_usage.length == 1 ? '' : 's'}',
            style: const TextStyle(color: Hive.muted, fontSize: 10.5),
          ),
        ),
        if (_usage.isEmpty)
          const EmptyState(
            icon: Icons.nights_stay_outlined,
            title: 'No screen time yet',
            message: 'App usage shows here after you use apps on the phone today.',
          )
        else
          HiveCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < _usage.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _AppRow(
                    usage: _usage[i],
                    allowed: allowed.contains(_usage[i].package),
                    onTap: () => _toggleApp(_usage[i].package),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'Tap an app to allow or stop allowing it during focus. Focus mode '
          'sends a reminder when you open an app that is not allowed.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.5),
        ),
      ],
    );
  }

  String _dayName(DateTime day) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[(day.weekday - 1).clamp(0, 6)];
  }
}

class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.study, required this.other});

  final int study;
  final int other;

  @override
  Widget build(BuildContext context) {
    final total = study + other;
    if (total <= 0) {
      return Container(
        height: 9,
        decoration: BoxDecoration(
          color: Hive.line,
          borderRadius: BorderRadius.circular(99),
        ),
      );
    }
    final studyFlex = (study / total * 1000).round().clamp(1, 999).toInt();
    final otherFlex = 1000 - studyFlex;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Row(
        children: [
          Expanded(
            flex: studyFlex,
            child: Container(height: 9, color: Hive.mint),
          ),
          Expanded(
            flex: otherFlex,
            child: Container(height: 9, color: Hive.danger.withValues(alpha: 0.75)),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.other,
    required this.goal,
    required this.onPick,
  });

  final int other;
  final int goal;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final hasGoal = goal > 0;
    final over = hasGoal && other > goal;
    final ratio = hasGoal ? (other / goal).clamp(0.0, 1.0) : 0.0;
    final left = goal - other;

    return HiveCard(
      color: over ? Hive.danger.withValues(alpha: 0.08) : Hive.blue.withValues(alpha: 0.07),
      borderColor: over
          ? Hive.danger.withValues(alpha: 0.35)
          : Hive.blue.withValues(alpha: 0.25),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                over ? Icons.warning_amber_rounded : Icons.flag_rounded,
                size: 18,
                color: over ? Hive.danger : Hive.blue,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Daily limit for other apps',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            !hasGoal
                ? 'No limit set. Pick one below to get a warning.'
                : over
                    ? '${hoursLabel(other - goal)} over your ${hoursLabel(goal)} limit '
                        '(${hoursLabel(other)} so far).'
                    : '${hoursLabel(left)} left of your ${hoursLabel(goal)} limit '
                        '(${hoursLabel(other)} so far).',
            style: const TextStyle(color: Hive.muted, fontSize: 11.5, height: 1.45),
          ),
          if (hasGoal) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5,
                backgroundColor: Hive.line,
                valueColor: AlwaysStoppedAnimation(over ? Hive.danger : Hive.blue),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              for (final minutes in const [0, 60, 120, 180]) ...[
                Expanded(
                  child: _GoalChip(
                    label: minutes == 0 ? 'Off' : '${minutes ~/ 60}h',
                    selected: goal == minutes,
                    onTap: () => onPick(minutes),
                  ),
                ),
                if (minutes != 180) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _GoalChip extends StatelessWidget {
  const _GoalChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Hive.blue.withValues(alpha: 0.18) : Hive.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? Hive.blue.withValues(alpha: 0.55) : Hive.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Hive.blue : Hive.muted,
          ),
        ),
      ),
    );
  }
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({
    required this.week,
    required this.allowed,
    required this.selected,
    required this.onSelect,
  });

  final List<DayUsage> week;
  final Set<String> allowed;
  final int selected;
  final ValueChanged<int> onSelect;

  int _max() {
    var max = 0;
    for (final day in week) {
      final total = day.totalMinutes;
      if (total > max) max = total;
    }
    return max == 0 ? 1 : max;
  }

  @override
  Widget build(BuildContext context) {
    final max = _max();
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const chartHeight = 86.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < week.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onSelect(i),
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: chartHeight,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Builder(builder: (context) {
                        final day = week[i];
                        final total = day.totalMinutes;
                        final study = day.apps
                            .where((a) => allowed.contains(a.package))
                            .fold<int>(0, (sum, a) => sum + a.minutes);
                        final other = total - study;
                        final height = total == 0
                            ? 3.0
                            : (total / max * chartHeight).clamp(4.0, chartHeight);
                        final isSelected = i == selected;
                        return Container(
                          width: 16,
                          height: height,
                          decoration: BoxDecoration(
                            color: total == 0 ? Hive.line : null,
                            borderRadius: BorderRadius.circular(5),
                            border: isSelected
                                ? Border.all(color: Hive.text, width: 1.2)
                                : null,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: total == 0
                              ? null
                              : Column(
                                  children: [
                                    if (other > 0)
                                      Expanded(
                                        flex: other,
                                        child: Container(
                                          color: Hive.danger.withValues(alpha: 0.75),
                                        ),
                                      ),
                                    if (study > 0)
                                      Expanded(
                                        flex: study,
                                        child: Container(color: Hive.mint),
                                      ),
                                  ],
                                ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    names[(week[i].day.weekday - 1).clamp(0, 6)],
                    style: TextStyle(
                      fontSize: 9,
                      color: i == selected ? Hive.text : Hive.muted,
                      fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, required this.color});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 1),
        Text(label, style: const TextStyle(color: Hive.muted, fontSize: 10)),
      ],
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({required this.usage, required this.allowed, required this.onTap});

  final AppUsage usage;
  final bool allowed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              allowed ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 16,
              color: allowed ? Hive.mint : Hive.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                usage.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            Text(
              hoursLabel(usage.minutes),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: allowed ? Hive.mint : Hive.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
