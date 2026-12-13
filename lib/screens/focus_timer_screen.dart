import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../services/focus_native.dart';
import '../theme.dart';
import '../widgets/app_picker.dart';
import '../widgets/common.dart';

/// Focus blocks with automatic Do Not Disturb, an always-on screen and
/// optional background music. The timer counts wall-clock time, so it keeps
/// running when the student leaves the app. Only time inside the app is not
/// required: minutes are real focus minutes either way.
class FocusTimerScreen extends StatefulWidget {
  const FocusTimerScreen({super.key, this.entry});

  /// Optional timetable slot. When opened from the More menu there is no
  /// slot, so the session is saved without one.
  final TimetableEntry? entry;

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen>
    with WidgetsBindingObserver {
  static const _minSavedMinutes = 5;
  static const _musicPref = 'focus_music_on';

  int _focusMinutes = 25;
  int _breakMinutes = 5;
  int get _focusSeconds => _focusMinutes * 60;
  int get _breakSeconds => _breakMinutes * 60;

  Timer? _ticker;
  int _secondsLeft = 25 * 60;
  int _focusedSeconds = 0;
  bool _running = false;
  bool _onBreak = false;
  bool _saving = false;
  bool _dndOn = false;
  bool _musicOn = false;
  DateTime _lastTick = DateTime.now();

  int get _focusedMinutes => _focusedSeconds ~/ 60;
  bool get _canSave => _focusedMinutes >= _minSavedMinutes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _secondsLeft = _focusSeconds;
    _loadMusicPref();
  }

