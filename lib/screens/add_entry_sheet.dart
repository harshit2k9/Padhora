import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Add or edit a timetable slot.
///
/// Classes can repeat every week on the chosen days. Study blocks run every
/// day from their start date, so they never use weekly repetition.
class AddEntrySheet extends StatefulWidget {
  const AddEntrySheet({
    super.key,
    required this.initialDate,
    this.entry,
    this.occurrenceDate,
  });

  /// Day that was open in the timetable when the sheet opened.
  final DateTime initialDate;

  /// When set, the sheet edits this slot instead of creating a new one.
  final TimetableEntry? entry;

  /// The exact day the student tapped Edit on. Used to ask "this day only".
  final DateTime? occurrenceDate;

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
  final Set<int> _targets = <int>{};
  bool _saving = false;
  bool _repeating = true;
  late Set<int> _days;
  late DateTime _startDate;
  DateTime? _endDate;

  bool get _isEdit => widget.entry != null;
  bool get _isStudy => _kind == 'study';
  bool get _isSeries => _isStudy || _repeating;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    final baseDate = dateOnly(widget.occurrenceDate ?? widget.initialDate);
    _startDate = e?.startDate == null ? baseDate : dateOnly(e!.startDate!);
    _endDate = e?.endDate == null ? null : dateOnly(e!.endDate!);
    _days = {e?.weekday ?? baseDate.weekday};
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

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
      builder: _datePickerTheme,
    );
    if (picked == null) return;
    setState(() {
      _startDate = dateOnly(picked);
      if (_isStudy || !_repeating) {
        _days = {_startDate.weekday};
      }
      if (_endDate != null && _endDate!.isBefore(_startDate)) {
        _endDate = null;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _startDate.add(const Duration(days: 30)),
      firstDate: _startDate,
      lastDate: DateTime(2035, 12, 31),
      builder: _datePickerTheme,
    );
    if (picked == null) return;
    setState(() => _endDate = dateOnly(picked));
  }

  Widget _datePickerTheme(BuildContext context, Widget? child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: Hive.primary,
                surface: Hive.surfaceHi,
              ),
        ),
        child: child!,
      );

  Future<String?> _askEditScope() async {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Apply this change to…'),
        content: Text(
          _isStudy
              ? 'This study block runs every day. You can change only '
                  '${DateFormat('EEE, d MMM').format(widget.occurrenceDate ?? _startDate)} '
                  'or every day from its start date.'
              : 'This class repeats. You can change only '
                  '${DateFormat('EEE, d MMM').format(widget.occurrenceDate ?? _startDate)} '
                  'or the whole series.',
          style: const TextStyle(color: Hive.muted, height: 1.5, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'day'),
            child: const Text('This day only'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(context, 'all'),
            child: const Text('All days'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final state = HiveScope.of(context);
    if (_subject.text.trim().isEmpty) {
      showToast(context, 'Give the slot a subject first.', isError: true);
      return;
    }
    if (!_isStudy && !_repeating && _days.isEmpty) {
      showToast(context, 'Pick a day.', isError: true);
      return;
    }
    if (_kind == 'class' && _repeating && _days.isEmpty) {
      showToast(context, 'Pick at least one day.', isError: true);
      return;
    }
    if (_endMin <= _startMin) {
      showToast(context, 'End time must be after the start time.', isError: true);
      return;
    }
    if (_endDate != null && _endDate!.isBefore(_startDate)) {
      showToast(context, 'End date must be on or after the start date.', isError: true);
      return;
    }

    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      if (_isEdit) {
        final entry = widget.entry!;
        String scope = 'all';
        if ((entry.isStudy || entry.isRepeating) && widget.occurrenceDate != null) {
          final picked = await _askEditScope();
          if (picked == null) {
            if (mounted) setState(() => _saving = false);
            return;
          }
          scope = picked;
        }
        if (scope == 'day') {
          await state.updateEntryOccurrence(
            entry,
            widget.occurrenceDate!,
            subject: _subject.text,
            topic: _topic.text,
            startMin: _startMin,
            endMin: _endMin,
            kind: _kind,
            room: _room.text,
          );
        } else {
          await state.updateEntry(
            entry.id,
            subject: _subject.text,
            topic: _topic.text,
            weekday: _isStudy
                ? _startDate.weekday
                : (_repeating ? _days.first : _startDate.weekday),
            startMin: _startMin,
            endMin: _endMin,
            kind: _kind,
            room: _room.text,
            repeating: _kind == 'class' ? _repeating : false,
            startDate: _startDate,
            endDate: _endDate,
          );
        }
      } else {
        await state.addEntry(
          subject: _subject.text,
          topic: _topic.text,
          weekdays: _isStudy
              ? [_startDate.weekday]
              : (_repeating ? (_days.toList()..sort()) : [_startDate.weekday]),
          startMin: _startMin,
          endMin: _endMin,
          kind: _kind,
          room: _room.text,
          shareWithSection: _share,
          sectionIds: _targets.toList(),
          repeating: _kind == 'class' ? _repeating : false,
          startDate: _startDate,
          endDate: _endDate,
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
      initialChildSize: 0.92,
      minChildSize: 0.55,
      maxChildSize: 0.96,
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
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Hive.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _isEdit ? Icons.edit_calendar_rounded : Icons.add_task_rounded,
                        color: Hive.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _isEdit ? 'Edit study slot' : 'Plan a study slot',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Hive.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _isStudy
                      ? 'Study blocks run every day from the start date. Add a topic so you know what to study.'
                      : 'Classes repeat weekly from the start date. Pick the days and an optional end date.',
                  style: const TextStyle(color: Hive.muted, fontSize: 12.5, height: 1.45),
                ),
                const SizedBox(height: 18),
                _KindToggle(
                  kind: _kind,
                  onChanged: (k) => setState(() {
                    _kind = k;
                    if (_isStudy) _days = {_startDate.weekday};
                  }),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _subject,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Subject (e.g. Data Structures)',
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
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: _isStudy
                        ? 'Topic / chapter to study (important)'
                        : 'Topic / chapter (optional)',
                    prefixIcon: const Icon(Icons.menu_book_outlined, size: 19, color: Hive.muted),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _DateField(
                        label: _isStudy ? 'Starts from' : 'First day',
                        value: DateFormat('EEE, d MMM').format(_startDate),
                        onTap: _pickStartDate,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DateField(
                        label: _isStudy ? 'Runs until' : 'Repeat until',
                        value: _endDate == null
                            ? (_isStudy ? 'Every day' : (_repeating ? 'No end' : 'One day'))
                            : DateFormat('EEE, d MMM').format(_endDate!),
                        onTap: _endDate == null ? _pickEndDate : _pickEndDate,
                        trailing: _endDate == null
                            ? null
                            : GestureDetector(
                                onTap: () => setState(() => _endDate = null),
                                child: const Icon(Icons.close_rounded, size: 15, color: Hive.muted),
                              ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (_kind == 'class') ...[
                  if (_repeating) ...[
                    SectionLabel(_isEdit ? 'Day' : 'Repeat on these days'),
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
                    const SizedBox(height: 12),
                    _InfoRow(
                      icon: Icons.repeat_rounded,
                      text: _startDate.isAfter(dateOnly(DateTime.now()))
                          ? 'Repeats weekly starting ${DateFormat('d MMM').format(_startDate)}.'
                          : 'Repeats weekly from the first day. Study blocks stay daily.',
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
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
                            child: Text(
                              'Repeat weekly',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
                    const SizedBox(height: 12),
                  ],
                ] else ...[
                  _InfoRow(
                    icon: Icons.wb_sunny_outlined,
                    text: 'Study blocks are daily. They show for every day from '
                        '${DateFormat('d MMM').format(_startDate)}'
                        '${_endDate == null ? ' with no end date' : ' until ${DateFormat('d MMM').format(_endDate!)}'}.',
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 4),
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
                  ],
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Hive.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.alarm_on_rounded, color: Hive.primary, size: 19),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _kind == 'class'
                              ? 'Alarm at ${fmtMinutes((_startMin - 30).clamp(0, 1439))} (30 min before) and at ${fmtMinutes(_startMin)}'
                              : 'Alarm at ${fmtMinutes(_startMin)} every day · +10 points when you complete it',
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
                              : _isStudy
                                  ? 'Add daily study block'
                                  : 'Add class'),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    _isEdit
                        ? (_isSeries ? 'You can choose this day only on save' : 'Changes apply to this slot')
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: Hive.mint),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Hive.muted, fontSize: 11.5, height: 1.45),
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

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
    this.trailing,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? trailing;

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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
                trailing ?? const Icon(Icons.calendar_today_rounded, size: 15, color: Hive.muted),
              ],
            ),
          ],
        ),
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
