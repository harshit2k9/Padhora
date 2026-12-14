package com.harshit.padhora

import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

class MainActivity : FlutterActivity() {
    private val channelName = "padhora/focus"
    private var music: MediaPlayer? = null
    private var musicTrack: String? = null
    private var musicVolume = 0.85f

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        restoreDndIfStale()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepScreenOn" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    "dndGranted" -> {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(nm.isNotificationPolicyAccessGranted)
                    }
                    "requestDndAccess" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                        }
                        result.success(null)
                    }
                    "setDnd" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        if (nm.isNotificationPolicyAccessGranted) {
                            nm.setInterruptionFilter(
                                if (on) NotificationManager.INTERRUPTION_FILTER_NONE
                                else NotificationManager.INTERRUPTION_FILTER_ALL
                            )
                            // Remember that Padhora changed DND, so a killed
                            // app can put the phone back on the next launch.
                            FocusPrefs.get(this).edit()
                                .putBoolean(FocusPrefs.KEY_DND_SET, on)
                                .apply()
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    "startMusic" -> {
                        val track = call.argument<String>("track")
                        val volume = call.argument<Double>("volume")?.toFloat() ?: 0.85f
                        result.success(startMusic(track, volume))
                    }
                    "setMusicVolume" -> {
                        setMusicVolume(call.argument<Double>("volume")?.toFloat() ?: 0.85f)
                        result.success(null)
                    }
                    "stopMusic" -> {
                        try {
                            music?.pause()
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "usageAccessGranted" -> result.success(hasUsageAccess())
                    "requestUsageAccess" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "installedApps" -> result.success(installedApps())
                    "appUsageToday" -> result.success(appUsageToday())
                    "usageDaily" -> {
                        val days = call.argument<Int>("days") ?: 7
                        result.success(usageDaily(days))
                    }
                    "blockingGranted" -> result.success(isBlockingServiceEnabled())
                    "requestBlockingAccess" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "setBlocking" -> {
                        val on = call.argument<Boolean>("on") ?: false
                        val packages = call.argument<List<String>>("packages") ?: emptyList()
                        FocusPrefs.get(this).edit()
                            .putBoolean(FocusPrefs.KEY_BLOCKING, on)
                            .putStringSet(FocusPrefs.KEY_ALLOWED, packages.toSet())
                            .apply()
                        result.success(null)
                    }
                    "startFocusService" -> {
                        val endAt = call.argument<Long>("endAt") ?: 0L
                        val label = call.argument<String>("label") ?: "Focus session"
                        val intent = Intent(this, PadhoraFocusService::class.java)
                            .putExtra(PadhoraFocusService.EXTRA_END_AT, endAt)
                            .putExtra(PadhoraFocusService.EXTRA_LABEL, label)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(null)
                    }
                    "stopFocusService" -> {
                        stopService(Intent(this, PadhoraFocusService::class.java))
                        FocusPrefs.get(this).edit()
                            .putBoolean(FocusPrefs.KEY_SESSION_ACTIVE, false)
                            .apply()
                        result.success(null)
                    }
                    "takeStopRequest" -> {
                        val prefs = FocusPrefs.get(this)
                        val asked = prefs.getBoolean(FocusPrefs.KEY_STOP_REQUESTED, false)
                        if (asked) {
                            prefs.edit().putBoolean(FocusPrefs.KEY_STOP_REQUESTED, false).apply()
                        }
                        result.success(asked)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Loops one of the CC0 focus tracks. The track keys are the same names
     * used by the Flutter side: calm, lofi and rain.
     */
    private fun startMusic(track: String?, volume: Float): Boolean {
        return try {
            val wanted = when (track) {
                "lofi", "rain" -> track
                else -> "calm"
            }
            if (music == null || musicTrack != wanted) {
                music?.release()
                music = null
                val player = MediaPlayer()
                player.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                val res = when (wanted) {
                    "lofi" -> R.raw.focus_lofi
                    "rain" -> R.raw.focus_rain
                    else -> R.raw.focus_calm
                }
                resources.openRawResourceFd(res).use { fd ->
                    player.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                }
                player.isLooping = true
                player.prepare()
                music = player
                musicTrack = wanted
            }
            musicVolume = volume.coerceIn(0f, 1f)
            music?.setVolume(musicVolume, musicVolume)
            music?.start()
            music != null
        } catch (_: Exception) {
            music?.release()
            music = null
            musicTrack = null
            false
        }
    }

    private fun setMusicVolume(volume: Float) {
        musicVolume = volume.coerceIn(0f, 1f)
        try {
            music?.setVolume(musicVolume, musicVolume)
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        try {
            music?.release()
        } catch (_: Exception) {
        }
        music = null
        super.onDestroy()
    }

    /** True when the student turned on Padhora's app-blocking service. */
    private fun isBlockingServiceEnabled(): Boolean {
        return try {
            val enabled = Settings.Secure.getString(
                contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            ) ?: return false
            val target = ComponentName(this, FocusBlockService::class.java).flattenToString()
            enabled.split(':').any { it.equals(target, ignoreCase = true) }
        } catch (_: Exception) {
            false
        }
    }

    /**
     * A killed app can leave Do Not Disturb on. When no focus session is
     * running, put the phone back the way the student had it.
     */
    private fun restoreDndIfStale() {
        val prefs = FocusPrefs.get(this)
        if (!prefs.getBoolean(FocusPrefs.KEY_DND_SET, false)) return
        if (prefs.getBoolean(FocusPrefs.KEY_SESSION_ACTIVE, false)) return
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.isNotificationPolicyAccessGranted) {
                nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALL)
            }
        } catch (_: Exception) {
        }
        prefs.edit().putBoolean(FocusPrefs.KEY_DND_SET, false).apply()
    }

    private fun hasUsageAccess(): Boolean {
        return try {
            val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            } else {
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    /** Apps with a launcher icon, sorted by name. */
    @Suppress("DEPRECATION")
    private fun installedApps(): List<Map<String, Any>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            pm.queryIntentActivities(intent, 0)
        }
        val seen = HashSet<String>()
        val apps = ArrayList<Map<String, Any>>()
        for (info in resolved) {
            val appInfo = info.activityInfo.applicationInfo
            val pkg = appInfo.packageName
            if (pkg == packageName || !seen.add(pkg)) continue
            val label = try {
                pm.getApplicationLabel(appInfo).toString()
            } catch (_: Exception) {
                pkg
            }
            apps.add(mapOf("package" to pkg, "label" to label))
        }
        apps.sortBy { (it["label"] as String).lowercase() }
        return apps
    }

    /** Foreground minutes per app since local midnight. */
    @Suppress("DEPRECATION")
    private fun appUsageToday(): List<Map<String, Any>> {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val start = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val now = System.currentTimeMillis()
        val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, now)
            ?: return emptyList()
        val totals = HashMap<String, Long>()
        for (stat in stats) {
            if (stat.totalTimeInForeground > 0) {
                totals[stat.packageName] = (totals[stat.packageName] ?: 0L) + stat.totalTimeInForeground
            }
        }
        val pm = packageManager
        val out = ArrayList<Map<String, Any>>()
        for ((pkg, ms) in totals) {
            val minutes = (ms / 60000L).toInt()
            if (minutes <= 0) continue
            val label = try {
                pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
            } catch (_: Exception) {
                pkg
            }
            out.add(mapOf("package" to pkg, "label" to label, "minutes" to minutes))
        }
        out.sortByDescending { it["minutes"] as Int }
        return out
    }

    /** Foreground minutes per app for each of the last [days] days. */
    @Suppress("DEPRECATION")
    private fun usageDaily(days: Int): List<Map<String, Any>> {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val count = days.coerceIn(1, 31)
        val base = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val pm = packageManager
        val out = ArrayList<Map<String, Any>>()
        for (i in count - 1 downTo 0) {
            val dayCal = base.clone() as Calendar
            dayCal.add(Calendar.DAY_OF_YEAR, -i)
            val start = dayCal.timeInMillis
            val end = if (i == 0) {
                System.currentTimeMillis()
            } else {
                start + 24L * 60L * 60L * 1000L
            }
            val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, end)
                ?: continue
            val totals = HashMap<String, Long>()
            for (stat in stats) {
                if (stat.lastTimeUsed < start) continue
                if (stat.totalTimeInForeground > 0) {
                    totals[stat.packageName] =
                        (totals[stat.packageName] ?: 0L) + stat.totalTimeInForeground
                }
            }
            val apps = ArrayList<Map<String, Any>>()
            for ((pkg, ms) in totals) {
                val minutes = (ms / 60000L).toInt()
                if (minutes <= 0) continue
                val label = try {
                    pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
                } catch (_: Exception) {
                    pkg
                }
                apps.add(mapOf("package" to pkg, "label" to label, "minutes" to minutes))
            }
            apps.sortByDescending { it["minutes"] as Int }
            out.add(mapOf("day" to start, "apps" to apps))
        }
        return out
    }
}
