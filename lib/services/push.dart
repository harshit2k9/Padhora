import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Firebase Cloud Messaging wiring.
///
/// The Android app must ship a `google-services.json` and apply the Gradle
/// plugin (see README) before push works. Every call here is best-effort so a
/// project without Firebase configured still runs normally.
class PushService {
  static bool _ready = false;

  static Future<String?> init() async {
    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      _ready = true;
      return await messaging.getToken();
    } catch (e) {
      debugPrint('Push disabled: $e');
      return null;
    }
  }

  static bool get available => _ready;

  /// Stores the device token for the signed-in student (RLS keeps it private).
  static Future<void> registerToken(SupabaseClient client, String userId) async {
    if (!_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await client.from('user_push_tokens').upsert({
        'token': token,
        'user_id': userId,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (e) {
      debugPrint('Push token not saved: $e');
    }
  }

  /// Fires when the token rotates (reinstall, restore, etc.).
  static void onTokenRefresh(SupabaseClient client, String Function() userId) {
    if (!_ready) return;
    try {
      FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
        try {
          await client.from('user_push_tokens').upsert({
            'token': token,
            'user_id': userId(),
            'platform': 'android',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'token');
        } catch (_) {}
      });
    } catch (_) {}
  }

  /// Handles taps on a notification, both from background and terminated
  /// states. [onOpen] receives the notification's `link` value.
  static Future<void> listen({
    required Future<void> Function(String link) onOpen,
  }) async {
    if (!_ready) return;
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final link = message.data['link'];
      if (link is String && link.isNotEmpty) onOpen(link);
    });
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      final link = initial?.data['link'];
      if (link is String && link.isNotEmpty) await onOpen(link);
    } catch (_) {}
  }
}
