package com.harshit.padhora

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Keys shared by the focus service, the focus guard and MainActivity. */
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
 * music or the focus guard when the student leaves Padhora.
 *
 * The focus guard reads only which app came to the front, using Android
 * usage stats. It never uses an accessibility service, so banking and
 * payment apps do not block payments. When a distracting app opens, Padhora
 * sends a reminder notification and tries to bring the session back.
 */
class PadhoraFocusService : Service() {
    companion object {
        const val EXTRA_END_AT = "end_at"
        const val EXTRA_LABEL = "label"
        const val ACTION_STOP = "com.harshit.padhora.FOCUS_STOP"
        private const val CHANNEL_ID = "padhora_focus"
        private const val GUARD_CHANNEL_ID = "padhora_focus_guard"
        private const val NOTIFICATION_ID = 4107
        private const val GUARD_NOTIFICATION_ID = 4108
    }

    private val handler = Handler(Looper.getMainLooper())
    private var lastWarnedPackage: String? = null
    private var lastWarnAt = 0L
    private var launchers: Set<String> = emptySet()

    private val guardRunnable = object : Runnable {
        override fun run() {
            checkForegroundApp()
            handler.postDelayed(this, 1500L)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        launchers = homePackages()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            recordStopTitle()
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
        handler.removeCallbacks(guardRunnable)
        handler.postDelayed(guardRunnable, 1500L)
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(guardRunnable)
        FocusPrefs.get(this).edit()
            .putBoolean(FocusPrefs.KEY_SESSION_ACTIVE, false)
            .apply()
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun recordStopTitle() {
        FocusPrefs.get(this).edit()
            .putBoolean(FocusPrefs.KEY_STOP_REQUESTED, true)
            .apply()
    }

    private fun checkForegroundApp() {
        val prefs = FocusPrefs.get(this)
        if (!prefs.getBoolean(FocusPrefs.KEY_SESSION_ACTIVE, false)) return
        if (!prefs.getBoolean(FocusPrefs.KEY_BLOCKING, false)) return
        val pkg = currentForegroundPackage() ?: return
        if (pkg == packageName || isAllowed(pkg, prefs)) {
            lastWarnedPackage = null
            return
        }
        val now = System.currentTimeMillis()
        // One reminder per distraction, at most once every 20 seconds.
        if (pkg == lastWarnedPackage && now - lastWarnAt < 20_000L) return
        lastWarnedPackage = pkg
        lastWarnAt = now
        val label = try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            pkg
        }
        showGuardNotification(label)
        // Try to bring Padhora back. Android may ignore this on newer
        // versions; the reminder notification still works.
        try {
            val back = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            startActivity(back)
        } catch (_: Exception) {
        }
    }

    private fun currentForegroundPackage(): String? {
        return try {
            val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val now = System.currentTimeMillis()
            val events: UsageEvents = usm.queryEvents(now - 60_000L, now)
            var latest: String? = null
            val event = UsageEvents.Event()
            val resumedType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                UsageEvents.Event.ACTIVITY_RESUMED
            } else {
                @Suppress("DEPRECATION")
                UsageEvents.Event.MOVE_TO_FOREGROUND
            }
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                if (event.eventType == resumedType) {
                    latest = event.packageName
                }
            }
            latest
        } catch (_: Exception) {
            null
        }
    }

    private fun isAllowed(pkg: String, prefs: SharedPreferences): Boolean {
        if (pkg == "com.android.systemui" || pkg == "android") return true
        if (launchers.contains(pkg)) return true
        if (pkg == "com.android.settings") return true
        val allowed = prefs.getStringSet(FocusPrefs.KEY_ALLOWED, emptySet()) ?: emptySet()
        if (allowed.contains(pkg)) return true
        return isInputMethod(pkg)
    }

    private fun isInputMethod(pkg: String): Boolean {
        return try {
            val imm = getSystemService(INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager
            imm.enabledInputMethodList.any { it.packageName == pkg }
        } catch (_: Exception) {
            false
        }
    }

    private fun homePackages(): Set<String> {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(intent, 0)
        }
        val out = HashSet<String>()
        for (info in list) {
            info.activityInfo?.applicationInfo?.packageName?.let { out.add(it) }
        }
        return out
    }

    private fun showGuardNotification(appLabel: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                GUARD_CHANNEL_ID,
                "Focus reminders",
                NotificationManager.IMPORTANCE_HIGH
            )
            channel.description = "Reminds you to return to your focus session."
            manager.createNotificationChannel(channel)
        }
        val openApp = PendingIntent.getActivity(
            this,
            2,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, GUARD_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val note = builder
            .setContentTitle("Back to focus")
            .setContentText("$appLabel is not on your study list. Return to Padhora.")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setAutoCancel(true)
            .setContentIntent(openApp)
            .build()
        try {
            manager.notify(GUARD_NOTIFICATION_ID, note)
        } catch (_: Exception) {
        }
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
            "Timer running · focus guard on"
        } else {
            "Until $until · focus guard on"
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
