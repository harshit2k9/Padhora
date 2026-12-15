import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

class AddEntrySheet extends StatefulWidget {
  const AddEntrySheet({super.key, required this.initialWeekday, this.entry});

  final int initialWeekday;

  /// When set, the sheet edits this slot instead of creating a new one.
  final TimetableEntry? entry;

  @override
  State<AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends State<AddEntrySheet> {
  final _subject = TextEditingController();
  final _topic = TextEditingController();
  final _room = TextEditingController();

  String _kind = 'study';
  int _startMin = 19 * 60;
  int _endMin = 20 * 60;
  bool _share = false;
  /// Groups that should get a shared slot. Empty means the open group only.
  final Set<int> _targets = <int>{};
  bool _saving = false;
  bool _repeating = true;
  late Set<int> _days;

  bool get _isEdit => widget.entry != null;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _days = {e?.weekday ?? widget.initialWeekday};
    if (e != null) {
      _subject.text = e.subject;
      _topic.text = e.topic;
      _room.text = e.room;
      _kind = e.kind;
      _startMin = e.startMin;
      _endMin = e.endMin;
      _repeating = e.isRepeating;
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _topic.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isStart}) async {
    final current = isStart ? _startMin : _endMin;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          timePickerTheme: const TimePickerThemeData(
            backgroundColor: Hive.surfaceHi,
            dialBackgroundColor: Hive.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      final minutes = picked.hour * 60 + picked.minute;
      if (isStart) {
        _startMin = minutes;
        if (_endMin <= _startMin) _endMin = (_startMin + 60).clamp(0, 1440);
      } else {
        _endMin = minutes <= _startMin ? _startMin + 30 : minutes;
      }
    });
  }

  Future<void> _save() async {
    final state = HiveScope.of(context);
    if (_subject.text.trim().isEmpty) {
      showToast(context, 'Give the slot a subject first.', isError: true);
      return;
    }
    if (_days.isEmpty) {
      showToast(context, 'Pick at least one day.', isError: true);
      return;
    }
    if (_endMin <= _startMin) {
      showToast(context, 'End time must be after the start time.', isError: true);
      return;
    }

    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      if (_isEdit) {
        await state.updateEntry(
          widget.entry!.id,
          subject: _subject.text,
          topic: _topic.text,
          weekday: _days.first,
          startMin: _startMin,
          endMin: _endMin,
          kind: _kind,
          room: _room.text,
          repeating: _kind == 'study' ? _repeating : true,
        );
      } else {
        await state.addEntry(
          subject: _subject.text,
          topic: _topic.text,
          weekdays: _days.toList()..sort(),
          startMin: _startMin,
          endMin: _endMin,
          kind: _kind,
          room: _room.text,
          shareWithSection: _share,
          sectionIds: _targets.toList(),
          repeating: _kind == 'study' ? _repeating : true,
        );
      }
      if (!mounted) return;
      showToast(
        context,
        _isEdit
            ? 'Slot updated · alarms refreshed'
            : _share
                ? 'Added for your whole section · alarms set'
                : 'Slot added · alarm set',
      );
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Could not save: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final isAdmin = state.isAdminOf(state.section?.id);
    final subjects = <String>{
      ...state.entries.map((e) => e.subject),
      ...state.exams.map((e) => e.subject),
    }.toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Hive.line,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'Edit timetable slot' : 'New timetable slot',
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Hive.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Your alarm is scheduled automatically — 30 minutes before class, right on time for study blocks.',
                  style: TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.45),
                ),
                const SizedBox(height: 20),
                _KindToggle(
                  kind: _kind,
                  onChanged: (k) => setState(() => _kind = k),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _subject,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Subject or topic group',
                    prefixIcon: Icon(Icons.book_outlined, size: 19, color: Hive.muted),
                  ),
                ),
                if (subjects.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 32,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: subjects.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, i) => GestureDetector(
                        onTap: () => setState(() => _subject.text = subjects[i]),
                        child: Center(
                          child: Pill(
                            label: subjects[i],
                            color: Hive.subjectColor(subjects[i]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _topic,
                  decoration: const InputDecoration(
                    hintText: 'Topic / chapter (optional)',
                    prefixIcon: Icon(Icons.menu_book_outlined, size: 19, color: Hive.muted),
                  ),
                ),
                const SizedBox(height: 20),
                SectionLabel(_isEdit ? 'Day' : 'Repeat on'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      GestureDetector(
                        onTap: () => setState(() {
                          if (_isEdit) {
                            _days = {d};
                          } else {
                            _days.contains(d) ? _days.remove(d) : _days.add(d);
                          }
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 52,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _days.contains(d) ? Hive.primary : Hive.surface,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: _days.contains(d) ? Hive.primary : Hive.line,
                            ),
                          ),
                          child: Text(
                            weekdayNames[d - 1],
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _days.contains(d) ? Colors.white : Hive.muted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_kind == 'study') ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                    decoration: BoxDecoration(
                      color: Hive.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Hive.line),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.repeat_rounded, color: Hive.muted, size: 19),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Repeat weekly',
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              Text(
                                'Off = a single one-off study block',
                                style: TextStyle(color: Hive.muted, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _repeating,
                          activeThumbColor: Hive.primary,
                          onChanged: (v) => setState(() => _repeating = v),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _TimeField(
                        label: 'Starts',
                        value: fmtMinutes(_startMin),
                        onTap: () => _pickTime(isStart: true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TimeField(
                        label: 'Ends',
                        value: fmtMinutes(_endMin),
                        onTap: () => _pickTime(isStart: false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _room,
                  decoration: InputDecoration(
                    hintText: _kind == 'class' ? 'Room / lab (optional)' : 'Place (optional)',
                    prefixIcon: const Icon(Icons.place_outlined, size: 19, color: Hive.muted),
                  ),
                ),
                if (isAdmin && !_isEdit) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                    decoration: BoxDecoration(
                      color: Hive.blue.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Hive.blue.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.groups_outlined, color: Hive.blue, size: 19),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Add for whole section',
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              Text(
                                'Everyone in your section gets it + a notification',
                                style: TextStyle(color: Hive.muted, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _share,
                          activeThumbColor: Hive.blue,
                          onChanged: (v) => setState(() => _share = v),
                        ),
                      ],
                    ),
                  ),
                  if (_share && state.myGroups.length > 1) ...[
                    const SizedBox(height: 12),
                    const SectionLabel('Share with'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final group
                            in state.myGroups.where((g) => state.isAdminOf(g.id)))
                          FilterChip(
                            label: Text(group.name),
                            selected: _targets.isEmpty
                                ? group.id == state.me?.sectionId
                                : _targets.contains(group.id),
                            onSelected: (_) => setState(() {
                              final active = state.me?.sectionId;
                              if (_targets.isEmpty && active != null) {
                                _targets.add(active);
                              }
                              if (!_targets.remove(group.id)) {
                                _targets.add(group.id);
                              }
                            }),
                            labelStyle: const TextStyle(fontSize: 11),
                            selectedColor: Hive.blue.withValues(alpha: 0.25),
                            checkmarkColor: Hive.blue,
                            backgroundColor: Hive.surface,
                            side: const BorderSide(color: Hive.line),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Only groups you administer can take a shared slot. The open group stays on unless you turn it off.',
                      style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.4),
                    ),
                  ],
                ],
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Hive.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.alarm_on, color: Hive.primary, size: 19),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _kind == 'class'
                              ? 'Alarm at ${fmtMinutes((_startMin - 30).clamp(0, 1439))} (30 min before) and at ${fmtMinutes(_startMin)}'
                              : 'Alarm at ${fmtMinutes(_startMin)} · +10 points when you complete it',
                          style: const TextStyle(fontSize: 12, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : Text(_isEdit
                          ? 'Save changes'
                          : _share
                              ? 'Add for everyone'
                              : 'Add to timetable'),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _isEdit
                        ? 'Changes apply to this weekly slot'
                        : 'Long-press a slot to remove it',
                    style: const TextStyle(color: Hive.muted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KindToggle extends StatelessWidget {
  const _KindToggle({required this.kind, required this.onChanged});

  final String kind;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        children: [
          for (final option in const [
            ('class', 'Class', Icons.co_present_outlined),
            ('study', 'Study block', Icons.menu_book_outlined),
          ])
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(option.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: kind == option.$1 ? Hive.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        option.$3,
                        size: 15,
                        color: kind == option.$1 ? Colors.white : Hive.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        option.$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kind == option.$1 ? Colors.white : Hive.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: Hive.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Hive.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Hive.muted, fontSize: 10.5)),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                const Icon(Icons.schedule, size: 17, color: Hive.muted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