  Future<void> _loadMusicPref() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _musicOn = prefs.getBool(_musicPref) ?? false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    unawaited(FocusNative.setKeepScreenOn(false));
    unawaited(FocusNative.setDnd(false));
    unawaited(FocusNative.stopMusic());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The timer runs in the background. Catch up when the app is back.
    if (_running) _tick();
    // Returned from the Do Not Disturb settings page: switch it on now.
    if (_running && !_dndOn && FocusNative.isAndroid) unawaited(_turnOnDnd());
  }

  /// Spends [seconds] of wall-clock time on the current phase, rolling into
  /// the next phase as needed. Returns a message when a block ends.
  String? _advance(int seconds) {
    var left = seconds;
    var focusBlockDone = false;
    var phaseChanged = false;
    while (left > 0) {
      if (_secondsLeft <= 0) {
        if (!_onBreak) focusBlockDone = true;
        _onBreak = !_onBreak;
        _secondsLeft = _onBreak ? _breakSeconds : _focusSeconds;
        phaseChanged = true;
      }
      final take = left < _secondsLeft ? left : _secondsLeft;
      _secondsLeft -= take;
      if (!_onBreak) _focusedSeconds += take;
      left -= take;
    }
    if (!phaseChanged) return null;
    return focusBlockDone
        ? 'Block done · take a $_breakMinutes min break'
        : 'Break over · back to focus';
  }

  void _start() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    setState(() {
      _running = true;
      _lastTick = DateTime.now();
    });
    // Mandatory: the screen stays on for the whole focus session.
    unawaited(FocusNative.setKeepScreenOn(true));
    unawaited(_turnOnDnd());
    if (_musicOn) unawaited(FocusNative.startMusic());
  }

  void _pause() {
    if (_running) {
      final seconds = DateTime.now().difference(_lastTick).inSeconds;
      if (seconds > 0) _advance(seconds);
    }
    _ticker?.cancel();
    _ticker = null;
    final wasDndOn = _dndOn;
    _dndOn = false;
    if (mounted) setState(() => _running = false);
    unawaited(FocusNative.setKeepScreenOn(false));
    unawaited(FocusNative.stopMusic());
    if (wasDndOn) unawaited(FocusNative.setDnd(false));
  }

  void _toggle() => _running ? _pause() : _start();

  void _reset() {
    _pause();
    setState(() {
      _focusedSeconds = 0;
      _secondsLeft = _focusSeconds;
      _onBreak = false;
    });
  }

  /// Focus mode always mutes alerts. The student grants the Android access
  /// once; after that the app switches Do Not Disturb on and off itself.
  Future<void> _turnOnDnd() async {
    if (!FocusNative.isAndroid) return;
    if (!await FocusNative.dndGranted()) {
      await FocusNative.requestDndAccess();
      if (!mounted) return;
      showToast(
        context,
        'Allow Do Not Disturb access so focus can mute alerts.',
        isError: true,
      );
      return;
    }
    final ok = await FocusNative.setDnd(true);
    if (!mounted) return;
    setState(() => _dndOn = ok);
    if (!ok) showToast(context, 'Could not turn on Do Not Disturb.', isError: true);
  }

  Future<void> _toggleMusic() async {
    setState(() => _musicOn = !_musicOn);
    if (_musicOn && _running) {
      await FocusNative.startMusic();
    } else if (!_musicOn) {
      await FocusNative.stopMusic();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_musicPref, _musicOn);
  }

  Future<void> _chooseApps() async {
    final state = HiveScope.of(context);
    final picked = await showAppPicker(context, state.allowedApps);
    if (picked == null) return;
    await state.setAllowedApps(picked);
    if (!mounted) return;
    showToast(
      context,
      picked.isEmpty
          ? 'No allowed apps. All screen time counts as distraction.'
          : '${picked.length} app${picked.length == 1 ? '' : 's'} allowed during focus.',
    );
  }

  Future<void> _editTimings() async {
    final focusController = TextEditingController(text: '$_focusMinutes');
    final breakController = TextEditingController(text: '$_breakMinutes');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Hive.surfaceHi,
        title: const Text('Edit session timings'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: focusController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Focus minutes'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: breakController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Break minutes'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final focus = int.tryParse(focusController.text.trim());
    final brk = int.tryParse(breakController.text.trim());
    if (focus == null || brk == null || focus < 1 || brk < 1) {
      if (mounted) showToast(context, 'Enter valid minutes.', isError: true);
      return;
    }
    setState(() {
      _focusMinutes = focus;
      _breakMinutes = brk;
      if (!_running) {
        _secondsLeft = _onBreak ? _breakSeconds : _focusSeconds;
      }
    });
  }

  void _tick() {
    if (!_running) return;
    final now = DateTime.now();
    final seconds = now.difference(_lastTick).inSeconds;
    if (seconds <= 0) return;
    _lastTick = now;
    String? message;
    setState(() => message = _advance(seconds));
    if (message != null && mounted) showToast(context, message!);
  }

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    final state = HiveScope.of(context);
    _pause();
    setState(() => _saving = true);
    try {
      final points = await state.logFocusSession(
        entry: widget.entry,
        subject: widget.entry?.subject ?? '',
        minutes: _focusedMinutes,
      );
      if (!mounted) return;
      Navigator.of(context).pop(points);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(
        context,
        'Could not save the session. Re-run supabase/schema.sql for focus sessions.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = HiveScope.of(context);
    final accent = _onBreak ? Hive.mint : Hive.primary;
    final total = _onBreak ? _breakSeconds : _focusSeconds;
    final progress = total == 0 ? 0 : ((total - _secondsLeft) / total * 100).round();
    final minutes = _secondsLeft ~/ 60;
    final seconds = _secondsLeft % 60;
    final clock =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    final allowed = state.allowedApps.length;

    return Scaffold(
      backgroundColor: Hive.bg,
      appBar: AppBar(
        title: const Text('Focus session'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            _pause();
            Navigator.of(context).pop();
          },
        ),
        actions: [
          IconButton(
            tooltip: _musicOn ? 'Music on' : 'Music off',
            icon: Icon(_musicOn ? Icons.music_note_rounded : Icons.music_off_rounded),
            onPressed: _toggleMusic,
          ),
          IconButton(
            tooltip: 'Edit timings',
            icon: const Icon(Icons.edit_rounded),
            onPressed: _running ? null : _editTimings,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: kPage.copyWith(top: 8, bottom: 28),
          children: [
            HiveCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 42,
                    decoration: BoxDecoration(
                      color: widget.entry == null
                          ? Hive.primary
                          : Hive.subjectColor(widget.entry!.subject),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.entry?.subject ?? 'Free focus session',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if ((widget.entry?.topic ?? '').isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.entry!.topic,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Hive.muted,
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Pill(
                    label: widget.entry == null
                        ? 'POMODORO'
                        : weekdayNames[widget.entry!.weekday - 1],
                    color: Hive.muted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: ProgressRing(
                percent: progress,
                size: 230,
                stroke: 12,
                color: accent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _onBreak ? 'BREAK' : 'FOCUS',
                      style: TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      clock,
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.4,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_focusedMinutes} min focused',
                      style: const TextStyle(color: Hive.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            HiveCard(
              color: Hive.mint.withValues(alpha: 0.07),
              borderColor: Hive.mint.withValues(alpha: 0.28),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Hive.mint, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _canSave
                          ? 'Saving now earns +${focusPointsFor(_focusedMinutes)} points. '
                              'The award is capped at 4 focused hours a day.'
                          : 'Focus for ${_minSavedMinutes - _focusedMinutes} more '
                              'minute${_minSavedMinutes - _focusedMinutes == 1 ? '' : 's'} to save this session.',
                      style: const TextStyle(fontSize: 11.5, height: 1.45, color: Hive.muted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            HiveCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  _SetupRow(
                    icon: Icons.do_not_disturb_on_rounded,
                    color: Hive.pink,
                    title: 'Do Not Disturb',
                    value: _dndOn
                        ? 'On'
                        : FocusNative.isAndroid
                            ? 'Turns on with the timer'
                            : 'Android only',
                  ),
                  const Divider(height: 1),
                  const _SetupRow(
                    icon: Icons.brightness_high_rounded,
                    color: Hive.gold,
                    title: 'Screen stays on',
                    value: 'Always while focusing',
                  ),
                  const Divider(height: 1),
                  _SetupRow(
                    icon: Icons.music_note_rounded,
                    color: Hive.primary,
                    title: 'Background music',
                    trailing: Switch(
                      value: _musicOn,
                      onChanged: (_) => _toggleMusic(),
                    ),
                  ),
                  const Divider(height: 1),
                  _SetupRow(
                    icon: Icons.apps_rounded,
                    color: Hive.mint,
                    title: 'Allowed apps',
                    value: allowed == 0
                        ? 'None chosen'
                        : '$allowed chosen · tap to change',
                    onTap: _chooseApps,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                _RoundButton(
                  icon: Icons.refresh_rounded,
                  onTap: _focusedSeconds == 0 && !_running ? null : _reset,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _toggle,
                    icon: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    label: Text(_running ? 'Pause' : 'Start'),
                  ),
                ),
                const SizedBox(width: 14),
                _RoundButton(
                  icon: Icons.check_rounded,
                  highlight: _canSave,
                  onTap: _canSave && !_saving ? _save : null,
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'The timer keeps counting when you leave the app. Screen time '
              'in your allowed apps is not counted as distraction.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupRow extends StatelessWidget {
  const _SetupRow({
    required this.icon,
    required this.color,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                if (value != null) ...[
                  const SizedBox(height: 1),
                  Text(value!, style: const TextStyle(color: Hive.muted, fontSize: 10.5)),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (onTap != null)
            const Icon(Icons.chevron_right, size: 18, color: Hive.muted),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: row,
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = !enabled
        ? Hive.line
        : highlight
            ? Hive.mint
            : Hive.text;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: highlight && enabled ? Hive.mint.withValues(alpha: 0.14) : Hive.surface,
          border: Border.all(
            color: highlight && enabled ? Hive.mint.withValues(alpha: 0.5) : Hive.line,
          ),
        ),
        child: Icon(icon, size: 24, color: color),
      ),
    );
  }
}
