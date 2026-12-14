package com.harshit.padhora

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.accessibility.AccessibilityEvent
import android.widget.Toast

/**
 * Closes apps that are not on the focus allow-list while a session runs.
 * The student turns this on once in Android settings. Padhora only looks at
 * which app came to the front; it never reads screen content.
 */
class FocusBlockService : AccessibilityService() {
    private var launchers: Set<String> = emptySet()

    override fun onServiceConnected() {
        super.onServiceConnected()
        launchers = homePackages()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val e = event ?: return
        if (e.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = e.packageName?.toString() ?: return
        if (pkg.isEmpty() || pkg == packageName) return

        val prefs = FocusPrefs.get(this)
        if (!prefs.getBoolean(FocusPrefs.KEY_BLOCKING, false)) return
        if (isAllowed(pkg, prefs)) return

        val label = try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            pkg
        }
        Toast.makeText(
            this,
            "$label is closed during focus. Stay on the session.",
            Toast.LENGTH_SHORT
        ).show()
        performGlobalAction(GLOBAL_ACTION_HOME)
    }

    override fun onInterrupt() {}

    private fun isAllowed(pkg: String, prefs: android.content.SharedPreferences): Boolean {
        if (pkg == "com.android.systemui" || pkg == "android") return true
        if (launchers.contains(pkg)) return true
        // The permission screen and settings must stay reachable, or the
        // student cannot undo a mistake.
        if (pkg == "com.android.settings") return true
        val allowed = prefs.getStringSet(FocusPrefs.KEY_ALLOWED, emptySet()) ?: emptySet()
        if (allowed.contains(pkg)) return true
        // Never close the keyboard or the app that is running this service.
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
}
