import 'dart:io';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/services/notification_service.dart';

/// Android AlarmManager request code me offset.
///
/// * Notification ids = DB reminder ids (1, 2, 3 ...) -> `flutter_local_notifications`
/// * ResetService ka midnight alarm id `0` use karta hai
///
/// Isliye alarm request codes alag range me rakhe gaye hain, warna
/// cancel() kisi doosre reminder / reset ka alarm uda dega.
const int reminderAlarmIdOffset = 100000;

/// ⏰ AlarmManager callback (background isolate).
///
/// Ye function app process KILL hone ke baad bhi Android OS khud chalata hai
/// (RebootBroadcastReceiver + JobIntentService ke through), isliye yahan koi
/// GetX controller / UI dependency use nahi karni.
///
/// Kaam:
/// 1. Reminder notification dikhana (payload + Done/Skip actions ke saath)
/// 2. Agle din ka alarm khud re-schedule karna (chain), taaki user app na
///    khole tab bhi reminders chalti rahein
@pragma('vm:entry-point')
Future<void> waterReminderAlarmCallback(
  int alarmId,
  Map<String, dynamic> params,
) async {
  final reminderId = (params['reminder_id'] as num?)?.toInt() ??
      (alarmId - reminderAlarmIdOffset);
  final amount = '${params['amount'] ?? '200'}';
  final hour = (params['hour'] as num?)?.toInt();
  final minute = (params['minute'] as num?)?.toInt();
  final snoozeCount = (params['snooze_count'] as num?)?.toInt() ?? 0;

  debugPrint('⏰ Reminder alarm fired -> #$reminderId '
      '($hour:$minute, $amount ml, snooze: $snoozeCount)');

  try {
    await NotificationService.showWaterReminder(
      id: reminderId,
      amount: amount,
      hour: hour,
      minute: minute,
      snoozeCount: snoozeCount,
    );
  } catch (e) {
    debugPrint('❌ Reminder notification could not be shown: $e');
  }

  if (hour != null && minute != null) {
    // Agle din ka alarm (same request code -> purana replace ho jata hai).
    await ReminderAlarmService.scheduleAlarmOnly(
      id: reminderId,
      hour: hour,
      minute: minute,
      amount: amount,
    );
  }
}

/// Water reminders ko OS-level AlarmManager par schedule karta hai.
///
/// `flutter_local_notifications.zonedSchedule` app kill hone par
/// (khaas kar OEM aggressive battery savers par / Doze me) late ya miss ho
/// jata tha. AlarmManager + JobIntentService + `rescheduleOnReboot` +
/// `wakeup` + `allowWhileIdle` se reminder OS ke haath me chala jata hai.
class ReminderAlarmService {
  ReminderAlarmService._();

  /// Native channel (`MainActivity.kt`) -> OS ka **permanent** exact-alarm
  /// access (app-op). Foreground allow-list se ye dhoka nahi khata.
  static const MethodChannel _permissionsChannel =
      MethodChannel('com.uveshapps.watertime/permissions');

  /// Android 12+ par exact alarm ke liye permission chahiye hoti hai.
  ///
  /// ⚠️ Ye **scheduling** ke liye hai (OS abhi exact alarm qubool karega ya
  /// nahi). **UI / user prompt** ke liye [`hasExactAlarmAccess`] use karo —
  /// app foreground me hone par Android temporary allow-list ki wajah se ye
  /// `true` bol deta hai, chahe user ne "Alarms & reminders" kabhi ON kiya hi
  /// na ho.
  static Future<bool> canScheduleExactAlarms() async {
    if (!Platform.isAndroid) return true;
    try {
      final androidImpl = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      return await androidImpl?.canScheduleExactNotifications() ?? false;
    } catch (e) {
      debugPrint('⚠️ canScheduleExactAlarms check failed: $e');
      return false;
    }
  }

