package com.example.focus_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Calendar
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class FocusBlockerService : Service() {
    companion object {
        private const val TAG = "SokinFokusBlocker"

        const val ACTION_START_MANUAL = "uz.sokinfokus.START_MANUAL"
        const val ACTION_STOP_MANUAL = "uz.sokinfokus.STOP_MANUAL"
        const val ACTION_SYNC_SCHEDULE = "uz.sokinfokus.SYNC_SCHEDULE"
        const val ACTION_RESTORE_BOOT = "uz.sokinfokus.RESTORE_BOOT"

        const val PREFS_NAME = "sokin_fokus_native"
        const val KEY_BLOCKED_ATTEMPTS = "blocked_attempts_count"
        const val KEY_SCHEDULE_ENABLED = "schedule_enabled"
        const val KEY_SCHEDULE_START = "schedule_start_minutes"
        const val KEY_SCHEDULE_END = "schedule_end_minutes"
        const val KEY_SCHEDULE_PACKAGES = "schedule_packages"
        const val KEY_MANUAL_PACKAGES = "manual_packages"
        const val KEY_MANUAL_END_MILLIS = "manual_end_millis"
        const val KEY_MANUAL_TITLE = "manual_title"

        const val EXTRA_PACKAGES = "packages"
        const val EXTRA_DURATION_SECONDS = "durationSeconds"
        const val EXTRA_TASK_TITLE = "taskTitle"
        const val EXTRA_SCHEDULE_ENABLED = "scheduleEnabled"
        const val EXTRA_SCHEDULE_START_MINUTES = "scheduleStartMinutes"
        const val EXTRA_SCHEDULE_END_MINUTES = "scheduleEndMinutes"

        private const val CHANNEL_ID = "sokin_fokus_blocker"
        private const val NOTIFICATION_ID = 4041
        private const val ACTIVE_POLL_MS = 700L
        private const val IDLE_SCHEDULE_POLL_MS = 10000L

        @Volatile
        var isAccessibilityShieldVisible: Boolean = false

        @Volatile
        private var activeInstance: FocusBlockerService? = null

        fun dismissFallbackOverlay() {
            val instance = activeInstance ?: return
            instance.mainHandler.post { instance.hideShieldOverlay() }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val monitorExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile
    private var manualPackages: Set<String> = emptySet()

    @Volatile
    private var manualTaskTitle: String = "Fokus sessiyasi"

    @Volatile
    private var manualEndTimeMillis: Long = 0L

    @Volatile
    private var scheduleEnabled: Boolean = false

    @Volatile
    private var scheduleStartMinutes: Int = 9 * 60

    @Volatile
    private var scheduleEndMinutes: Int = 11 * 60

    @Volatile
    private var schedulePackages: Set<String> = emptySet()

    private var isMonitoring: Boolean = false
    private var lastEventQueryMillis: Long = 0L
    private var lastKnownForegroundPackage: String? = null

    private var overlayView: View? = null
    private var overlayTitleView: TextView? = null
    private var overlayDescView: TextView? = null
    private var currentOverlayPackage: String? = null
    private var lastActivityFallbackMillis: Long = 0L

    private val monitorRunnable = object : Runnable {
        override fun run() {
            if (!isMonitoring) return

            val now = System.currentTimeMillis()
            val manualActive = manualEndTimeMillis > now && manualPackages.isNotEmpty()
            if (!manualActive) {
                manualEndTimeMillis = 0L
                manualPackages = emptySet()
            }

            val scheduleActiveNow =
                scheduleEnabled && schedulePackages.isNotEmpty() && isWithinScheduleWindow()

            if (!manualActive && (!scheduleEnabled || schedulePackages.isEmpty())) {
                stopMonitoringAndSelf()
                return
            }

            val activePackages = buildSet {
                if (manualActive) addAll(manualPackages)
                if (scheduleActiveNow) addAll(schedulePackages)
            }

            if (activePackages.isNotEmpty()) {
                val activeTitle = if (manualActive) {
                    manualTaskTitle
                } else {
                    "Jadval qalqoni (${formatMinutes(scheduleStartMinutes)} – ${formatMinutes(scheduleEndMinutes)})"
                }
                val remainingMinutes = if (manualActive) {
                    ((manualEndTimeMillis - now) / 60000L).coerceAtLeast(1L).toInt()
                } else {
                    minutesUntilScheduleEnds()
                }
                monitorExecutor.execute {
                    checkForegroundApp(now, activePackages, activeTitle, remainingMinutes)
                }
                mainHandler.postDelayed(this, ACTIVE_POLL_MS)
            } else {
                hideShieldOverlay()
                mainHandler.postDelayed(this, IDLE_SCHEDULE_POLL_MS)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        activeInstance = this
        restoreState()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            restoreState()
            val hasManual = manualEndTimeMillis > System.currentTimeMillis() && manualPackages.isNotEmpty()
            val hasSchedule = scheduleEnabled && schedulePackages.isNotEmpty()
            if (hasManual || hasSchedule) {
                val label = if (hasSchedule) {
                    "Jadval qalqoni: ${formatMinutes(scheduleStartMinutes)} – ${formatMinutes(scheduleEndMinutes)}"
                } else {
                    "Chalg'ituvchi ilovalar bloklangan"
                }
                ensureMonitoringStarted(label)
            } else {
                stopMonitoringAndSelf()
                return START_NOT_STICKY
            }
            return START_STICKY
        }

        when (intent.action) {
            ACTION_START_MANUAL -> {
                val pkgs = intent.getStringArrayListExtra(EXTRA_PACKAGES) ?: arrayListOf()
                val durationSeconds = intent.getIntExtra(EXTRA_DURATION_SECONDS, 0)
                manualTaskTitle = intent.getStringExtra(EXTRA_TASK_TITLE) ?: "Fokus sessiyasi"
                Log.i(TAG, "ACTION_START_MANUAL pkgs=$pkgs duration=${durationSeconds}s")
                if (pkgs.isNotEmpty() && durationSeconds > 0) {
                    manualPackages = pkgs.toSet()
                    manualEndTimeMillis = System.currentTimeMillis() + (durationSeconds * 1000L)
                    persistState()
                    ensureMonitoringStarted("Chalg'ituvchi ilovalar bloklangan")
                }
            }
            ACTION_STOP_MANUAL -> {
                Log.i(TAG, "ACTION_STOP_MANUAL")
                manualPackages = emptySet()
                manualEndTimeMillis = 0L
                persistState()
                hideShieldOverlay()
                if (!scheduleEnabled || schedulePackages.isEmpty()) {
                    stopMonitoringAndSelf()
                    return START_NOT_STICKY
                }
                updateNotification("Jadval himoyasi kutish rejimida")
            }
            ACTION_SYNC_SCHEDULE -> {
                scheduleEnabled = intent.getBooleanExtra(EXTRA_SCHEDULE_ENABLED, false)
                scheduleStartMinutes = intent.getIntExtra(EXTRA_SCHEDULE_START_MINUTES, 9 * 60)
                scheduleEndMinutes = intent.getIntExtra(EXTRA_SCHEDULE_END_MINUTES, 11 * 60)
                val pkgs = intent.getStringArrayListExtra(EXTRA_PACKAGES) ?: arrayListOf()
                schedulePackages = pkgs.toSet()
                persistState()
                Log.i(TAG, "ACTION_SYNC_SCHEDULE enabled=$scheduleEnabled ${scheduleStartMinutes}-${scheduleEndMinutes} pkgs=$pkgs")

                val hasManual = manualEndTimeMillis > System.currentTimeMillis() && manualPackages.isNotEmpty()
                if (scheduleEnabled && schedulePackages.isNotEmpty()) {
                    ensureMonitoringStarted(
                        "Jadval qalqoni: ${formatMinutes(scheduleStartMinutes)} – ${formatMinutes(scheduleEndMinutes)}",
                    )
                } else if (!hasManual) {
                    stopMonitoringAndSelf()
                    return START_NOT_STICKY
                }
            }
            ACTION_RESTORE_BOOT -> {
                restoreState()
                val hasManual = manualEndTimeMillis > System.currentTimeMillis() && manualPackages.isNotEmpty()
                val hasSchedule = scheduleEnabled && schedulePackages.isNotEmpty()
                if (hasManual || hasSchedule) {
                    val label = if (hasSchedule) {
                        "Jadval qalqoni: ${formatMinutes(scheduleStartMinutes)} – ${formatMinutes(scheduleEndMinutes)}"
                    } else {
                        "Chalg'ituvchi ilovalar bloklangan"
                    }
                    ensureMonitoringStarted(label)
                } else {
                    stopMonitoringAndSelf()
                    return START_NOT_STICKY
                }
            }
        }
        return START_STICKY
    }

    private fun persistState() {
        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_SCHEDULE_ENABLED, scheduleEnabled)
            .putInt(KEY_SCHEDULE_START, scheduleStartMinutes)
            .putInt(KEY_SCHEDULE_END, scheduleEndMinutes)
            .putStringSet(KEY_SCHEDULE_PACKAGES, HashSet(schedulePackages))
            .putStringSet(KEY_MANUAL_PACKAGES, HashSet(manualPackages))
            .putLong(KEY_MANUAL_END_MILLIS, manualEndTimeMillis)
            .putString(KEY_MANUAL_TITLE, manualTaskTitle)
            .apply()
    }

    private fun restoreState() {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        scheduleEnabled = prefs.getBoolean(KEY_SCHEDULE_ENABLED, false)
        scheduleStartMinutes = prefs.getInt(KEY_SCHEDULE_START, 9 * 60)
        scheduleEndMinutes = prefs.getInt(KEY_SCHEDULE_END, 11 * 60)
        schedulePackages = prefs.getStringSet(KEY_SCHEDULE_PACKAGES, emptySet())?.toSet() ?: emptySet()
        manualPackages = prefs.getStringSet(KEY_MANUAL_PACKAGES, emptySet())?.toSet() ?: emptySet()
        manualEndTimeMillis = prefs.getLong(KEY_MANUAL_END_MILLIS, 0L)
        manualTaskTitle = prefs.getString(KEY_MANUAL_TITLE, "Fokus sessiyasi") ?: "Fokus sessiyasi"
    }

    private fun incrementBlockedAttempts() {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val current = prefs.getInt(KEY_BLOCKED_ATTEMPTS, 0)
        prefs.edit().putInt(KEY_BLOCKED_ATTEMPTS, current + 1).apply()
    }

    private fun ensureMonitoringStarted(message: String) {
        startForeground(NOTIFICATION_ID, buildNotification(message))
        mainHandler.removeCallbacks(monitorRunnable)
        isMonitoring = true
        mainHandler.post(monitorRunnable)
    }

    private fun updateNotification(message: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID, buildNotification(message))
    }

    private fun isWithinScheduleWindow(): Boolean {
        val cal = Calendar.getInstance()
        val currentMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        return if (scheduleStartMinutes <= scheduleEndMinutes) {
            currentMinutes in scheduleStartMinutes until scheduleEndMinutes
        } else {
            currentMinutes >= scheduleStartMinutes || currentMinutes < scheduleEndMinutes
        }
    }

    private fun minutesUntilScheduleEnds(): Int {
        val cal = Calendar.getInstance()
        val currentMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val diff = if (scheduleEndMinutes > currentMinutes) {
            scheduleEndMinutes - currentMinutes
        } else {
            (24 * 60 - currentMinutes) + scheduleEndMinutes
        }
        return diff.coerceAtLeast(1)
    }

    private fun formatMinutes(totalMinutes: Int): String {
        val h = (totalMinutes / 60).toString().padStart(2, '0')
        val m = (totalMinutes % 60).toString().padStart(2, '0')
        return "$h:$m"
    }

    private fun checkForegroundApp(
        now: Long,
        activePackages: Set<String>,
        activeTitle: String,
        remainingMinutes: Int,
    ) {
        val usageStatsManager =
            getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return

        val queryStart = if (lastEventQueryMillis > 0L) {
            (lastEventQueryMillis - 1500L).coerceAtLeast(now - 60_000L)
        } else {
            now - 15_000L
        }
        val events = usageStatsManager.queryEvents(queryStart, now)
        val event = UsageEvents.Event()
        var latestEventPackage: String? = null

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val isForegroundEvent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
            } else {
                @Suppress("DEPRECATION")
                event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND
            }
            if (isForegroundEvent && !event.packageName.isNullOrEmpty()) {
                latestEventPackage = event.packageName
            }
        }
        lastEventQueryMillis = now

        if (latestEventPackage != null) {
            if (lastKnownForegroundPackage != latestEventPackage) {
                Log.i(TAG, "Foreground changed: $lastKnownForegroundPackage -> $latestEventPackage")
            }
            lastKnownForegroundPackage = latestEventPackage
        } else if (lastKnownForegroundPackage == null) {
            val stats = usageStatsManager.queryUsageStats(
                UsageStatsManager.INTERVAL_DAILY,
                now - 120_000L,
                now,
            )
            lastKnownForegroundPackage = stats
                ?.filter { it.lastTimeUsed > 0L }
                ?.maxByOrNull { it.lastTimeUsed }
                ?.packageName
        }

        val currentPkg = lastKnownForegroundPackage
        if (currentPkg != null &&
            currentPkg != packageName &&
            activePackages.contains(currentPkg)
        ) {
            if (!isAccessibilityShieldVisible) {
                mainHandler.post {
                    showShieldOverlay(currentPkg, activeTitle, remainingMinutes)
                }
            }
        } else if (!isAccessibilityShieldVisible) {
            mainHandler.post {
                hideShieldOverlay()
            }
        }
    }

    private fun showShieldOverlay(
        blockedPkg: String,
        activeTitle: String,
        remainingMinutes: Int,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            Log.w(TAG, "Cannot draw overlay: SYSTEM_ALERT_WINDOW not granted, falling back to FocusShieldActivity")
            launchShieldActivityFallback(blockedPkg, activeTitle, remainingMinutes)
            return
        }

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

        if (overlayView != null) {
            if (currentOverlayPackage != blockedPkg) {
                currentOverlayPackage = blockedPkg
                overlayTitleView?.text = headlineText
            }
            overlayDescView?.text = descText
            return
        }

        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: return

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F50C1815"))
            setPadding(72, 72, 72, 72)
            isClickable = true
            isFocusable = true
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
                hideShieldOverlay()
                val mainIntent = Intent(this@FocusBlockerService, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
                startActivity(mainIntent)
            }
        }

        val homeButton = Button(this).apply {
            text = "Bosh ekranga chiqish"
            setBackgroundColor(Color.TRANSPARENT)
            setTextColor(Color.parseColor("#9FB4AD"))
            setPadding(24, 24, 24, 24)
            setOnClickListener {
                hideShieldOverlay()
                val homeIntent = Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_HOME)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                startActivity(homeIntent)
            }
        }

        root.addView(badge)
        root.addView(headline)
        root.addView(description)
        root.addView(backToAppButton)
        root.addView(homeButton)

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
        }

        try {
            wm.addView(root, params)
            overlayView = root
            overlayTitleView = headline
            overlayDescView = description
            currentOverlayPackage = blockedPkg
            incrementBlockedAttempts()
            Log.i(TAG, "Shield overlay shown for $blockedPkg")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to add shield overlay, falling back to Activity", e)
            launchShieldActivityFallback(blockedPkg, activeTitle, remainingMinutes)
        }
    }

    private fun launchShieldActivityFallback(
        blockedPkg: String,
        activeTitle: String,
        remainingMinutes: Int,
    ) {
        val now = System.currentTimeMillis()
        if (now - lastActivityFallbackMillis < 1200L) return
        lastActivityFallbackMillis = now

        val intent = Intent(this, FocusShieldActivity::class.java).apply {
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
            startActivity(intent)
            incrementBlockedAttempts()
        } catch (ex: Exception) {
            Log.e(TAG, "Failed to launch FocusShieldActivity fallback", ex)
        }
    }

    private fun hideShieldOverlay() {
        val view = overlayView ?: return
        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        try {
            wm?.removeView(view)
        } catch (_: Exception) {
            // View already detached.
        } finally {
            overlayView = null
            overlayTitleView = null
            overlayDescView = null
            currentOverlayPackage = null
        }
    }

    private fun stopMonitoringAndSelf() {
        isMonitoring = false
        mainHandler.removeCallbacks(monitorRunnable)
        hideShieldOverlay()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun buildNotification(contentText: String): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Fokus Qalqoni",
                NotificationManager.IMPORTANCE_LOW,
            )
            manager.createNotificationChannel(channel)
            return Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("Sokin Fokus faol")
                .setContentText(contentText)
                .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
                .setOngoing(true)
                .build()
        }
        @Suppress("DEPRECATION")
        return Notification.Builder(this)
            .setContentTitle("Sokin Fokus faol")
            .setContentText(contentText)
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        if (activeInstance === this) {
            activeInstance = null
        }
        isMonitoring = false
        mainHandler.removeCallbacks(monitorRunnable)
        hideShieldOverlay()
        monitorExecutor.shutdownNow()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
