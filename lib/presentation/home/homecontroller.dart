import 'dart:async';
import 'dart:io';
import 'package:watertime/services/reminder_alarm_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/waterprogress_indicator/waterprogress_controller.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/model/quick_add_request.dart';
import 'package:watertime/model/waterremind_model.dart';
import 'package:watertime/presentation/activity/activity_controller.dart';
import 'package:watertime/presentation/boarding/boarding_controller.dart';
import 'package:watertime/presentation/gender_selection/genderselection_controller.dart';
import 'package:watertime/presentation/routes/app_pages.dart';
import 'package:watertime/presentation/weight_measure/weight_controller.dart';
import 'package:watertime/services/fcm_service.dart';
import 'package:watertime/services/notification_service.dart';
import 'package:watertime/services/reminder_actions.dart';
import 'package:watertime/settings/setting_controller.dart';
import 'package:drift/drift.dart' as drift;
import 'package:path/path.dart' as p;

class Homecontroller extends GetxController
{

 RxString getSelectedTime = ''.obs;   
 RxList<WaterRemindModel> waterRemindList = <WaterRemindModel>[].obs;
 Rx<TextEditingController> waterMLController = TextEditingController().obs;
 Rx<DateTime> timeFornotification = DateTime.now().obs;
 RxInt targetAmount = 0.obs;
 /// ⚠️ **Live** singleton — field me cache NAHI karte.
 /// Logout (`deleteDbFile`) `AppDatabase.closeDb()` se purani connection band
 /// kar deta hai; cached instance "closed" reh jata tha aur us controller ka
 /// har DB call (`insertUser` / `updateConsumedAmount`) fail ho jata tha.
 AppDatabase get db => AppDatabase();
 RxString userName = ''.obs;
 RxDouble waterConsumed = 0.0.obs;
 WaterController waterController = Get.put(WaterController());
 Rx<DateTime> currentTime = DateTime.now().obs;  // 🔥 Add this
  // Timers/streams must be cancelled in onClose (otherwise they keep running
  // after the controller is disposed).
  Timer? _uiTimer;
  StreamSubscription<DateTime>? _clockSub;

  /// Keeps the UI in sync with the DB whenever the app resumes (water may have
  /// been added from a killed-state notification).
  AppLifecycleListener? _lifecycleListener;


  @override
  void onInit() {
    super.onInit();
    // Initialize the notification service
    NotificationService.initialize();
    getAllRemindersfromDatabase(); 
    getUserData();
     // Update next reminder every minute
     getConsumedAmount();
     // Load the reminder the user postponed with "Later" in the reminder sheet.
     loadPendingReminder();
     
    _uiTimer = Timer.periodic(Duration(minutes: 1), (timer) {
    update(); // Triggers UI rebuild
  });
    _clockSub = Stream.periodic(Duration(seconds: 1), (_) => DateTime.now())
        .listen((now) {
      currentTime.value = now;
    });

    // ✅ On resume, sync the total from the DB: a killed-state notification
    //    "Done" / quick add updates the DB inside a background isolate, so the
    //    UI never sees it — show fresh numbers when the app comes back.
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        getConsumedAmount();
        loadPendingReminder();
        // 🩺 App updates / OEM battery savers / "unused app" hibernation drop
        //    OS alarms -> re-arm on resume (idempotent, so no duplicate
        //    notification and an already-visible one is not cancelled).
        ReminderAlarmService.rearmAllFromDb();
      },
    );
  }