  /// Kya "Alarms & reminders" (SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM) allowed
  /// hai?
  ///
  /// Native side app-op **aur** `AlarmManager.canScheduleExactAlarms()` dono
  /// dekhta hai: explicitly `errored/ignored` app-op -> `false`, explicitly
  /// `allowed` -> `true`, aur `default` (naya install, Android 13) -> official
  /// API ka jawab. Isse ye check OS / permission_handler ke status ke saath
  /// consistent rehta hai (pehle sirf app-op `allowed` maanga jata tha, jisse
  /// naye install par galti se `false` aata tha).
  ///
  /// Background isolate me channel available nahi hota, isliye wahan
  /// `canScheduleExactAlarms()` par fallback.
  static Future<bool> hasExactAlarmAccess() async {
    if (!Platform.isAndroid) return true;
    try {
      final allowed =
          await _permissionsChannel.invokeMethod<bool>('isExactAlarmAllowed');
      if (allowed != null) {
        debugPrint('⏰ Exact alarm access (native app-op): $allowed');
        return allowed;
      }
    } catch (e) {
      debugPrint('⚠️ Native exact-alarm check unavailable: $e');
    }
    return canScheduleExactAlarms();
  }

  /// Whether the battery optimization exemption is already granted.
  ///
  /// `true` means the app is exempt from Doze / OEM battery savers, so
  /// background alarms can fire on time. The concept does not exist on other
  /// platforms (iOS) -> `true`.
  static Future<bool> isIgnoringBatteryOptimizations() async {
    if (!Platform.isAndroid) return true;
    try {
      final status = await Permission.ignoreBatteryOptimizations.status;
      return status.isGranted;
    } catch (e) {
      debugPrint('⚠️ Battery optimization status check failed: $e');
      return false;
    }
  }

  /// Public API: ek reminder (daily) schedule karo.
  ///
  /// Android: AlarmManager one-shot (+ self chaining) — app kill / reboot safe.
  /// Agar alarm schedule fail ho jaye to purana `zonedSchedule` fallback chalta
  /// hai (dono ek saath kabhi nahi).
  ///
  /// iOS: AlarmManager available nahi hai, isliye `zonedSchedule` hi use hota hai.
  static Future<void> schedule({
    required int id,
    required int hour,
    required int minute,
    required String amount,
  }) async {
    if (!Platform.isAndroid) {
      await NotificationService.scheduleWaterReminder(
        id: id,
        time: TimeOfDay(hour: hour, minute: minute),
        amount: amount,
      );
      return;
    }

    final scheduled = await scheduleAlarmOnly(
      id: id,
      hour: hour,
      minute: minute,
      amount: amount,
    );

    if (!scheduled) {
      debugPrint(
          '⚠️ AlarmManager schedule fail (#$id) -> zonedSchedule fallback');
      await NotificationService.scheduleWaterReminder(
        id: id,
        time: TimeOfDay(hour: hour, minute: minute),
        amount: amount,
      );
    }
  }

  /// Sirf AlarmManager alarm (fallback ke bina).
  ///
  /// Background callback bhi isi ko use karta hai, warna fail hone par har
  /// callback me zonedSchedule bhi lag jata (duplicate notifications).
  static Future<bool> scheduleAlarmOnly({
    required int id,
    required int hour,
    required int minute,
    required String amount,
  }) async {
    if (!Platform.isAndroid) return false;

    final now = DateTime.now();
    var at = DateTime(now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) {
      at = at.add(const Duration(days: 1));
    }

    // Exact permission na ho to inexact + allowWhileIdle + wakeup
    // (setAndAllowWhileIdle) -> notification aati to hai, thodi late ho sakti hai.
    //
    // ⚠️ OS aise alarm ko ~1 ghante ke window me daal deta hai
    //    (`dumpsys alarm` me `window=+1h0m0s0ms`) aur Doze / OEM deep-sleep me
    //    use aage bhi tal deta hai. Isi liye ye permission OFF hone par killed
    //    state me reminder "skip" lagta hai.
    final exact = await canScheduleExactAlarms();
    if (!exact) {
      debugPrint('⚠️ Reminder #$id: exact alarm permission OFF -> OS inexact '
          'alarm (window ~1h) use karega, killed state me late/skip ho sakta '
          'hai. Phone settings > Apps > Water Time > Alarms & reminders ON '
          'karo.');
    }

    try {
      final ok = await AndroidAlarmManager.oneShotAt(
        at,
        id + reminderAlarmIdOffset,
        waterReminderAlarmCallback,
        exact: exact,
        allowWhileIdle: true,
        wakeup: true,
        rescheduleOnReboot: true,
        params: <String, dynamic>{
          'reminder_id': id,
          'amount': amount,
          'hour': hour,
          'minute': minute,
        },
      );
      debugPrint('📅 Reminder #$id alarm -> $at (exact: $exact, ok: $ok)');
      return ok;
    } catch (e) {
      debugPrint('❌ Reminder #$id alarm schedule failed: $e');
      return false;
    }
  }

