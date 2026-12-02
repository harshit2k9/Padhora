import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../supabase_config.dart';

/// Pushes today's next slot into the Android home-screen widget
/// (`TodayWidgetProvider`) and handles its "Mark Present" button.
class HomeWidgetSync {
  static const androidProvider = 'TodayWidgetProvider';

  static Future<void> update({
    required TimetableEntry? next,
    required int pendingAttendance,
    required String pendingSubject,
    required String pendingDate,
    required String sectionName,
  }) async {
    try {
      await HomeWidget.saveWidgetData<String>('next_subject', next?.subject ?? 'Nothing left');
      await HomeWidget.saveWidgetData<String>(
          'next_topic', next == null ? 'Enjoy the break' : next.topic);
      await HomeWidget.saveWidgetData<String>(
          'next_time',
          next == null
              ? ''
              : '${weekdayNames[next.weekday - 1]} · ${fmtMinutes(next.startMin)}');
      await HomeWidget.saveWidgetData<String>('section_name', sectionName);
      await HomeWidget.saveWidgetData<int>('pending_count', pendingAttendance);
      await HomeWidget.saveWidgetData<String>(
          'pending_subject', pendingAttendance > 0 ? pendingSubject : '');
      await HomeWidget.saveWidgetData<String>('pending_date', pendingDate);
      await HomeWidget.updateWidget(
        androidName: androidProvider,
        iOSName: 'TodayWidget',
      );
    } catch (_) {
      // Widgets are Android-only here; other platforms ignore this.
    }
  }

  /// Invoked from the widget button while the app may be closed.
  /// The widget passes `padhora://mark_present?subject=DBMS&date=YYYY-MM-DD`.
  @pragma('vm:entry-point')
  static Future<void> backgroundCallback(Uri? uri) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (uri == null || uri.host != 'mark_present') return;
    final subject = uri.queryParameters['subject'];
    if (subject == null || subject.isEmpty) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        anonKey: SupabaseConfig.publishableKey,
      );
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final day = uri.queryParameters['date'] ?? dayKey(DateTime.now());
      await client.from('attendance').upsert({
        'user_id': user.id,
        'subject': subject,
        'on_date': day,
        'status': 'present',
      }, onConflict: 'user_id,subject,on_date');
      await HomeWidget.saveWidgetData<int>('pending_count', 0);
      await HomeWidget.updateWidget(androidName: androidProvider);
    } catch (e) {
      debugPrint('Widget action failed: $e');
    }
  }
}
