import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'common.dart';

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.done,
    this.onToggle,
    this.onDelete,
    this.onEdit,
    this.onFocus,
    this.showDay = false,
    this.isNow = false,
    this.busy = false,
  });

  final TimetableEntry entry;
  final bool done;
  final VoidCallback? onToggle;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;
  final VoidCallback? onFocus;
  final bool showDay;
  final bool isNow;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = Hive.subjectColor(entry.subject);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isNow
              ? [color.withValues(alpha: 0.16), Hive.surface]
              : [Hive.surfaceHi.withValues(alpha: 0.55), Hive.surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isNow ? color.withValues(alpha: 0.55) : Hive.line,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onLongPress: onDelete,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 58,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fmtMinutes(entry.startMin),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: done ? Hive.muted : Hive.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fmtMinutes(entry.endMin),
                        style: const TextStyle(fontSize: 10.5, color: Hive.muted),
                      ),
                      if (isNow) ...[
                        const SizedBox(height: 6),
                        Pill(label: 'NOW', color: color, filled: true),
                      ],
                    ],
                  ),
                ),
                Container(
                  width: 3,
                  height: 46,
                  margin: const EdgeInsets.only(right: 12, top: 2),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.subject,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: done ? Hive.muted : Hive.text,
                                decoration:
                                    done ? TextDecoration.lineThrough : TextDecoration.none,
                                decorationColor: Hive.muted,
                              ),
                            ),
                          ),
                          if (done)
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Icon(Icons.check_circle, size: 16, color: Hive.mint),
                            ),
                        ],
                      ),
                      if (entry.topic.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          entry.topic,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Hive.muted,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Pill(
                            label: entry.isStudy ? 'Study' : 'Class',
                            color: entry.isStudy ? Hive.mint : color,
                            icon: entry.isStudy
                                ? Icons.menu_book_outlined
                                : Icons.co_present_outlined,
                          ),
                          Pill(
                            label: entry.isStudy
                                ? 'Daily'
                                : entry.isRepeating
                                    ? 'Weekly'
                                    : 'One-off',
                            color: entry.isStudy ? Hive.study : Hive.blue,
                            icon: entry.isStudy
                                ? Icons.wb_sunny_outlined
                                : entry.isRepeating
                                    ? Icons.repeat_rounded
                                    : Icons.event_outlined,
                          ),
                          if (entry.room.isNotEmpty)
                            Pill(
                              label: entry.room,
                              color: Hive.muted,
                              icon: Icons.place_outlined,
                            ),
                          if (entry.isShared)
                            const Pill(
                              label: 'Section',
                              color: Hive.blue,
                              icon: Icons.groups_outlined,
                            ),
                          if (showDay)
                            Pill(
                              label: weekdayNames[entry.weekday - 1],
                              color: Hive.muted,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.alarm, size: 11, color: Hive.muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              entry.isStudy
                                  ? 'Alarm at ${fmtMinutes(entry.startMin)}'
                                  : 'Alarm 30 min before · ${fmtMinutes((entry.startMin - 30).clamp(0, 1439))}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10.5, color: Hive.muted),
                            ),
                          ),
                          if (onEdit != null) ...[
                            const SizedBox(width: 4),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: busy ? null : onEdit,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.edit_outlined, size: 13, color: Hive.muted),
                                    SizedBox(width: 3),
                                    Text(
                                      'Edit',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Hive.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (onToggle != null) ...[
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: busy ? null : onToggle,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: done ? Hive.mint : Hive.primarySoft,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: done
                                        ? Hive.mint
                                        : Hive.primary.withValues(alpha: 0.55),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      done
                                          ? Icons.check_circle
                                          : Icons.check_circle_outline,
                                      size: 13,
                                      color: done ? Colors.white : Hive.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      done ? 'Done' : 'Mark done',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: done ? Colors.white : Hive.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (onFocus != null) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: busy ? null : onFocus,
                    child: Container(
                      margin: const EdgeInsets.only(top: 2),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Hive.primary.withValues(alpha: 0.10),
                        border: Border.all(
                          color: Hive.primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Icon(
                        Icons.timer_outlined,
                        size: 15,
                        color: Hive.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
