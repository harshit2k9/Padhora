package com.harshit.padhora

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * "Today" widget: shows the next class/study block and offers a one-tap
 * "Mark present" action backed by the Dart background callback.
 */
class TodayWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val section = widgetData.getString("section_name", "Padhora") ?: "Padhora"
        val subject = widgetData.getString("next_subject", "No upcoming slot") ?: "No upcoming slot"
        val topic = widgetData.getString("next_topic", "") ?: ""
        val time = widgetData.getString("next_time", "") ?: ""
        val pendingCount = widgetData.getInt("pending_count", 0)
        val pendingSubject = widgetData.getString("pending_subject", "") ?: ""
        val pendingDate = widgetData.getString("pending_date", "") ?: ""

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            views.setTextViewText(R.id.widget_section, section.uppercase())
            views.setTextViewText(R.id.widget_subject, subject)
            views.setTextViewText(R.id.widget_topic, topic)
            views.setTextViewText(R.id.widget_time, time)

            if (pendingCount > 0 && pendingSubject.isNotEmpty()) {
                views.setViewVisibility(R.id.widget_action, View.VISIBLE)
                views.setTextViewText(R.id.widget_action, "Mark $pendingSubject present")
                val uri = Uri.parse(
                    "padhora://mark_present?subject=" + Uri.encode(pendingSubject) +
                        "&date=" + Uri.encode(pendingDate)
                )
                // Runs the Dart callback in the background, even if the app is closed.
                views.setOnClickPendingIntent(
                    R.id.widget_action,
                    HomeWidgetBackgroundIntent.getBroadcast(context, uri)
                )
            } else {
                views.setViewVisibility(R.id.widget_action, View.GONE)
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