// Notification permission ke bina reminder save NAHI hoga.
//
// Flow: "Save Reminder" tap -> notification OFF hai to popup ("pehle
// notifications allow karo") -> "Allow notifications" tap -> OS ka permission
// dialog -> allow karne par reminder turant save ho jata hai; deny karne par
// kuch save nahi hota aur user ko settings ka shortcut milta hai.
Future<bool> _ensureNotificationPermissionForReminder() async {
  if (await NotificationService.areNotificationsEnabled()) return true;

  final allow = await Get.dialog<bool>(
        AlertDialog(
          icon: const Icon(
            Icons.notifications_off_rounded,
            color: Colors.redAccent,
            size: 32,
          ),
          title: const Text(
            AppString.notificationPermissionRequired,
            textAlign: TextAlign.center,
          ),
          content: const Text(
            AppString.notificationPermissionRequiredBody,
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text(AppString.notNow),
            ),
            FilledButton(
              onPressed: () => Get.back(result: true),
              child: const Text(AppString.allowNotifications),
            ),
          ],
        ),
        barrierDismissible: true,
      ) ??
      false;

  if (!allow) return false;

  if (await NotificationService.ensureNotificationPermission()) return true;

  // Permanent deny / OS dialog nahi aaya -> settings ka rasta dikhao.
  Get.snackbar(
    AppString.notificationsOff,
    AppString.notificationsOffBody,
    snackPosition: SnackPosition.TOP,
    duration: const Duration(seconds: 6),
    mainButton: TextButton(
      onPressed: NotificationService.openNotificationSettings,
      child: const Text(AppString.openSettings),
    ),
  );
  return false;
}

// Function to add a new water reminder
Future<bool> addWaterRemind() async {
  // 🔔 Gate: notification permission ke bina reminder kabhi dikhega hi nahi,
  //    isliye pehle user se permission maango — warna kuch save nahi hota.
  if (!await _ensureNotificationPermissionForReminder()) return false;

  if (waterMLController.value.text.isEmpty) {
    Get.snackbar(
      AppString.error,
      AppString.pleaseEnterWaterAmount,
      snackPosition: SnackPosition.TOP,
    );
    return false;
  }

  final now = DateTime.now();
  final selected = timeFornotification.value;

  // Adjust scheduledTime to next day if selected time is before now
  DateTime scheduledTime = DateTime(
    now.year,
    now.month,
    now.day,
    selected.hour,
    selected.minute,
  );

  if (!scheduledTime.isAfter(now)) {
    // Add 1 day if selected time is earlier than now
    scheduledTime = scheduledTime.add(Duration(days: 1));
  }

  // Double-check: Scheduled time must still be in future
  if (!scheduledTime.isAfter(now)) {
    Get.snackbar(
      AppString.invalidTime,
      AppString.selectFutureTime,
      snackPosition: SnackPosition.TOP,
      backgroundColor: Colors.red,
    );
    return false;
  }

  WaterRemindModel waterRemind = WaterRemindModel(
    time: getSelectedTime.value,
    waterML: waterMLController.value.text,
    timeOfDay: TimeOfDay.fromDateTime(scheduledTime),
  );

  final id = await db.into(db.reminders).insert(
    RemindersCompanion(
      userId: drift.Value(1),
      title: drift.Value(AppString.drinkWaterTitle),
      body: drift.Value(AppString.drinkWaterBody),
      scheduledTime: drift.Value(scheduledTime),
      // ❌ reminderId save nahi karna
      time: drift.Value(waterRemind.timeOfDay!.format(Get.context!)),
      waterML: drift.Value(waterMLController.value.text),
    ),
  );


  final reminders = await db.getAllReminders();
  waterRemindList.clear();

  for (var reminder in reminders) {
    waterRemindList.add(WaterRemindModel(
      time: reminder.scheduledTime.toString(),
      waterML: reminder.waterML,
      timeOfDay: TimeOfDay(
        hour: reminder.scheduledTime.hour,
        minute: reminder.scheduledTime.minute,
      ),
      id: reminder.id,
      isActive: reminder.isActive,
    ));
  }

  // ✅ FIXED SORTING (future reminders first, past ones shifted to next day)
  waterRemindList.sort((a, b) {
    final now = DateTime.now();

    final aDT = DateTime(now.year, now.month, now.day, a.timeOfDay!.hour, a.timeOfDay!.minute);
    final aAdjusted = aDT.isBefore(now) ? aDT.add(Duration(days: 1)) : aDT;

    final bDT = DateTime(now.year, now.month, now.day, b.timeOfDay!.hour, b.timeOfDay!.minute);
    final bAdjusted = bDT.isBefore(now) ? bDT.add(Duration(days: 1)) : bDT;

    return aAdjusted.compareTo(bAdjusted);
  });

  waterRemindList.refresh();

  final newReminder = reminders.firstWhere(
    (r) => r.id == id,
    orElse: () => reminders.last,
  );
  await scheduleNotificationFromDB(newReminder);

  // ⏰ Exact alarm ("Alarms & reminders") OFF -> Android alarm ko ~1 ghante ke
  //    inexact window me daal deta hai, isliye app band hone par reminder late
  //    ya skip lagta hai. Reminder save hote hi seedha settings ka shortcut do
  //    (permission mil jaye to alarms turant exact mode me dobara lag jaate
  //    hain — `rearmAllFromDb` due alarm ko chhedta nahi).
  if (Platform.isAndroid &&
      !await ReminderAlarmService.hasExactAlarmAccess()) {
    Get.snackbar(
      AppString.exactAlarmsOff,
      AppString.exactAlarmsOffBody,
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 6),
      mainButton: TextButton(
        onPressed: () async {
          await ReminderAlarmService.requestExactAlarmPermission();
          await ReminderAlarmService.rearmAllFromDb();
        },
        child: const Text(AppString.openSettings),
      ),
    );
  }

  waterMLController.value.clear();
  return true;
}





