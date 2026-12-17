package com.uveshapps.watertime

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import dev.fluttercommunity.plus.androidalarmmanager.AlarmService

/**
 * Re-arms the water reminder alarms after an app update
 * (`MY_PACKAGE_REPLACED`) or a reboot.
 *
 * ⚠️  The problem this fixes:
 * When Android updates / reinstalls an app it **cancels every `AlarmManager`
 * alarm** of that app. `android_alarm_manager_plus` (4.0.7) ships a
 * `RebootBroadcastReceiver` that only handles `ACTION_BOOT_COMPLETED` and
 * ignores `REBOOT` / `MY_PACKAGE_REPLACED`, so after installing a new APK the
 * reminders stayed silent until the user opened the app again — the classic
 * "no notification while the app is killed" report.
 *
 * The plugin persists every alarm in SharedPreferences when
 * `rescheduleOnReboot: true` is set, so calling
 * `AlarmService.reschedulePersistentAlarms` from here re-arms them. No Flutter
 * engine / Dart code is required — the receiver handles everything on its own.
 */
class PackageReplacedReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        when (action) {
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_BOOT_COMPLETED,
            "android.intent.action.QUICKBOOT_POWERON" -> {
                Log.i("PackageReplacedReceiver", "Reminder alarms rescheduling ($action)")
                AlarmService.reschedulePersistentAlarms(context)
            }
        }
    }
}
