package com.example.focus_app

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Calendar

class FocusAccessibilityService : AccessibilityService() {
    companion object {
        private const val TAG = "SokinFokusA11y"
        private const val WINDOW_STATE_DEBOUNCE_MS = 400L
        private const val CONTENT_DEBOUNCE_MS = 800L
        private const val SHIELD_STICKY_MS = 2500L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var lastBlockedAtMillis: Long = 0L
    private var lastShieldShownAtMillis: Long = 0L
    private var shieldOverlayView: View? = null
    private var shieldTitleView: TextView? = null
    private var shieldDescView: TextView? = null
    private var currentOverlayPackage: String? = null
    private var lastDebugPackage: String? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.i(TAG, "FocusAccessibilityService connected and active")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val eventType = event.eventType
        if (eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }

        val pkg = event.packageName?.toString() ?: return
        if (pkg.isEmpty()) return
        if (pkg != lastDebugPackage && eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            lastDebugPackage = pkg
            Log.d(TAG, "Window changed -> $pkg")
        }
        // Ignore events originating from our own overlay window while shield is displayed.
        if (pkg == packageName) {
            return
        }

        val now = System.currentTimeMillis()
        val prefs = getSharedPreferences(FocusBlockerService.PREFS_NAME, Context.MODE_PRIVATE)
        val manualPackages =
            prefs.getStringSet(FocusBlockerService.KEY_MANUAL_PACKAGES, emptySet())?.toSet()
                ?: emptySet()
        val manualEndMillis = prefs.getLong(FocusBlockerService.KEY_MANUAL_END_MILLIS, 0L)
        val manualTitle =
            prefs.getString(FocusBlockerService.KEY_MANUAL_TITLE, "Fokus sessiyasi")
                ?: "Fokus sessiyasi"

        val scheduleEnabled = prefs.getBoolean(FocusBlockerService.KEY_SCHEDULE_ENABLED, false)
        val scheduleStart = prefs.getInt(FocusBlockerService.KEY_SCHEDULE_START, 9 * 60)
        val scheduleEnd = prefs.getInt(FocusBlockerService.KEY_SCHEDULE_END, 11 * 60)
        val schedulePackages =
            prefs.getStringSet(FocusBlockerService.KEY_SCHEDULE_PACKAGES, emptySet())?.toSet()
                ?: emptySet()

        val manualActive = manualEndMillis > now && manualPackages.isNotEmpty()
        val scheduleActive =
            scheduleEnabled &&
                schedulePackages.isNotEmpty() &&
                isWithinScheduleWindow(scheduleStart, scheduleEnd)

        val activePackages = buildSet {
            if (manualActive) addAll(manualPackages)
            if (scheduleActive) addAll(schedulePackages)
        }

        if (!activePackages.contains(pkg)) {
            if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
                !isTransientSystemUi(pkg) &&
                !pkg.contains("launcher") &&
                !pkg.contains("miui.home") &&
                now - lastShieldShownAtMillis > SHIELD_STICKY_MS
            ) {
                hideAccessibilityShield()
            }
            return
        }