WaterRemindModel? getNextReminder(List<WaterRemindModel> reminders) {
  final now = DateTime.now();

  final upcoming = reminders.where((reminder) {
    final reminderTime = DateTime(
      now.year,
      now.month,
      now.day,
      reminder.timeOfDay?.hour ?? 0,
      reminder.timeOfDay?.minute ?? 0,
    );

    final adjustedTime = reminderTime.isBefore(now)
        ? reminderTime.add(Duration(days: 1))
        : reminderTime;

    return adjustedTime.isAfter(now);
  }).toList();

  if (upcoming.isEmpty) return null;

  upcoming.sort((a, b) {
    final aDT = DateTime(now.year, now.month, now.day, a.timeOfDay!.hour, a.timeOfDay!.minute);
    final bDT = DateTime(now.year, now.month, now.day, b.timeOfDay!.hour, b.timeOfDay!.minute);

    final aAdjusted = aDT.isBefore(now) ? aDT.add(Duration(days: 1)) : aDT;
    final bAdjusted = bDT.isBefore(now) ? bDT.add(Duration(days: 1)) : bDT;

    return aAdjusted.compareTo(bAdjusted);
  });

  return upcoming.first;
}




Future<void> scheduleNotificationFromDB(Reminder reminder) async 
{
  // Android: OS-level AlarmManager (kill / reboot safe).
  await ReminderAlarmService.schedule(
    id: reminder.id, //reminder.reminderId ?? reminder.id,
    hour: reminder.scheduledTime.hour,
    minute: reminder.scheduledTime.minute,
    amount: reminder.waterML,
  );
}


  Future<void> deleteNotification(int id) async {
    waterRemindList.removeWhere((r) => r.id == id);
    NotificationService.cancelReminder(id);
    // ⏰ OS alarm bhi cancel karo (alarm id = offset + reminder id)
    await ReminderAlarmService.cancel(id);
    // ✅ DB se bhi delete karo, warna restart par reminder wapas aa jata hai
    await db.deleteReminder(id);
    }

 void getAllRemindersfromDatabase() async {
    final reminders = await db.getAllReminders();
    waterRemindList.clear();
    for (var reminder in reminders) {
      waterRemindList.add(WaterRemindModel(
        time: reminder.scheduledTime.toString(),
        waterML: reminder.waterML,
        timeOfDay: TimeOfDay(hour: reminder.scheduledTime.hour, minute: reminder.scheduledTime.minute),
        id: reminder.id,
        isActive: reminder.isActive,
      ));
    }
    waterRemindList.refresh();
  }






