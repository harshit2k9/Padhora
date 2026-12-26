import 'dart:io';

import 'package:flutter/services.dart';

/// An installed app the student can allow during focus mode.
class DeviceApp {
  const DeviceApp({required this.package, required this.label});

  final String package;
  final String label;
}

/// One day of app usage, used by the weekly screen-time trend.
class DayUsage {
  const DayUsage({required this.day, required this.apps});

  final DateTime day;
  final List<AppUsage> apps;

  int get totalMinutes => apps.fold<int>(0, (sum, a) => sum + a.minutes);
}

/// How long one app was in the foreground today.
class AppUsage {
  const AppUsage({
    required this.package,
    required this.label,
    required this.minutes,
  });

  final String package;
  final String label;
  final int minutes;
}

/// Native helpers for focus mode and screen time: keep the screen awake,
/// switch Do Not Disturb, play the ambient loop and read Android usage stats.
/// Every call is a no-op on other platforms.
class FocusNative {
  FocusNative._();

  static const _channel = MethodChannel('padhora/focus');

  static bool get isAndroid => Platform.isAndroid;

  static Future<void> setKeepScreenOn(bool on) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'on': on});
    } catch (_) {}
  }

  static Future<bool> dndGranted() async {
    if (!isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('dndGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestDndAccess() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('requestDndAccess');
    } catch (_) {}
  }

  static Future<bool> setDnd(bool on) async {
    if (!isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('setDnd', {'on': on}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Plays a looping focus track. [track] is calm, lofi or rain.
  static Future<bool> startMusic({String track = 'calm', double volume = 0.85}) async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'startMusic',
            {'track': track, 'volume': volume},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setMusicVolume(double volume) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('setMusicVolume', {'volume': volume});
    } catch (_) {}
  }

  static Future<void> stopMusic() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('stopMusic');
    } catch (_) {}
  }

  static Future<bool> usageAccessGranted() async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('usageAccessGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestUsageAccess() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('requestUsageAccess');
    } catch (_) {}
  }

  /// Apps with a launcher icon, so the allow-list only shows real apps.
  static Future<List<DeviceApp>> installedApps() async {
    if (!isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('installedApps');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((m) => DeviceApp(
                package: '${m['package'] ?? ''}',
                label: '${m['label'] ?? m['package'] ?? ''}',
              ))
          .where((a) => a.package.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Foreground minutes per app since midnight, longest first.
  static Future<List<AppUsage>> usageToday() async {
    if (!isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('appUsageToday');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((m) => AppUsage(
                package: '${m['package'] ?? ''}',
                label: '${m['label'] ?? m['package'] ?? ''}',
                minutes: _intOf(m['minutes']),
              ))
          .where((a) => a.package.isNotEmpty && a.minutes > 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Foreground minutes per app for each of the last [days] days, oldest first.
  static Future<List<DayUsage>> usageDaily({int days = 7}) async {
    if (!isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'usageDaily',
        {'days': days},
      );
      if (raw == null) return const [];
      return raw.whereType<Map>().map((m) {
        final apps = (m['apps'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((a) => AppUsage(
                  package: '${a['package'] ?? ''}',
                  label: '${a['label'] ?? a['package'] ?? ''}',
                  minutes: _intOf(a['minutes']),
                ))
            .where((a) => a.package.isNotEmpty && a.minutes > 0)
            .toList();
        return DayUsage(
          day: DateTime.fromMillisecondsSinceEpoch(_intOf(m['day'])),
          apps: apps,
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// True when Padhora can read which app is in front (usage access).
  /// The focus guard uses usage stats, not an accessibility service.
  static Future<bool> blockingGranted() async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('blockingGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the usage access page where the focus guard is turned on.
  static Future<void> requestBlockingAccess() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('requestBlockingAccess');
    } catch (_) {}
  }

  /// Starts or stops the focus guard reminders for apps not in [allowed].
  static Future<void> setBlocking(bool on, Set<String> allowed) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('setBlocking', {
        'on': on,
        'packages': allowed.toList(),
      });
    } catch (_) {}
  }

  /// Starts the foreground service that keeps the session and guard alive.
  static Future<void> startFocusService(DateTime endAt, String label) async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('startFocusService', {
        'endAt': endAt.millisecondsSinceEpoch,
        'label': label,
      });
    } catch (_) {}
  }

  static Future<void> stopFocusService() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('stopFocusService');
    } catch (_) {}
  }

  /// True once when the student taps Stop in the focus notification.
  static Future<bool> takeStopRequest() async {
    if (!isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('takeStopRequest') ?? false;
    } catch (_) {
      return false;
    }
  }

  static int _intOf(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }
}
