package com.uveshapps.watertime

import android.app.AlarmManager
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    /// `openExactAlarmSettings` ka pending result — `onActivityResult` me resolve
    /// hota hai (user settings screen se wapas aane par).
    private var pendingSettingsResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PERMISSIONS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isExactAlarmAllowed" -> result.success(isExactAlarmAllowed())
                "openExactAlarmSettings" -> openExactAlarmSettings(result)
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Kya app ko exact alarms ("Alarms & reminders") ki permission hai?
     *
     * Source of truth = `AlarmManager.canScheduleExactAlarms()` — wahi API jo OS
     * khud aur permission_handler use karte hain. Persisted app-op sirf tab
     * override karta hai jab wo **explicitly** set ho:
     * * `allow`    -> true
     * * `errored` / `ignored` (user ne OFF kiya) -> false
     * * `default` / `foreground` -> OS default, i.e. official API ka jawab
     *
     * ⚠️ Pehle sirf `checkOpNoThrow(...) == MODE_ALLOWED` dekha jata tha. Naye
     * install par ye op `default` mode me hota hai (Android 13 me exact alarms
     * pre-granted hain) -> check galti se `false` bolta tha. Banner hamesha amber
     * rehta tha aur "Enable" tap par settings screen khulti hi nahi thi, kyunki
     * permission_handler ko bhi `canScheduleExactAlarms()` se `true` milta hai
     * aur wo request ko skip kar deta hai -> user ko sirf snackbar dikhta tha.
     */
    private fun isExactAlarmAllowed(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val official = alarmManager?.canScheduleExactAlarms() ?: false

        val appOps = getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager
            ?: return official
        val uid = Process.myUid()
        val pkg = applicationContext.packageName

        val ops = mutableListOf(opMode(appOps, OP_SCHEDULE_EXACT_ALARM, uid, pkg))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ops.add(opMode(appOps, OP_USE_EXACT_ALARM, uid, pkg))
        }

        // User ne explicitly OFF kiya hai -> pakka false.
        if (ops.any { it == AppOpsManager.MODE_ERRORED || it == AppOpsManager.MODE_IGNORED }) {
            return false
        }
        // Explicit allow -> pakka true.
        if (ops.any { it == AppOpsManager.MODE_ALLOWED }) return true
        // MODE_DEFAULT / MODE_FOREGROUND -> OS default; official API decide kare.
        return official
    }

    @Suppress("DEPRECATION")
    private fun opMode(
        appOps: AppOpsManager,
        op: String,
        uid: Int,
        pkg: String,
    ): Int = try {
        appOps.checkOpNoThrow(op, uid, pkg)
    } catch (e: Exception) {
        AppOpsManager.MODE_DEFAULT
    }

    /**
     * System ka app-specific "Alarms & reminders" page kholo.
     *
     * `result.success(true)` user ke wapas aane par milta hai (page khul gaya
     * tha), `false` tab jab koi bhi settings screen kholi na ja saki.
     */
    private fun openExactAlarmSettings(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            // Android 11 aur neeche exact alarm permission hoti hi nahi.
            result.success(false)
            return
        }
        if (pendingSettingsResult != null) {
            // Pichhla request abhi chal raha hai (double tap).
            result.success(false)
            return
        }

        val pkgUri = Uri.parse("package:${applicationContext.packageName}")
        val candidates = listOf(
            Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, pkgUri),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri),
        )
        for (intent in candidates) {
            try {
                pendingSettingsResult = result
                @Suppress("DEPRECATION")
                startActivityForResult(intent, REQUEST_EXACT_ALARM)
                return
            } catch (e: Exception) {
                pendingSettingsResult = null
                // Agla candidate try karo (kuch OEMs pehla intent block karte hain).
            }
        }
        result.success(false)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_EXACT_ALARM) {
            pendingSettingsResult?.success(true)
            pendingSettingsResult = null
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private companion object {
        const val PERMISSIONS_CHANNEL = "com.uveshapps.watertime/permissions"
        const val REQUEST_EXACT_ALARM = 4711

        // `AppOpsManager.OPSTR_*` constants are @hide / @SystemApi, isliye
        // literals use kar rahe hain (values Android docs / AOSP se).
        const val OP_SCHEDULE_EXACT_ALARM = "android:schedule_exact_alarm"
        const val OP_USE_EXACT_ALARM = "android:use_exact_alarm"
    }
}
