package com.example.focus_app

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import java.util.Calendar

class FocusAccessibilityService : AccessibilityService() {
    companion object {
        private const val TAG = "SokinFokusA11y"
        private const val DEBOUNCE_MS = 850L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var lastBlockedAtMillis: Long = 0L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return

        val pkg = event.packageName?.toString() ?: return
        if (pkg.isEmpty() || pkg == packageName) return

        val now = System.currentTimeMillis()
        if (now - lastBlockedAtMillis < DEBOUNCE_MS) return

        val prefs = getSharedPreferences(FocusBlockerService.PREFS_NAME, Context.MODE_PRIVATE)
        val manualPackages = prefs.getStringSet(FocusBlockerService.KEY_MANUAL_PACKAGES, emptySet()) ?: emptySet()
        val manualEndMillis = prefs.getLong(FocusBlockerService.KEY_MANUAL_END_MILLIS, 0L)
        val manualTitle = prefs.getString(FocusBlockerService.KEY_MANUAL_TITLE, "Fokus sessiyasi") ?: "Fokus sessiyasi"

        val scheduleEnabled = prefs.getBoolean(FocusBlockerService.KEY_SCHEDULE_ENABLED, false)
        val scheduleStart = prefs.getInt(FocusBlockerService.KEY_SCHEDULE_START, 9 * 60)
        val scheduleEnd = prefs.getInt(FocusBlockerService.KEY_SCHEDULE_END, 11 * 60)
        val schedulePackages = prefs.getStringSet(FocusBlockerService.KEY_SCHEDULE_PACKAGES, emptySet()) ?: emptySet()

        val manualActive = manualEndMillis > now && manualPackages.isNotEmpty()
        val scheduleActive = scheduleEnabled && schedulePackages.isNotEmpty() && isWithinScheduleWindow(scheduleStart, scheduleEnd)

        val activePackages = buildSet {
            if (manualActive) addAll(manualPackages)
            if (scheduleActive) addAll(schedulePackages)
        }

        if (!activePackages.contains(pkg)) return

        lastBlockedAtMillis = now
        val currentAttempts = prefs.getInt(FocusBlockerService.KEY_BLOCKED_ATTEMPTS, 0)
        prefs.edit().putInt(FocusBlockerService.KEY_BLOCKED_ATTEMPTS, currentAttempts + 1).apply()

        val activeTitle = if (manualActive) {
            manualTitle
        } else {
            "Jadval qalqoni (${formatMinutes(scheduleStart)} – ${formatMinutes(scheduleEnd)})"
        }
        val remainingMinutes = if (manualActive) {
            ((manualEndMillis - now) / 60000L).coerceAtLeast(1L).toInt()
        } else {
            minutesUntilScheduleEnds(scheduleEnd)
        }

        Log.i(TAG, "Blocking $pkg via AccessibilityService ($activeTitle)")
        performGlobalAction(GLOBAL_ACTION_HOME)

        handler.postDelayed(
            {
                val shieldIntent = Intent(this, FocusShieldActivity::class.java).apply {
                    addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    )
                    putExtra(FocusShieldActivity.EXTRA_BLOCKED_PACKAGE, pkg)
                    putExtra(FocusShieldActivity.EXTRA_TASK_TITLE, activeTitle)
                    putExtra(FocusShieldActivity.EXTRA_REMAINING_MINUTES, remainingMinutes)
                }
                try {
                    startActivity(shieldIntent)
                } catch (e: Exception) {
                    Log.w(TAG, "Could not launch FocusShieldActivity", e)
                }
            },
            120L,
        )
    }

    override fun onInterrupt() {
        handler.removeCallbacksAndMessages(null)
    }

    private fun isWithinScheduleWindow(startMinutes: Int, endMinutes: Int): Boolean {
        val cal = Calendar.getInstance()
        val currentMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        return if (startMinutes <= endMinutes) {
            currentMinutes in startMinutes until endMinutes
        } else {
            currentMinutes >= startMinutes || currentMinutes < endMinutes
        }
    }

    private fun minutesUntilScheduleEnds(endMinutes: Int): Int {
        val cal = Calendar.getInstance()
        val currentMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val diff = if (endMinutes > currentMinutes) {
            endMinutes - currentMinutes
        } else {
            (24 * 60 - currentMinutes) + endMinutes
        }
        return diff.coerceAtLeast(1)
    }

    private fun formatMinutes(totalMinutes: Int): String {
        val h = (totalMinutes / 60).toString().padStart(2, '0')
        val m = (totalMinutes % 60).toString().padStart(2, '0')
        return "$h:$m"
    }
}
