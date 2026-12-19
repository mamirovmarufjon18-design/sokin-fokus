package com.example.focus_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return

        val prefs = context.getSharedPreferences(
            FocusBlockerService.PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        val scheduleEnabled = prefs.getBoolean(FocusBlockerService.KEY_SCHEDULE_ENABLED, false)
        val schedulePkgs = prefs.getStringSet(FocusBlockerService.KEY_SCHEDULE_PACKAGES, emptySet())
        val manualEnd = prefs.getLong(FocusBlockerService.KEY_MANUAL_END_MILLIS, 0L)
        val manualPkgs = prefs.getStringSet(FocusBlockerService.KEY_MANUAL_PACKAGES, emptySet())

        val hasSchedule = scheduleEnabled && !schedulePkgs.isNullOrEmpty()
        val hasManual = manualEnd > System.currentTimeMillis() && !manualPkgs.isNullOrEmpty()
        if (!hasSchedule && !hasManual) return

        val serviceIntent = Intent(context, FocusBlockerService::class.java).apply {
            action = FocusBlockerService.ACTION_RESTORE_BOOT
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(serviceIntent)
        } else {
            context.startService(serviceIntent)
        }
    }
}
