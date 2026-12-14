package com.harshit.padhora

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Keys shared by the focus service, the app blocker and MainActivity. */
internal object FocusPrefs {
    const val FILE = "padhora_focus"
    const val KEY_BLOCKING = "blocking"
    const val KEY_ALLOWED = "allowed_packages"
    const val KEY_SESSION_ACTIVE = "session_active"
    const val KEY_DND_SET = "dnd_set_by_app"
    const val KEY_STOP_REQUESTED = "stop_requested"

    fun get(context: Context): SharedPreferences =
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
}

/**
 * Runs for the whole focus session so Android does not kill the timer, the
 * music or the app blocker when the student leaves Padhora. The timer itself
 * lives in Dart and counts wall-clock time; this service only holds the
 * process up and shows an ongoing notification with a Stop action.
 */
class PadhoraFocusService : Service() {
    companion object {
        const val EXTRA_END_AT = "end_at"
        const val EXTRA_LABEL = "label"
        const val ACTION_STOP = "com.harshit.padhora.FOCUS_STOP"
        private const val CHANNEL_ID = "padhora_focus"
        private const val NOTIFICATION_ID = 4107
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            FocusPrefs.get(this).edit()
                .putBoolean(FocusPrefs.KEY_STOP_REQUESTED, true)
                .apply()
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        val endAt = intent?.getLongExtra(EXTRA_END_AT, 0L) ?: 0L
        val label = intent?.getStringExtra(EXTRA_LABEL) ?: "Focus session"
        FocusPrefs.get(this).edit()
            .putBoolean(FocusPrefs.KEY_SESSION_ACTIVE, true)
            .apply()
        startForeground(NOTIFICATION_ID, buildNotification(label, endAt))
        return START_STICKY
    }

    override fun onDestroy() {
        FocusPrefs.get(this).edit()
            .putBoolean(FocusPrefs.KEY_SESSION_ACTIVE, false)
            .apply()
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun buildNotification(label: String, endAt: Long): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Focus session",
                NotificationManager.IMPORTANCE_LOW
            )
            channel.description = "Shows the running focus timer."
            channel.setShowBadge(false)
            manager.createNotificationChannel(channel)
        }

        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE
        )
        val stopSession = PendingIntent.getService(
            this,
            1,
            Intent(this, PadhoraFocusService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE
        )
        val until = if (endAt > 0) {
            SimpleDateFormat("h:mm a", Locale.getDefault()).format(Date(endAt))
        } else {
            ""
        }
        val text = if (until.isEmpty()) {
            "Timer running · other apps stay closed"
        } else {
            "Until $until · other apps stay closed"
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val stopIcon = Icon.createWithResource(this, R.mipmap.ic_launcher)
        return builder
            .setContentTitle(label)
            .setContentText(text)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp)
            .addAction(Notification.Action.Builder(stopIcon, "Stop", stopSession).build())
            .build()
    }
}
