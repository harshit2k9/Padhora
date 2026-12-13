import 'dart:io';

import 'package:flutter/services.dart';

/// An installed app the student can allow during focus mode.
class DeviceApp {
  const DeviceApp({required this.package, required this.label});

  final String package;
  final String label;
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

  static Future<void> startMusic() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod('startMusic');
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

  static int _intOf(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }
}
