import 'dart:io';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/pref_helper.dart';
import 'package:watertime/constants/theme.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/presentation/routes/app_pages.dart';
import 'package:watertime/services/notification_service.dart';
import 'package:watertime/services/reminder_actions.dart';
import 'package:watertime/services/reminder_alarm_service.dart';
import 'package:watertime/services/reset_service/resetservice.dart';


void main() async 
{
  WidgetsFlutterBinding.ensureInitialized();
  // ⚠️ android_alarm_manager_plus sirf Android par available hai. iOS / desktop
  // par ye call MissingPluginException deti hai -> runApp se pehle crash.
  if (Platform.isAndroid) {
    await AndroidAlarmManager.initialize();
  }
  // NOTE: Firebase / FCM init Homecontroller.onReady() me hota hai (UI ke baad),
  // taaki offline ya missing google-services.json par app start block na ho.
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Kolkata')); 
  await NotificationService.requestPermissions();
  await NotificationService.initialize();
  // 💧 App kill state me notification se launch hui ho to response capture karo:
  //    - body tap  -> pendingQuickAdd (HomeView postFrame prefilled sheet dikhata hai)
  //    - `done`    -> DB me water add (+ HomeView UNDO snackbar dikhata hai)
  //    - `snooze`  -> 15 min baad wahi reminder
  //    (Killed state me plugin callback nahi deta -> launch details hi source hai.)
  await NotificationService.captureLaunchQuickAdd();
  // 🧹 2 din se purani idempotency keys hatao (prefs bloat se bachav).
  ReminderActions.cleanUpOldHandledKeys();
  // NOTE: `AppDatabase` ko GetX me register NAHI karte — logout par
  // (`deleteDbFile` → `AppDatabase.closeDb()`) Get me purana (closed)
  // instance pada reh jata tha aur `Get.find<AppDatabase>()` se wahi band
  // connection milta tha. Har controller ab live `AppDatabase()` use karta hai.
  try {
    await MyApp.rescheduleAllNotifications();
  } catch (e) {
    debugPrint("Could not reschedule notifications: $e");
  }
  ResetService.scheduleMidnightReset();
  
  int step = await PrefHelper.getStep();

  String initialRoute;
  if (step == 1) {
    initialRoute = AppRoutes.boarding;     // Name Screen
  } else if (step == 2) {
    initialRoute = AppRoutes.genderSelection;   // Gender Screen
  } else if (step == 3) {
    initialRoute = AppRoutes.weight;   // Weight Screen
  } else {
    initialRoute = AppRoutes.home;     // Home Screen
  }
 runApp(MyApp(initialRoute: initialRoute,));
}

class MyApp extends StatelessWidget 
{
  final String initialRoute;
   const MyApp({super.key, required this.initialRoute});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) 
  {
    return ScreenUtilInit(
      designSize: Size(360, 690), // Yeh tumhara base design size hota hai (jaise Figma/Adobe XD ka)
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) 
      {
        return MediaQuery(
         data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.0),),
         child: GetMaterialApp(
           title: AppString.appName,
           initialRoute: initialRoute,
           getPages: AppPages.routes,
          //  theme: ThemeData(
          //  colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          // ),
          theme: waterTheme,
          debugShowCheckedModeBanner: false,
          //home: BoardingView()  
          ),
       );
      });
    
  }

  static Future<void> rescheduleAllNotifications() async {
  final reminders = await AppDatabase().getAllReminders();

  // 🩺 Diagnostics: helps debug killed-state / screen-lock reminders.
  //    If this prints 0, the DB has no reminders (a reinstall/uninstall wipes
  //    the data), so the user has to add reminders again from Home.
  debugPrint('📅 Reschedule: ${reminders.length} reminder(s) found in DB');
  if (!await NotificationService.areNotificationsEnabled()) {
    debugPrint('🔕 WARNING: notifications are OFF -> allow notifications for '
        '"Water Time" in phone settings.');
  }
  // ⏰ "Alarms & reminders" OFF -> pehla alarm exact hoga (foreground
  //    allow-list) par background chain me OS use inexact (~1h window) bana
  //    deta hai -> killed state me reminder late/skip. Isliye saaf warning.
  if (Platform.isAndroid &&
      !await ReminderAlarmService.hasExactAlarmAccess()) {
    debugPrint('⏰ WARNING: "Alarms & reminders" access is OFF -> allow it in '
        'App info > Water Time, otherwise killed-state reminders can be '
        'delayed or skipped.');
  }

  // 🧹 Older builds scheduled daily reminders with `zonedSchedule`. Clear them
  // here, otherwise stale (duplicate) reminders keep firing after an update.
  // The AlarmManager path below is the single source of truth.
  await NotificationService.cancelAllReminders();

  // ⏰ Re-arm from the DB with the SAME logic as the resume self-heal
  //    (`rearmAllFromDb`). Isse app start par bhi "due now" alarm replace nahi
  //    hota -> jo reminder abhi-abhi bajne wala hai wo cancel ho kar kal ke
  //    liye nahi chala jata (killed-state "skip" bug).
  await ReminderAlarmService.rearmAllFromDb();
}

// NOTE: midnight reset is handled in ONE place only -> ResetService.resetConsumedAmountTask
// (old duplicate `MyApp.resetConsumedAmountTask` / `scheduleMidnightReset` / `forceMidnightTest`
//  were removed: they added 0.0 instead of resetting and collided with alarm id 0)
}