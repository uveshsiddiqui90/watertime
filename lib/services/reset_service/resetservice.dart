import 'dart:io';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watertime/database/app_database.dart';

/// Kis din ka reset ho chuka hai (yyyy-MM-dd).
/// Reboot ke baad AlarmManager purana (past) alarm turant fire karta hai -
/// is guard ke bina din ke beech me hi aaj ka data 0 ho jata tha.
const String _lastResetDateKey = 'last_reset_date';

String _dayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

@pragma('vm:entry-point')
Future<void> resetConsumedAmountTask() async {
  final prefs = await SharedPreferences.getInstance();
  final today = _dayKey(DateTime.now());

  if (prefs.getString(_lastResetDateKey) == today) {
    // Aaj ka reset already ho chuka hai (boot ke baad turant aaya alarm).
    debugPrint("⏭️ Reset already done for $today -> skipping");
    ResetService.scheduleMidnightReset();
    return;
  }

  final db = AppDatabase();

  // ✅ Save yesterday's consumed amount into history
  final user = await db.getLatestUser();
  if (user != null) {
    await db.addDailyHistory(
      user.consumedAmount,
      forDate: DateTime.now().subtract(Duration(days: 1)), // pichle din ka record
    );
  }

  // ✅ Reset consumed amount
  await db.updateConsumedAmount(0.0, reset: true);
  await prefs.setString(_lastResetDateKey, today);

  // 🔁 Agli midnight ka alarm khud schedule karo -> app kill / reboot ke baad
  //    bhi daily reset chalta rahega (pehle ye sirf ek baar chalta tha).
  ResetService.scheduleMidnightReset();

  debugPrint("✅ Consumed amount reset done (background)");
}




class ResetService {



  /// Midnight reset scheduling.
  /// `exact: true` Android 12+ par SCHEDULE_EXACT_ALARM permission ke bina
  /// SecurityException deta hai -> app start par hi crash/silent fail.
  /// Isliye inexact (+ try/catch) use kar rahe hain: reset few minutes late chal jayega.
  static void scheduleMidnightReset() {
    // AlarmManager sirf Android par hai (iOS: daily reset app open hone par chalega).
    if (!Platform.isAndroid) return;

    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);

    try {
      AndroidAlarmManager.oneShotAt(
        midnight,
        0,
        resetConsumedAmountTask,
        exact: false,
        wakeup: true,
        rescheduleOnReboot: true,
      );
      debugPrint("⏰ Midnight reset scheduled for $midnight");
    } catch (e) {
      debugPrint("⚠️ Midnight reset could not be scheduled: $e");
    }
  }




static Future<void> endDayManuallytesting() async {
  final database = AppDatabase();
  final user = await database.getLatestUser();
  if (user == null) return;

  // Today's total
  final todayTotal = user.consumedAmount;

  // ✅ History me wahi key use hoti hai jo History screen padhti hai ("consumedAmount").
  // Pehle yahan "amount" key save hoti thi -> history screen me value hamesha 0 dikhti thi.
  await database.addDailyHistory(todayTotal);

  // ✅ Reset consumed amount
  await database.updateConsumedAmount(0.0, reset: true);

  debugPrint("✅ Day ended: $todayTotal ml saved to history");
}
}
