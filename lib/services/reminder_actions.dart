import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/model/quick_add_request.dart';
import 'package:watertime/model/reminder_payload.dart';
import 'package:watertime/presentation/home/homecontroller.dart';
import 'package:watertime/services/reminder_alarm_service.dart';

/// Paani add / undo / snooze ka **single source of truth**.
///
/// Ye class 3 jagah se chalti hai:
/// 1. foreground notification handler (`NotificationService`)
/// 2. background isolate (kill-state `done` / body tap)
/// 3. Quick Add sheet (UI)
///
/// Isliye UI (GetX controller / snackbar) sirf `fromBackground == false` par
/// use hota hai. DB + SharedPreferences har path me chalte hain.
class ReminderActions {
  ReminderActions._();

  /// Idempotency key prefix.
  /// Format: `reminder_handled_<reminderId>_<scheduledTime>_<yyyyMMdd>`
  ///
  /// Din ka hissa isliye: `zonedSchedule` (iOS / fallback) daily repeat me
  /// same payload reuse karta hai — bina date ke doosre din ka `done` block ho jata.
  static const String handledKeyPrefix = 'reminder_handled_';

  /// Body tap se aaya quick add request (app kill ho jaye to bhi na khoye).
  static const String pendingQuickAddKey = 'pending_quick_add';

  /// Sheet par "Later" dabane par bacha hua reminder (Home par card dikhta hai).
  static const String pendingReminderKey = 'pending_reminder_card';

  // ---------------------------------------------------------------------------
  // Idempotency
  // ---------------------------------------------------------------------------

  static String _dayStamp(DateTime day) =>
      '${day.year}${day.month.toString().padLeft(2, '0')}'
      '${day.day.toString().padLeft(2, '0')}';

  static String handledKey({
    required int reminderId,
    required int scheduledTime,
    DateTime? day,
  }) =>
      '$handledKeyPrefix${reminderId}_$scheduledTime'
      '_${_dayStamp(day ?? DateTime.now())}';

  static Future<bool> isHandled({
    required int reminderId,
    required int scheduledTime,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(
          handledKey(reminderId: reminderId, scheduledTime: scheduledTime),
        ) ??
        false;
  }

  // ---------------------------------------------------------------------------
  // Add / Undo
  // ---------------------------------------------------------------------------

  /// ✅ Water add karo.
  ///
  /// [scheduledTime] payload ka `scheduled_time` — isse ek notification sirf
  /// ek hi baar count hoti hai (foreground + background double add se bachav).
  /// [fromBackground] true => sirf DB (koi GetX / snackbar nahi).
  ///
  /// Return: add hua to `true`, pehle se handled / fail par `false`.
  static Future<bool> addWater({
    required int ml,
    required int reminderId,
    required int scheduledTime,
    bool fromBackground = false,
  }) async {
    if (ml <= 0) return false;

    final prefs = await SharedPreferences.getInstance();
    final key = handledKey(
      reminderId: reminderId,
      scheduledTime: scheduledTime,
    );

    if (prefs.getBool(key) ?? false) {
      debugPrint('⏭️ Reminder $reminderId already handled -> double add skip');
      return false;
    }

    // Pehle mark karo (read-modify-write ka window chhota ho jata hai), phir DB.
    await prefs.setBool(key, true);

    try {
      final db = AppDatabase();
      // additive: reset=false par existing total me add hota hai.
      await db.updateConsumedAmount(ml.toDouble());
    } catch (e) {
      // DB fail -> key hatao taaki user dobara try kar sake.
      await prefs.remove(key);
      debugPrint('❌ Water add failed: $e');
      return false;
    }

    debugPrint(
      '✅ +$ml ml added (reminder $reminderId, background: $fromBackground)',
    );

    if (!fromBackground) {
      await syncUiWithDatabase();
      showAddedSnackbar(
        ml: ml,
        reminderId: reminderId,
        scheduledTime: scheduledTime,
      );
    }
    return true;
  }

  /// Undo/Redo ek waqt me ek hi chale (fast double-tap se double minus na ho).
  static bool _undoBusy = false;

  /// ↩️↪️ Undo / Redo **toggle** (idempotent).
  ///
  /// Pehle har tap DB se `ml` minus karta tha, isliye snackbar ka UNDO 2-3 baar
  /// dabane par pehle add kiya hua paani bhi ghat jata tha. Ab handled key hi
  /// state hai:
  ///
  /// * key maujood (paani total me hai)  -> `-ml` + key hatao     = **UNDO**
  /// * key nahi hai (undo ho chuka hai)  -> `+ml` + key wapas lagao = **REDO**
  ///
  /// Isliye kitni bhi baar tap karo, sirf **usi** reminder ka `ml` ghatta/badhta
  /// hai — pehle wale paani par koi asar nahi padta.
  ///
  /// Return:
  /// * `true`  -> water ab counted hai (REDO / restored)
  /// * `false` -> water ab removed hai (UNDO)
  /// * `null`  -> kuch nahi badla (fail / already busy / user nahi hai)
  static Future<bool?> toggleUndoWater({
    required int ml,
    required int reminderId,
    required int scheduledTime,
  }) async {
    if (ml <= 0 || _undoBusy) return null;

    _undoBusy = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = handledKey(
        reminderId: reminderId,
        scheduledTime: scheduledTime,
      );
      final counted = prefs.getBool(key) ?? false;
      final db = AppDatabase();

      final user = await db.getLatestUser();
      if (user == null) return null;

      if (counted) {
        // UNDO: sirf utna hi minus jitna is reminder se add hua tha, aur total
        // kabhi negative nahi hoga (midnight reset ke baad bhi safe).
        final double delta =
            user.consumedAmount >= ml ? ml.toDouble() : user.consumedAmount;
        await prefs.remove(key);
        try {
          await db.updateConsumedAmount(-delta);
        } catch (e) {
          await prefs.setBool(key, true); // rollback -> state wapas
          rethrow;
        }
        debugPrint('↩️ -$delta ml undone (reminder $reminderId)');
      } else {
        // REDO: jo undo hua tha wapas add + handled key dobara lagao taaki usi
        // notification se dobara add (double count) na ho.
        await prefs.setBool(key, true);
        try {
          await db.updateConsumedAmount(ml.toDouble());
        } catch (e) {
          await prefs.remove(key);
          rethrow;
        }
        debugPrint('↪️ +$ml ml restored (reminder $reminderId)');
      }

      await syncUiWithDatabase();
      return !counted;
    } catch (e) {
      debugPrint('❌ Undo/redo failed: $e');
      return null;
    } finally {
      _undoBusy = false;
    }
  }