        val debounceMs = if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            WINDOW_STATE_DEBOUNCE_MS
        } else {
            CONTENT_DEBOUNCE_MS
        }
        if (now - lastBlockedAtMillis < debounceMs && shieldOverlayView != null) {
            return
        }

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
        showAccessibilityShield(pkg, activeTitle, remainingMinutes)
        performGlobalAction(GLOBAL_ACTION_HOME)
    }

    private fun isTransientSystemUi(pkg: String): Boolean {
        return pkg == "com.android.systemui" ||
            pkg.contains("inputmethod") ||
            pkg.contains("gboard") ||
            pkg.contains("keyboard")
    }

    private fun showAccessibilityShield(
        blockedPkg: String,
        activeTitle: String,
        remainingMinutes: Int,
    ) {
        val friendlyName = when {
            blockedPkg.contains("instagram") -> "Instagram"
            blockedPkg.contains("musically") ||
                blockedPkg.contains("trill") ||
                blockedPkg.contains("aweme") -> "TikTok"
            blockedPkg.contains("youtube") -> "YouTube"
            blockedPkg.contains("telegram") ||
                blockedPkg.contains("thunderdog") -> "Telegram"
            else -> blockedPkg
        }

        val headlineText = "$friendlyName vaqtincha yopiq"
        val descText = "Hozir \"$activeTitle\" faol.\n" +
            "Qolgan vaqt: taxminan $remainingMinutes daqiqa."

        if (shieldOverlayView != null) {
            lastShieldShownAtMillis = System.currentTimeMillis()
            if (currentOverlayPackage != blockedPkg) {
                currentOverlayPackage = blockedPkg
                shieldTitleView?.text = headlineText
            }
            shieldDescView?.text = descText
            return
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) {
            launchShieldActivityFallback(blockedPkg, activeTitle, remainingMinutes)
            return
        }

        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: run {
            launchShieldActivityFallback(blockedPkg, activeTitle, remainingMinutes)
            return
        }

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F50C1815"))
            setPadding(72, 72, 72, 72)
            isClickable = true
            isFocusable = true
            isFocusableInTouchMode = true
            setOnKeyListener { _, keyCode, keyEvent ->
                if (keyCode == KeyEvent.KEYCODE_BACK && keyEvent.action == KeyEvent.ACTION_UP) {
                    hideAccessibilityShield()
                    performGlobalAction(GLOBAL_ACTION_HOME)
                    true
                } else {
                    false
                }
            }
        }

        val badge = TextView(this).apply {
            text = "FOKUS QALQONI FAOL"
            textSize = 13f
            setTextColor(Color.parseColor("#4FD1B5"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 24)
        }

        val headline = TextView(this).apply {
            text = headlineText
            textSize = 24f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 16)
        }

        val description = TextView(this).apply {
            text = descText
            textSize = 15f
            setTextColor(Color.parseColor("#C6D4CF"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 44)
        }

        val backToAppButton = Button(this).apply {
            text = "Sokin Fokusga qaytish"
            setBackgroundColor(Color.parseColor("#4FD1B5"))
            setTextColor(Color.parseColor("#0C1815"))
            setPadding(40, 28, 40, 28)
            setOnClickListener {
                hideAccessibilityShield()
                val mainIntent = Intent(this@FocusAccessibilityService, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
                try {
                    startActivity(mainIntent)
                } catch (e: Exception) {
                    Log.w(TAG, "Could not launch MainActivity", e)
                }
            }
        }

        val homeButton = Button(this).apply {
            text = "Bosh ekranga chiqish"
            setBackgroundColor(Color.TRANSPARENT)
            setTextColor(Color.parseColor("#9FB4AD"))
            setPadding(24, 24, 24, 24)
            setOnClickListener {
                hideAccessibilityShield()
                performGlobalAction(GLOBAL_ACTION_HOME)
            }
        }

        root.addView(badge)
        root.addView(headline)
        root.addView(description)
        root.addView(backToAppButton)
        root.addView(homeButton)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
        }

        try {
            FocusBlockerService.isAccessibilityShieldVisible = true
            FocusBlockerService.dismissFallbackOverlay()
            wm.addView(root, params)
            root.requestFocus()
            shieldOverlayView = root
            shieldTitleView = headline
            shieldDescView = description
            currentOverlayPackage = blockedPkg
            lastShieldShownAtMillis = System.currentTimeMillis()
        } catch (e: Exception) {
            Log.w(TAG, "TYPE_ACCESSIBILITY_OVERLAY failed, falling back to FocusShieldActivity", e)
            launchShieldActivityFallback(blockedPkg, activeTitle, remainingMinutes)
        }
    }

    private fun hideAccessibilityShield() {
        val view = shieldOverlayView ?: return
        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        try {
            wm?.removeView(view)
        } catch (_: Exception) {
            // View already detached.
        } finally {
            shieldOverlayView = null
            shieldTitleView = null
            shieldDescView = null
            currentOverlayPackage = null
            FocusBlockerService.isAccessibilityShieldVisible = false
        }
    }

    private fun launchShieldActivityFallback(
        blockedPkg: String,
        activeTitle: String,
        remainingMinutes: Int,
    ) {
        handler.postDelayed(
            {
                val shieldIntent = Intent(this, FocusShieldActivity::class.java).apply {
                    addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    )
                    putExtra(FocusShieldActivity.EXTRA_BLOCKED_PACKAGE, blockedPkg)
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
        hideAccessibilityShield()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        hideAccessibilityShield()
        super.onDestroy()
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
