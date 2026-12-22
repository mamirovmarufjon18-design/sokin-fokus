package com.example.focus_app

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.Activity
import android.app.AppOpsManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.provider.OpenableColumns
import android.provider.Settings
import android.text.TextUtils
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "uz.sokinfokus/app_blocker"
        private const val WEBVIEW_TYPE = "uz.sokinfokus/wordrecall_webview"
        private const val REMINDER_CHANNEL_ID = "sokin_fokus_reminders"
        private const val REQ_PICK_IMAGE = 7071
        private const val REQ_PICK_AUDIO = 7072
    }

    private var pendingImageResult: MethodChannel.Result? = null
    private var pendingAudioResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            WEBVIEW_TYPE,
            WordRecallViewFactory(),
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStorageDir" -> {
                        result.success(applicationContext.filesDir.absolutePath)
                    }
                    "checkPermissions" -> {
                        result.success(
                            mapOf(
                                "accessibilityGranted" to hasAccessibilityPermission(),
                                "usageStatsGranted" to hasUsageStatsPermission(),
                                "overlayGranted" to hasOverlayPermission(),
                                "batteryUnrestricted" to hasBatteryOptimizationExemption(),
                            ),
                        )
                    }
                    "requestBatteryOptimization" -> {
                        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            startActivity(intent)
                        } catch (_: Exception) {
                            val fallback = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(fallback)
                        }
                        result.success(null)
                    }
                    "requestAccessibilityPermission" -> {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "requestUsageStatsPermission" -> {
                        val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "requestOverlayPermission" -> {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName"),
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    "openOtherPermissions" -> {
                        val miuiIntent = Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                            setClassName(
                                "com.miui.securitycenter",
                                "com.miui.permcenter.permissions.PermissionsEditorActivity",
                            )
                            putExtra("extra_pkgname", packageName)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            startActivity(miuiIntent)
                        } catch (_: Exception) {
                            val fallback = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(fallback)
                        }
                        result.success(null)
                    }
                    "startBlocking" -> {
                        val packages = call.argument<List<String>>("packages") ?: emptyList()
                        val durationSeconds = call.argument<Int>("durationSeconds") ?: 0
                        val taskTitle = call.argument<String>("taskTitle") ?: "Fokus sessiyasi"
                        startManualBlocking(packages, durationSeconds, taskTitle)
                        result.success(null)
                    }
                    "stopBlocking" -> {
                        stopManualBlocking()
                        result.success(null)
                    }
                    "setScheduleRule" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val startMinutes = call.argument<Int>("startMinutes") ?: (9 * 60)
                        val endMinutes = call.argument<Int>("endMinutes") ?: (11 * 60)
                        val packages = call.argument<List<String>>("packages") ?: emptyList()
                        syncScheduleRule(enabled, startMinutes, endMinutes, packages)
                        result.success(null)
                    }
                    "getBlockedAttemptsCount" -> {
                        val prefs = getSharedPreferences(
                            FocusBlockerService.PREFS_NAME,
                            Context.MODE_PRIVATE,
                        )
                        result.success(prefs.getInt(FocusBlockerService.KEY_BLOCKED_ATTEMPTS, 0))
                    }
                    "playCompletionChime" -> {
                        AmbientAudioPlayer.playCompletionChime(applicationContext)
                        result.success(null)
                    }
                    "startAmbientSound" -> {
                        val mode = call.argument<String>("mode") ?: "calm"
                        val volume = call.argument<Double>("volume") ?: 0.7
                        val customUri = call.argument<String>("customUri")
                        AmbientAudioPlayer.start(applicationContext, mode, volume, customUri)
                        result.success(null)
                    }
                    "setAmbientVolume" -> {
                        val volume = call.argument<Double>("volume") ?: 0.7
                        AmbientAudioPlayer.setVolume(volume)
                        result.success(null)
                    }
                    "stopAmbientSound" -> {
                        AmbientAudioPlayer.stop()
                        result.success(null)
                    }
                    "showReminderNotification" -> {
                        val title = call.argument<String>("title") ?: "Vazifa vaqti keldi"
                        val body = call.argument<String>("body") ?: "Fokus sessiyasini boshlash mumkin"
                        showReminderNotification(title, body)
                        result.success(null)
                    }
                    "openExternalUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        if (url.isNotEmpty()) {
                            try {
                                val browserIntent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(browserIntent)
                            } catch (_: Exception) {
                                // Ignore if no browser installed.
                            }
                        }
                        result.success(null)
                    }
                    "pickAndCompressImage" -> {
                        pendingImageResult?.success(null)
                        pendingImageResult = result
                        val pickIntent = Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        try {
                            startActivityForResult(
                                Intent.createChooser(pickIntent, "Rasm tanlash"),
                                REQ_PICK_IMAGE,
                            )
                        } catch (_: Exception) {
                            pendingImageResult = null
                            result.success(null)
                        }
                    }
                    "pickAudioTrack" -> {
                        pendingAudioResult?.success(null)
                        pendingAudioResult = result
                        val pickIntent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            type = "audio/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        try {
                            startActivityForResult(
                                Intent.createChooser(pickIntent, "Musiqa tanlash (MP3)"),
                                REQ_PICK_AUDIO,
                            )
                        } catch (_: Exception) {
                            pendingAudioResult = null
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasAccessibilityPermission(): Boolean {
        val expectedComponent = ComponentName(this, FocusAccessibilityService::class.java)
        val am = getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager
        val boundList = am?.getEnabledAccessibilityServiceList(
            AccessibilityServiceInfo.FEEDBACK_ALL_MASK,
        )
        if (boundList != null && boundList.any {
                val si = it.resolveInfo?.serviceInfo
                si != null && si.packageName == packageName &&
                    si.name == FocusAccessibilityService::class.java.name
            }
        ) {
            return true
        }
        if (am != null) {
            // Setting may still be checked, yet Android unbound/crashed the service.
            return false
        }
        val enabledServices = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false

        val splitter = TextUtils.SimpleStringSplitter(':')
        splitter.setString(enabledServices)
        while (splitter.hasNext()) {
            val componentString = splitter.next()
            val parsed = ComponentName.unflattenFromString(componentString)
            if (parsed != null && parsed == expectedComponent) {
                return true
            }
        }
        return false
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName,
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName,
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun hasOverlayPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun hasBatteryOptimizationExemption(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.isIgnoringBatteryOptimizations(packageName) == true
        } else {
            true
        }
    }

    private fun startManualBlocking(
        packages: List<String>,
        durationSeconds: Int,
        taskTitle: String,
    ) {
        if (packages.isEmpty() || durationSeconds <= 0) return
        val endMillis = System.currentTimeMillis() + (durationSeconds * 1000L)
        getSharedPreferences(FocusBlockerService.PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putStringSet(FocusBlockerService.KEY_MANUAL_PACKAGES, HashSet(packages))
            .putLong(FocusBlockerService.KEY_MANUAL_END_MILLIS, endMillis)
            .putString(FocusBlockerService.KEY_MANUAL_TITLE, taskTitle)
            .apply()

        val intent = Intent(this, FocusBlockerService::class.java).apply {
            action = FocusBlockerService.ACTION_START_MANUAL
            putStringArrayListExtra(FocusBlockerService.EXTRA_PACKAGES, ArrayList(packages))
            putExtra(FocusBlockerService.EXTRA_DURATION_SECONDS, durationSeconds)
            putExtra(FocusBlockerService.EXTRA_TASK_TITLE, taskTitle)
        }
        startBlockerServiceCompat(intent)
    }

    private fun stopManualBlocking() {
        getSharedPreferences(FocusBlockerService.PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putStringSet(FocusBlockerService.KEY_MANUAL_PACKAGES, emptySet())
            .putLong(FocusBlockerService.KEY_MANUAL_END_MILLIS, 0L)
            .apply()

        val intent = Intent(this, FocusBlockerService::class.java).apply {
            action = FocusBlockerService.ACTION_STOP_MANUAL
        }
        startService(intent)
    }

    private fun syncScheduleRule(
        enabled: Boolean,
        startMinutes: Int,
        endMinutes: Int,
        packages: List<String>,
    ) {
        getSharedPreferences(FocusBlockerService.PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(FocusBlockerService.KEY_SCHEDULE_ENABLED, enabled)
            .putInt(FocusBlockerService.KEY_SCHEDULE_START, startMinutes)
            .putInt(FocusBlockerService.KEY_SCHEDULE_END, endMinutes)
            .putStringSet(FocusBlockerService.KEY_SCHEDULE_PACKAGES, HashSet(packages))
            .apply()

        val intent = Intent(this, FocusBlockerService::class.java).apply {
            action = FocusBlockerService.ACTION_SYNC_SCHEDULE
            putExtra(FocusBlockerService.EXTRA_SCHEDULE_ENABLED, enabled)
            putExtra(FocusBlockerService.EXTRA_SCHEDULE_START_MINUTES, startMinutes)
            putExtra(FocusBlockerService.EXTRA_SCHEDULE_END_MINUTES, endMinutes)
            putStringArrayListExtra(FocusBlockerService.EXTRA_PACKAGES, ArrayList(packages))
        }
        if (enabled && packages.isNotEmpty()) {
            startBlockerServiceCompat(intent)
        } else {
            startService(intent)
        }
    }

    private fun showReminderNotification(title: String, body: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                REMINDER_CHANNEL_ID,
                "Kunlik vazifa eslatmalari",
                NotificationManager.IMPORTANCE_HIGH,
            )
            manager.createNotificationChannel(channel)
            Notification.Builder(this, REMINDER_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setAutoCancel(true)
            .build()
        manager.notify(5051, notification)
    }

    private fun startBlockerServiceCompat(intent: Intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_AUDIO) {
            val audioCallback = pendingAudioResult
            pendingAudioResult = null
            if (audioCallback == null) return

            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                audioCallback.success(null)
                return
            }

            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            } catch (_: Exception) {
                // Non-persistable providers still grant temporary read access.
            }

            var title = "Musiqa.mp3"
            try {
                contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (nameIdx != -1) {
                            title = cursor.getString(nameIdx) ?: title
                        }
                    }
                }
            } catch (_: Exception) {
            }

            audioCallback.success(
                mapOf(
                    "title" to title,
                    "uri" to uri.toString(),
                ),
            )
            return
        }

        if (requestCode != REQ_PICK_IMAGE) return

        val callback = pendingImageResult
        pendingImageResult = null
        if (callback == null) return

        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            callback.success(null)
            return
        }

        thread(start = true, isDaemon = true) {
            val payload = compressImageUri(uri)
            mainHandler.post {
                callback.success(payload)
            }
        }
    }

    private fun compressImageUri(uri: Uri): Map<String, Any>? {
        return try {
            var fileName = "image.jpg"
            var originalBytes = 0
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nameIdx != -1) fileName = cursor.getString(nameIdx) ?: fileName
                    if (sizeIdx != -1) originalBytes = cursor.getLong(sizeIdx).toInt()
                }
            }

            val rawData = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                ?: return null
            if (originalBytes <= 0) originalBytes = rawData.size

            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(rawData, 0, rawData.size, bounds)
            val maxDim = 1024
            var sampleSize = 1
            while (bounds.outWidth / sampleSize > maxDim * 2 ||
                bounds.outHeight / sampleSize > maxDim * 2
            ) {
                sampleSize *= 2
            }

            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            val bitmap = BitmapFactory.decodeByteArray(rawData, 0, rawData.size, decodeOpts)
                ?: return null

            val scale = minOf(
                1f,
                maxDim.toFloat() / max(bitmap.width, bitmap.height).toFloat(),
            )
            val scaledBitmap = if (scale < 1f) {
                val targetW = max(1, (bitmap.width * scale).roundToInt())
                val targetH = max(1, (bitmap.height * scale).roundToInt())
                Bitmap.createScaledBitmap(bitmap, targetW, targetH, true).also {
                    if (it != bitmap) bitmap.recycle()
                }
            } else {
                bitmap
            }

            val out = ByteArrayOutputStream()
            scaledBitmap.compress(Bitmap.CompressFormat.JPEG, 78, out)
            scaledBitmap.recycle()

            mapOf(
                "bytes" to out.toByteArray(),
                "mimeType" to "image/jpeg",
                "fileName" to fileName,
                "originalBytes" to originalBytes,
            )
        } catch (_: Exception) {
            null
        }
    }
}