String formatTime(TimeOfDay? time) {
  if (time == null) return AppString.timePlaceholder;

  final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
  final minute = time.minute.toString().padLeft(2, '0');
  final period = time.period == DayPeriod.am ? AppString.am : AppString.pm;

  return '${hour.toString().padLeft(2, '0')}:$minute $period';
}


    @override
  void onClose() {
    // ❌ Yahan cancelAllReminders() NAHI chalana chahiye: controller dispose / route change
    //    par saare scheduled water reminders delete ho jate the.
    //    Reminder sirf tab cancel ho jab user khud delete kare.
    _uiTimer?.cancel();
    _clockSub?.cancel();
    _lifecycleListener?.dispose();
    super.onClose();
  }


  /// Home UI se paani add karne ka single entry point.
  /// DB (additive) -> in-memory total -> water progress -> Lottie animation.
  ///
  /// Notification / quick-add paths `ReminderActions.addWater` use karte hain,
  /// jo DB write ke baad `getConsumedAmount()` se UI ko refresh karta hai.
  Future<void> addWater(double amount) async {
    final before = waterConsumed.value;
    await db.updateConsumedAmount(amount);
    waterConsumed.value = before + amount;
    waterController.updateConsumedAmount(waterConsumed.value);

    // 🎉 Pehli baar daily goal cross hua to celebration, warna add-water Lottie.
    final target = targetAmount.value;
    final reachedGoal =
        target > 0 && before < target && waterConsumed.value >= target;
    if (reachedGoal) {
      playGoalCompletedAnimation();
    } else {
      playAddWaterAnimation(amount.round());
    }
    debugPrint('Water added: $amount ml, Total: ${waterConsumed.value} ml');
  }



String getTimeRemaining(TimeOfDay reminderTime) {
  final now = TimeOfDay.now();
  final nowInMinutes = now.hour * 60 + now.minute;
  final reminderInMinutes = reminderTime.hour * 60 + reminderTime.minute;
  
  var diff = reminderInMinutes - nowInMinutes;
  if (diff < 0) diff += 1440; // Add 24 hours if negative
  
  final hours = diff ~/ 60;
  final minutes = diff % 60;
  
  if (hours > 0) {
    return AppString.hoursMinutes(hours, minutes);
  } else {
    return AppString.minutesOnly(minutes);
  }
}

Future<void> deleteAllReminders({bool notify = true}) async {
  // ⏰ Pehle saare OS alarms cancel karo (ids list clear karne se PEHLE).
  final ids = waterRemindList.map((r) => r.id).whereType<int>().toList();
  await ReminderAlarmService.cancelAll(ids);

  await db.deleteAllReminders();
  waterRemindList.clear();
  await NotificationService.cancelAllReminders();

  if (notify) {
    Get.snackbar(AppString.success, AppString.allRemindersDeleted);
  }
}

int calculateWaterTarget({required double weightInKg, required String gender}) 
{
  if (gender.toLowerCase() == AppString.male.toLowerCase()) {
    return (weightInKg * 35).round(); // ml
  } else {
    return (weightInKg * 31).round(); // ml
  }
}

 Future<void> getUserData() async {
  final user = await db.getLatestUser();

  if (user != null) {
    userName.value = user.name ?? '';
  }

  targetAmount.value = calculateWaterTarget(
    weightInKg: user?.weight ?? 70.0,
    gender: user?.gender ?? '',
  );

  // ✅ Consumed amount DB se hi set karo — pehle yahan 0.0 set hota tha,
  //    jisse (async race ki wajah se) home par progress kabhi 0 dikh jati thi.
  waterConsumed.value = user?.consumedAmount ?? 0.0;
  waterController.updateConsumedAmount(waterConsumed.value);
  waterController.updateTargetAmount(targetAmount.value.toDouble());
}





Future<double> getConsumedAmount() async {
  final user = await db.getLatestUser();

  waterConsumed.value = user?.consumedAmount ?? 0.0;
  waterController.updateConsumedAmount(waterConsumed.value);
  return waterConsumed.value;
}

// ---------------------------------------------------------------------------
// Pending reminder (notification sheet par "Later")
// ---------------------------------------------------------------------------

/// Sheet dismiss karne par bacha hua reminder — Home par chhota card.
Rx<QuickAddRequest?> pendingReminder = Rx<QuickAddRequest?>(null);

/// SharedPreferences se pending reminder padho (din badalne par purge hota hai).
Future<void> loadPendingReminder() async {
  final pending = await ReminderActions.peekPendingReminder();
  pendingReminder.value = pending;
}

