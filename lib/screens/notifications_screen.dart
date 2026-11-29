import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/subpage.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      HiveScope.of(context).markNotificationsRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final items = state.notifications;

    return SubPage(
      title: 'Notifications',
      subtitle: '${items.length} updates from your section',
      child: items.isEmpty
          ? const EmptyState(
              icon: Icons.notifications_none,
              title: 'All quiet',
              message:
                  'Exam dates, section timetable changes, assignments and referrals land here.',
            )
          : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final n = items[i];
                return _NotificationTile(item: n);
              },
            ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item});

  final AppNotification item;

  IconData get _icon {
    switch (item.kind) {
      case 'exam':
        return Icons.event_note_outlined;
      case 'assignment':
        return Icons.assignment_outlined;
      case 'timetable':
        return Icons.calendar_month_outlined;
      case 'referral':
        return Icons.card_giftcard;
      default:
        return Icons.notifications_outlined;
    }
  }

  Color get _color {
    switch (item.kind) {
      case 'exam':
        return Hive.orange;
      case 'assignment':
        return Hive.blue;
      case 'timetable':
        return Hive.primary;
      case 'referral':
        return Hive.gold;
      default:
        return Hive.mint;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: item.isRead ? Hive.surface.withValues(alpha: 0.55) : Hive.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: item.isRead ? Hive.line : Hive.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(_icon, color: _color, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!item.isRead)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Hive.pink,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                if (item.body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    style: const TextStyle(
                      color: Hive.muted,
                      fontSize: 11.5,
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  _relative(item.createdAt),
                  style: const TextStyle(color: Hive.muted, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _relative(DateTime when) {
    final diff = DateTime.now().difference(when);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('d MMM').format(when);
  }
}
