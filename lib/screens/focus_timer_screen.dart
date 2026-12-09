import 'dart:async';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// 25-minute focus blocks with 5-minute breaks. Only foreground time counts:
/// leaving the app pauses the timer, so the minutes logged are real focus
/// minutes. Points are calculated by the database from those minutes.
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
  bool _pausedBySystem = false;
  bool _dndEnabled = false;
  bool _keepScreenOn = true;

  int get _focusedMinutes => _focusedSeconds ~/ 60;
  bool get _canSave => _focusedMinutes >= _minSavedMinutes;

  static const _channel = MethodChannel('padhora/focus');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _secondsLeft = _focusSeconds;
  }

  Future<void> _setKeepScreenOn(bool on) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'on': on});
    } catch (_) {}
  }

  Future<bool> _dndGranted() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('dndGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _requestDndAccess() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('requestDndAccess');
    } catch (_) {}
  }

  Future<bool> _setDnd(bool on) async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('setDnd', {'on': on}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    unawaited(_setKeepScreenOn(false));
    if (_dndEnabled) unawaited(_setDnd(false));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _running) {
      _pause();
      _pausedBySystem = true;
    } else if (state == AppLifecycleState.resumed && _pausedBySystem) {
      _pausedBySystem = false;
      if (mounted) showToast(context, 'Timer paused while you were away');
    }
  }

  void _start() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    setState(() => _running = true);
    if (_keepScreenOn) unawaited(_setKeepScreenOn(true));
    if (_dndEnabled) unawaited(_setDnd(true));
  }

  void _pause() {
    _ticker?.cancel();
    _ticker = null;
    if (mounted) setState(() => _running = false);
    unawaited(_setKeepScreenOn(false));
    if (_dndEnabled) unawaited(_setDnd(false));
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

  Future<void> _toggleDnd() async {
    if (!_dndEnabled) {
      final granted = await _dndGranted();
      if (!granted) {
        await _requestDndAccess();
        final nowGranted = await _dndGranted();
        if (!nowGranted) {
          if (mounted) showToast(context, 'Allow Do Not Disturb access in settings first.', isError: true);
          return;
        }
      }
    }
    setState(() => _dndEnabled = !_dndEnabled);
    if (_dndEnabled && _running) {
      final ok = await _setDnd(true);
      if (!ok && mounted) {
        setState(() => _dndEnabled = false);
        showToast(context, 'Could not enable DND.', isError: true);
      }
    } else if (!_dndEnabled && _running) {
      await _setDnd(false);
    }
  }

  void _tick() {
    if (_secondsLeft > 1) {
      setState(() {
        _secondsLeft--;
        if (!_onBreak) _focusedSeconds++;
      });
      return;
    }
    final finishedBreak = _onBreak;
    setState(() {
      _onBreak = !_onBreak;
      _secondsLeft = _onBreak ? _breakSeconds : _focusSeconds;
    });
    if (mounted) {
      showToast(
        context,
        finishedBreak
            ? 'Break over · back to focus'
            : 'Block done · take a 5 min break',
      );
    }
  }

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    final state = HiveScope.of(context);
    _pause();
    unawaited(_setKeepScreenOn(false));
    if (_dndEnabled) unawaited(_setDnd(false));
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
    final accent = _onBreak ? Hive.mint : Hive.primary;
    final total = _onBreak ? _breakSeconds : _focusSeconds;
    final progress = ((total - _secondsLeft) / total * 100).round();
    final minutes = _secondsLeft ~/ 60;
    final seconds = _secondsLeft % 60;
    final clock =
        '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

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
            tooltip: 'Edit timings',
            icon: const Icon(Icons.edit_rounded),
            onPressed: _running ? null : _editTimings,
          ),
          IconButton(
            tooltip: _dndEnabled ? 'DND on' : 'DND off',
            icon: Icon(_dndEnabled ? Icons.do_not_disturb_on : Icons.do_not_disturb_off),
            onPressed: _toggleDnd,
          ),
          IconButton(
            tooltip: _keepScreenOn ? 'Screen stays on' : 'Screen may sleep',
            icon: Icon(_keepScreenOn ? Icons.brightness_high_rounded : Icons.brightness_auto_rounded),
            onPressed: () => setState(() => _keepScreenOn = !_keepScreenOn),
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
            const SizedBox(height: 26),
            Center(
              child: ProgressRing(
                percent: progress,
                size: 248,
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
                        fontSize: 46,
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
            const SizedBox(height: 24),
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
              'The timer pauses when you leave the app, so only time spent '
              'with Padhora open is counted.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Hive.muted, fontSize: 10.5, height: 1.5),
            ),
          ],
        ),
      ),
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
