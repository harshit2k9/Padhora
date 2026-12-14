package com.harshit.padhora

import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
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
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    "startMusic" -> {
                        result.success(startMusic())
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
                    else -> result.notImplemented()
                }
            }
    }

    private fun startMusic(): Boolean {
        return try {
            if (music == null) {
                music = MediaPlayer.create(this, R.raw.focus_ambient)
                music?.isLooping = true
                music?.setVolume(0.45f, 0.45f)
            }
            music?.start()
            music != null
        } catch (_: Exception) {
            false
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
}