  /// UI ko DB ke actual total se sync karo.
  /// Controller registered na ho (early launch / background) to chup-chaap skip.
  static Future<void> syncUiWithDatabase() async {
    if (!Get.isRegistered<Homecontroller>()) return;
    try {
      await Get.find<Homecontroller>().getConsumedAmount();
    } catch (e) {
      debugPrint('⚠️ UI sync failed: $e');
    }
  }

  /// `✅ <ml> ml added` + UNDO/REDO snackbar.
  ///
  /// Public hai kyunki cold start (app kill) me water add `main()` me ho jata
  /// hai (jab UI ready nahi hoti), aur snackbar HomeView baad me dikhata hai.
  ///
  /// Button toggle karta hai: pehla tap **UNDO** (minus), dusra tap **REDO**
  /// (wapas add) — 2-3 baar tap karne se paani extra remove nahi hota.
  static void showAddedSnackbar({
    required int ml,
    required int reminderId,
    required int scheduledTime,
  }) {
    try {
      // `counted` = kya ye paani abhi total me shaamil hai (handled key hi
      // asli state hai; toggle ke baad label usi se update hota hai).
      final RxBool counted = true.obs;

      Get.snackbar(
        '',
        '',
        titleText: Obx(
          () => Text(
            counted.value
                ? AppString.addedTitle(ml)
                : AppString.undoneTitle(ml),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
        messageText: Obx(
          () => Text(
            counted.value ? AppString.undoHint : AppString.undoRedoHint,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w300,
              fontSize: 14,
            ),
          ),
        ),
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 6),
        backgroundColor: const Color(0xFF2F80ED),
        colorText: Colors.white,
        margin: const EdgeInsets.all(12),
        mainButton: TextButton(
          onPressed: () async {
            final result = await toggleUndoWater(
              ml: ml,
              reminderId: reminderId,
              scheduledTime: scheduledTime,
            );
            if (result != null) counted.value = result;
          },
          child: Obx(
            () => Text(
              counted.value ? AppString.undo : AppString.redo,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      debugPrint('⚠️ Undo snackbar skipped: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Snooze
  // ---------------------------------------------------------------------------

  /// ⏰ [minutes] baad wahi reminder dobara (same amount).
  static Future<bool> snooze({
    required int reminderId,
    required String amount,
    int? hour,
    int? minute,
    int minutes = 15,
    int snoozeCount = 0,
  }) {
    return ReminderAlarmService.snooze(
      id: reminderId,
      amount: amount,
      hour: hour,
      minute: minute,
      minutes: minutes,
      snoozeCount: snoozeCount,
    );
  }

  /// Notification payload se snooze (hour/minute payload me ho to chain intact).
  static Future<bool> snoozeFromPayload(
    ReminderPayload payload, {
    int minutes = 15,
  }) {
    return snooze(
      reminderId: payload.reminderId,
      amount: payload.amount,
      hour: payload.hour,
      minute: payload.minute,
      minutes: minutes,
      snoozeCount: payload.snoozeCount,
    );
  }

  // ---------------------------------------------------------------------------
  // Pending quick add cache (body tap)
  // ---------------------------------------------------------------------------

  static Future<void> savePendingQuickAdd(QuickAddRequest request) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        pendingQuickAddKey,
        jsonEncode(request.toJson()),
      );
    } catch (e) {
      debugPrint('⚠️ pending quick add save failed: $e');
    }
  }

  /// Cache se request uthao (ek hi baar) — sirf aaj ka, purana discard.
  static Future<QuickAddRequest?> takePendingQuickAdd() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pendingQuickAddKey);
      if (raw == null) return null;
      await prefs.remove(pendingQuickAddKey);

      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return null;

      final savedAt = int.tryParse('${data['saved_at'] ?? ''}') ?? 0;
      if (savedAt > 0) {
        final saved = DateTime.fromMillisecondsSinceEpoch(savedAt);
        final now = DateTime.now();
        final isToday = saved.year == now.year &&
            saved.month == now.month &&
            saved.day == now.day;
        if (!isToday) return null;
      }
      return QuickAddRequest.fromJson(data);
    } catch (e) {
      debugPrint('⚠️ pending quick add read failed: $e');
      return null;
    }
  }

  static Future<void> clearPendingQuickAdd() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(pendingQuickAddKey);
    } catch (e) {
      debugPrint('⚠️ pending quick add clear failed: $e');
    }
  }

  // --- Pending reminder (sheet par "Later" dabane par) ----------------------

  static Future<void> savePendingReminder(QuickAddRequest request) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        pendingReminderKey,
        jsonEncode(request.toJson()),
      );
    } catch (e) {
      debugPrint('⚠️ pending reminder save failed: $e');
    }
  }

  /// Pending reminder padho (remove NAHI karta). Purane din ka ho to clear.
  static Future<QuickAddRequest?> peekPendingReminder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pendingReminderKey);
      if (raw == null) return null;

      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) {
        await prefs.remove(pendingReminderKey);
        return null;
      }

      final savedAt = int.tryParse('${data['saved_at'] ?? ''}') ?? 0;
      if (savedAt > 0) {
        final saved = DateTime.fromMillisecondsSinceEpoch(savedAt);
        final now = DateTime.now();
        final isToday = saved.year == now.year &&
            saved.month == now.month &&
            saved.day == now.day;
        if (!isToday) {
          // Din badal gaya (midnight reset) -> pending reminder purge.
          await prefs.remove(pendingReminderKey);
          return null;
        }
      }
      return QuickAddRequest.fromJson(data);
    } catch (e) {
      debugPrint('⚠️ pending reminder read failed: $e');
      return null;
    }
  }

  static Future<void> clearPendingReminder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(pendingReminderKey);
    } catch (e) {
      debugPrint('⚠️ pending reminder clear failed: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Housekeeping
  // ---------------------------------------------------------------------------

  /// 2 din se purani idempotency keys hatao (prefs bloat se bachav).
  static Future<void> cleanUpOldHandledKeys() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cutoff = int.tryParse(
        _dayStamp(DateTime.now().subtract(const Duration(days: 2))),
      );
      for (final key in prefs.getKeys().toList()) {
        if (!key.startsWith(handledKeyPrefix)) continue;
        final stamp = int.tryParse(key.split('_').last);
        if (stamp == null || (cutoff != null && stamp < cutoff)) {
          await prefs.remove(key);
        }
      }
    } catch (e) {
      debugPrint('⚠️ handled keys cleanup failed: $e');
    }
  }
}