  /// ⏰ Snooze: [minutes] baad **wahi reminder** (same amount) dobara.
  ///
  /// Same request code (id + offset) use hota hai -> purana daily alarm replace
  /// ho jata hai, lekin snoozed alarm fire hone par `waterReminderAlarmCallback`
  /// payload ke `hour`/`minute` se **kal ka slot** phir se schedule kar deta hai
  /// (chain tootti nahi).
  ///
  /// `hour`/`minute` null ho (purani notification) to sirf 15 min ka alarm lagta
  /// hai, daily chain us notification se nahi banti.
  static Future<bool> snooze({
    required int id,
    required String amount,
    int? hour,
    int? minute,
    int minutes = 15,
    int snoozeCount = 0,
  }) async {
    if (!Platform.isAndroid) return false; // iOS: actions nahi (Phase 4)

    final at = DateTime.now().add(Duration(minutes: minutes));
    final exact = await canScheduleExactAlarms();

    try {
      final ok = await AndroidAlarmManager.oneShotAt(
        at,
        id + reminderAlarmIdOffset,
        waterReminderAlarmCallback,
        exact: exact,
        allowWhileIdle: true,
        wakeup: true,
        rescheduleOnReboot: true,
        params: <String, dynamic>{
          'reminder_id': id,
          'amount': amount,
          if (hour != null) 'hour': hour,
          if (minute != null) 'minute': minute,
          'snooze_count': snoozeCount + 1,
        },
      );
      debugPrint('⏰ Reminder #$id snoozed -> $at '
          '(snooze count: ${snoozeCount + 1}, ok: $ok)');
      return ok;
    } catch (e) {
      debugPrint('❌ Reminder #$id snooze failed: $e');
      return false;
    }
  }

  /// Ek reminder ka alarm cancel karo.
  static Future<void> cancel(int id) async {
    if (!Platform.isAndroid) return;
    try {
      await AndroidAlarmManager.cancel(id + reminderAlarmIdOffset);
      debugPrint('🗑️ Reminder #$id alarm cancelled');
    } catch (e) {
      debugPrint('⚠️ Reminder #$id alarm cancel failed: $e');
    }
  }

  /// Saare reminders ke alarms cancel karo.
  static Future<void> cancelAll(Iterable<int> ids) async {
    for (final id in ids) {
      await cancel(id);
    }
  }

  /// 🕐 "Due" alarm ke liye grace window.
  ///
  /// Exact alarm permission na ho to OS `setAndAllowWhileIdle` ko ~1 ghante ke
  /// window me daal deta hai (`dumpsys alarm` -> `window=+1h0m0s0ms`). Is
  /// window ke andar app resume hone par `oneShotAt` **same request code** ko
  /// replace kar deta hai -> due alarm OS se cancel ho jata hai aur agla alarm
  /// kal ke liye lag jata hai (dumpsys me `reason=alarm_cancelled`). User ke
  /// liye ye "reminder skip ho gaya" hota hai.
  ///
  /// Isliye [`rearmAllFromDb`] grace ke andar alarm ko chhedta nahi:
  /// * alarm abhi pending hai -> OS use (late hi sahi) deliver kar dega
  /// * alarm fire ho chuka hai -> callback ne kal ka alarm already chain kar
  ///   diya hai
  static const Duration rearmGrace = Duration(minutes: 65);