/// Pending card se "Add" — DB me add + card hatao (UNDO snackbar ke saath).
Future<void> addPendingReminder() async {
  final request = pendingReminder.value;
  if (request == null) return;

  await ReminderActions.addWater(
    ml: request.ml,
    reminderId: request.reminderId,
    scheduledTime: request.scheduledTime,
  );
  await ReminderActions.clearPendingReminder();
  pendingReminder.value = null;
}

/// Pending card se "Later" — reminder chhod do.
Future<void> dismissPendingReminder() async {
  await ReminderActions.clearPendingReminder();
  pendingReminder.value = null;
}

/// Logout: reminders/alarms cancel karke local DB + prefs delete karta hai
/// aur user ko onboarding (first screen) par bhej deta hai.
Future<void> deleteDbFile() async {
  // ⏰ Pehle reminders hatao, warna DB delete ke baad bhi purane alarms fire karenge.
  await deleteAllReminders(notify: false);

  final dir = await getApplicationDocumentsDirectory();
  final dbFile = File(p.join(dir.path, 'app.sqlite'));

  // ✅ DB connection band karo, warna Android/Windows par file lock reh jati hai.
  await AppDatabase.closeDb();

  if (await dbFile.exists()) {
    await dbFile.delete();
    debugPrint('🔥 Deleted old DB');
  } else {
    debugPrint('📁 DB file was already deleted');
  }

  await clearPrefData();

  // 🧹 Purane session ka state saaf karo:
  //  * pending reminder / notification ke pending request
  //  * GetX controllers (`Get.put` se bane) — inke paas purane user ka data
  //    (naam / gender / total) aur *band ho chuki* DB connection cached tha,
  //    isliye dobara onboarding par "Get Started" button chup-chaap fail ho
  //    jata tha (app kill karne par hi chalta tha).
  pendingReminder.value = null;
  NotificationService.pendingQuickAdd.value = null;
  NotificationService.pendingUndoRequest.value = null;
  _clearCachedControllers();

  // Fresh DB singleton (live getter `db` isi ko use karta hai) + onboarding.
  Get.offAllNamed(AppRoutes.boarding);
}

/// Purane session ke cached controllers hata do taaki naye user ke liye
/// onboarding/home fresh controllers (fresh state) ke saath chale.
///
/// `WaterController` ko delete NAHI karte: uska `AnimationController` abhi
/// mounted Home wave se juda hota hai — sirf uski values reset karte hain.
void _clearCachedControllers() {
  Get.delete<Homecontroller>(force: true);
  Get.delete<SettingController>(force: true);
  Get.delete<BoardingController>(force: true);
  Get.delete<GenderselectionController>(force: true);
  Get.delete<WeightController>(force: true);
  Get.delete<ActivityController>(force: true);

  if (Get.isRegistered<WaterController>()) {
    final water = Get.find<WaterController>();
    water.updateTargetAmount(0);
    water.updateConsumedAmount(0);
  }
}

  Future<void> clearPrefData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear(); // saara local data remove karega
  }



  RxBool showLottie = false.obs;


  final addedML = 0.obs;

  void playAddWaterAnimation(int ml) {
    addedML.value = ml;
    showLottie.value = true;

    // auto hide after animation
    Future.delayed(const Duration(seconds: 3), () {
      showLottie.value = false;
    });
  }

final showGoalAnimation = false.obs;
void playGoalCompletedAnimation() {
    showGoalAnimation.value = true;

    Future.delayed(const Duration(seconds: 3), () {
      showGoalAnimation.value = false;
    });
  }


  Future<void> _initFCMAfterUI() async {
    try {
      // Logout → naya login par Homecontroller dobara banta hai; default
      // Firebase app pehle se ho to dobara initialize karne ki zarurat nahi.
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }

      await FCMService.init();
      await FCMService.subscribeToAllUsers();

      debugPrint("✅ FCM initialized safely after UI");
    } catch (e) {
      debugPrint("⚠️ FCM skipped (offline / error): $e");
    }
  }

  @override
  void onReady() {
    super.onReady();

    // 🔥 UI ke baad FCM init
    Future.delayed(const Duration(seconds: 2), () async {
      await _initFCMAfterUI();
    });
  }

}

