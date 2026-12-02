import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  bool _sectionOnly = true;
  bool _weekly = true;

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    if (!state.ready) return const Center(child: Loader());

    final inGroup = state.section != null;
    // Without a group the class board is empty: rank with everyone instead.
    final sectionOnly = _sectionOnly && inGroup;
    final rows = state.leaderboard(sectionOnly: sectionOnly, weekly: _weekly);
    final top = rows.take(3).toList();
    final rest = rows.skip(3).toList();
    final myIndex = rows.indexWhere((r) => r.profile.id == state.me?.id);
    final meRow = myIndex >= 0 ? rows[myIndex] : null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: state.refresh,
          color: Hive.primary,
          backgroundColor: Hive.surface,
          child: ListView(
            padding: kPage,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const Text(
                'Leaderboard',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                sectionOnly
                    ? '${state.section?.name ?? 'Your section'} · ranked by points'
                    : inGroup
                        ? 'All sections · ranked by points'
                        : 'No group yet · ranked with all students',
                style: const TextStyle(color: Hive.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (inGroup) ...[
                    Expanded(
                      child: _Segmented(
                        options: const ['My section', 'All'],
                        selected: sectionOnly ? 0 : 1,
                        onChanged: (i) => setState(() => _sectionOnly = i == 0),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: _Segmented(
                      options: const ['This week', 'All time'],
                      selected: _weekly ? 0 : 1,
                      onChanged: (i) => setState(() => _weekly = i == 0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (rows.isEmpty)
                const EmptyState(
                  icon: Icons.leaderboard_outlined,
                  title: 'No one on the board yet',
                  message: 'Complete a session or mark attendance to put points on the board.',
                )
              else ...[
                if (top.isNotEmpty) _Podium(top: top, meId: state.me?.id),
                const SizedBox(height: 18),
                if (meRow != null)
                  _MyRankCard(row: meRow, total: rows.length, weekly: _weekly),
                const SizedBox(height: 16),
                if (rest.isNotEmpty) ...[
                  const SectionLabel('Everyone else'),
                  ...rest.map(
                    (row) => _RankRow(
                      row: row,
                      isMe: row.profile.id == state.me?.id,
                      weekly: _weekly,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                HiveCard(
                  color: Hive.primarySoft,
                  child: Row(
                    children: [
                      const Icon(Icons.tips_and_updates_outlined,
                          color: Hive.primary, size: 20),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Earn points fast: complete a study block (+10), attend a class (+5), submit an assignment on time (+25), or refer a classmate (+100).',
                          style: TextStyle(fontSize: 11.5, height: 1.5, color: Hive.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<String> options;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == i ? Hive.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    options[i],
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: selected == i ? Colors.white : Hive.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.meId});

  final List<LeaderRow> top;
  final String? meId;

  @override
  Widget build(BuildContext context) {
    final order = [1, 0, 2];
    final heights = [86.0, 108.0, 72.0];
    final medals = [Hive.blue, Hive.gold, Hive.orange];
    return SizedBox(
      height: 176,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var slot = 0; slot < order.length; slot++)
            if (order[slot] < top.length)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Avatar(
                        name: top[order[slot]].profile.name,
                        color: colorFromHex(top[order[slot]].profile.color),
                        size: order[slot] == 0 ? 52 : 42,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        top[order[slot]].profile.name.split(' ').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: top[order[slot]].profile.id == meId
                              ? Hive.primary
                              : Hive.text,
                        ),
                      ),
                      Text(
                        '${top[order[slot]].points} pts',
                        style: const TextStyle(color: Hive.muted, fontSize: 10),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: heights[order[slot]],
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              medals[order[slot]].withValues(alpha: 0.35),
                              medals[order[slot]].withValues(alpha: 0.08),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                          border: Border.all(
                            color: medals[order[slot]].withValues(alpha: 0.4),
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '#${order[slot] + 1}',
                            style: TextStyle(
                              color: medals[order[slot]],
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _MyRankCard extends StatelessWidget {
  const _MyRankCard({required this.row, required this.total, required this.weekly});

  final LeaderRow row;
  final int total;
  final bool weekly;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: Hive.gradient,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Text(
            '#${row.rank}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.profile.name == '' ? 'You' : 'You · ${row.profile.name}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  '${row.points} points ${weekly ? 'this week' : 'all time'} · of $total students',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          const Icon(Icons.trending_up_rounded, color: Colors.white70),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.row, required this.isMe, required this.weekly});

  final LeaderRow row;
  final bool isMe;
  final bool weekly;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isMe ? Hive.primarySoft : Hive.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isMe ? Hive.primary.withValues(alpha: 0.5) : Hive.line),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text(
              '${row.rank}',
              style: const TextStyle(color: Hive.muted, fontWeight: FontWeight.w700),
            ),
          ),
          Avatar(
            name: row.profile.name,
            color: colorFromHex(row.profile.color),
            size: 32,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? '${row.profile.name} (you)' : row.profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  row.profile.isAdmin ? 'Section admin' : 'Student',
                  style: const TextStyle(color: Hive.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          Text(
            '${row.points}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(width: 3),
          const Text('pts', style: TextStyle(color: Hive.muted, fontSize: 9.5)),
        ],
      ),
    );
  }
}