  /// 🩺 **Self-heal**: re-arm every reminder from the DB with the OS.
  ///
  /// `oneShotAt` replaces the previous alarm for the same request code, so this
  /// is safe and idempotent — it never duplicates notifications and never
  /// cancels one that is already visible.
  ///
  /// When this is needed:
  /// * **App update / reinstall** — Android cancels all `AlarmManager` alarms
  ///   (the native `PackageReplacedReceiver` covers this case as well).
  /// * **OEM battery savers** (Xiaomi / Oppo / Vivo / Samsung) and Android's
  ///   "unused app" hibernation may drop background alarms.
  /// * The user changed the timezone or the system clock.
  ///
  /// That is why it runs whenever the app **resumes** (Homecontroller lifecycle).
  ///
  /// @return how many alarms were armed successfully.
  static Future<int> rearmAllFromDb() async {
    if (!Platform.isAndroid) return 0;

    var armed = 0;
    try {
      final reminders = await AppDatabase().getAllReminders();
      final now = DateTime.now();
      var skipped = 0;

      for (final reminder in reminders) {
        final slot = DateTime(
          now.year,
          now.month,
          now.day,
          reminder.scheduledTime.hour,
          reminder.scheduledTime.minute,
        );
        final lateBy = now.difference(slot);

        // Aaj ka slot abhi-abhi nikla hai -> pending alarm ko replace mat karo.
        // Warna wahi alarm OS se cancel ho kar KAL ke liye chala jata hai aur
        // aaj ka reminder kabhi fire hi nahi hota ("skip" wali report).
        if (!lateBy.isNegative && lateBy <= rearmGrace) {
          skipped++;
          debugPrint('⏭️ Reminder #${reminder.id} re-arm skipped: due '
              '${lateBy.inMinutes}m ago (pending alarm cancel nahi kiya)');
          continue;
        }

        final ok = await scheduleAlarmOnly(
          id: reminder.id,
          hour: reminder.scheduledTime.hour,
          minute: reminder.scheduledTime.minute,
          amount: reminder.waterML,
        );
        if (ok) armed++;
      }
      debugPrint('🔁 Reminder alarms re-armed: $armed/${reminders.length} '
          '(skipped $skipped due-now)');
    } catch (e) {
      debugPrint('⚠️ Reminder re-arm failed: $e');
    }
    return armed;
  }

  /// Android 12+ exact alarm permission maango.
  ///
  /// Ye system settings ("Alarms & reminders") kholta hai. Permission milne par
  /// reminder bilkul sahi minute par bajega, warna OS use delay kar sakta hai.
  ///
  /// ⚠️ `Permission.scheduleExactAlarm.request()` par bharosa nahi: jab OS ka
  /// `canScheduleExactAlarms()` `true` de (app-op `default` mode me — naye
  /// install par Android 13 me aisa hi hota hai) to permission_handler status ko
  /// GRANTED maan kar settings screen kholna **skip** kar deta hai. Tab user ko
  /// sirf snackbar dikhta tha aur koi screen nahi khulti thi. Isliye screen apne
  /// native intent se kholte hain (user ke wapas aane tak await) aur phir state
  /// dobara check karte hain.
  static Future<bool> requestExactAlarmPermission() async {
    if (!Platform.isAndroid) return true;
    if (await hasExactAlarmAccess()) return true;

    final opened = await openExactAlarmSettings();
    if (!opened) {
      // Fallback: agar native intent kisi OEM par na chale to plugin se try karo.
      try {
        await Permission.scheduleExactAlarm.request();
      } catch (e) {
        debugPrint('⚠️ Exact alarm permission request failed: $e');
      }
    }
    return hasExactAlarmAccess();
  }

  /// System ka app-specific "Alarms & reminders" page kholo (review / enable).
  ///
  /// `true` = screen khul gayi thi aur user wapas aa chuka hai; `false` = koi
  /// settings screen kholi nahi ja saki (tab caller ko fallback karna chahiye).
  static Future<bool> openExactAlarmSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final opened = await _permissionsChannel
          .invokeMethod<bool>('openExactAlarmSettings');
      debugPrint('⚙️ Exact alarm settings screen opened: ${opened ?? false}');
      return opened ?? false;
    } catch (e) {
      debugPrint('⚠️ Native exact alarm settings could not open: $e');
      return false;
    }
  }

  /// Battery optimization se app ko exempt karwao.
  ///
  /// Doze / OEM (Xiaomi, Oppo, Vivo, Samsung) aggressive killers background
  /// alarms ko delay ya block karte hain - exemption se ye problem kaafi kam hoti hai.
  static Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!Platform.isAndroid) return true;
    try {
      var status = await Permission.ignoreBatteryOptimizations.status;
      if (status.isGranted) return true;
      status = await Permission.ignoreBatteryOptimizations.request();
      return status.isGranted;
    } catch (e) {
      debugPrint('⚠️ Battery optimization exemption request failed: $e');
      return false;
    }
  }
}
