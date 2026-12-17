import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/model/quick_add_request.dart';
import 'package:watertime/model/reminder_payload.dart';
import 'package:watertime/presentation/routes/app_pages.dart';
import 'package:watertime/services/notifications/notification_details.dart';
import 'package:watertime/services/reminder_actions.dart';

/// ⚡ Notification action ka **background isolate** handler.
///
/// Android jab app process kill ho chuka ho tab bhi ye function chalta hai,
/// isliye yahan koi GetX controller / snackbar / navigation nahi hoti —
/// sirf DB + SharedPreferences (`ReminderActions` ke through).
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  try {
    await NotificationService.handleNotificationResponse(
      response,
      fromBackground: true,
    );
  } catch (e) {
    debugPrint('❌ Error in background notification action: $e');
  }
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  /// Plugin is isolate me initialize hua ya nahi.
  /// (AlarmManager callback ka background isolate alag hota hai -> wahan
  ///  plugin ko dobara initialize karna padta hai.)
  static bool _initialized = false;

  /// Snooze kitni baar tak allowed hai — iske baad `⏰ 15 min` action hide.
  static const int maxSnoozeCount = 3;

  /// Notification body tap se aaya quick add request.
  /// HomeView ise postFrame me consume karke Quick Add sheet dikhata hai.
  static final Rx<QuickAddRequest?> pendingQuickAdd =
      Rx<QuickAddRequest?>(null);

  /// Cold start (app kill) me `done` tap se add hua water.
  ///
  /// DB add `main()` me hi ho jata hai (UI ready nahi hoti), lekin UNDO
  /// snackbar Home ke ready hone par dikhana hota hai — HomeView ise postFrame
  /// me ek baar consume karta hai.
  static final Rx<QuickAddRequest?> pendingUndoRequest =
      Rx<QuickAddRequest?>(null);

  /// HomeView register karta hai — app pehle se Home par ho to postFrame
  /// dobara nahi chalta, isliye sheet seedha is presenter se dikhti hai.
  /// (Service me UI import na aaye isliye callback.)
  static void Function(QuickAddRequest request)? quickAddPresenter;

  /// Android notification channel ka id.
  ///
  /// ⚠️ Android me channel ki sound / importance ek baar create hone ke baad
  /// change NAHI hoti. Purane installs par custom "alarm" ringtone hatane ke liye
  /// channel id bump karna zaroori hai (v2 -> v3), warna naya sound apply hi nahi hota.
  static const String waterChannelId = 'water_channel_v3';
  static const String waterChannelName = AppString.waterReminderChannelName;
  static const String waterChannelDescription =
      AppString.waterReminderChannelDescription;

  /// Android 12+ par exact alarm bina permission ke allow nahi hote.
  /// Permission ho to exact, warna inexact (bina permission ke bhi chalta hai) -
  /// isse notification schedule SILENTLY FAIL nahi hoti.
  static Future<AndroidScheduleMode> _scheduleMode() async {
    if (!Platform.isAndroid) return AndroidScheduleMode.exactAllowWhileIdle;
    try {
      final androidImpl = _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final canExact = await androidImpl?.canScheduleExactNotifications();
      return (canExact ?? false)
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
  }

  final AppDatabase database;

  NotificationService(this.database);

  // ⚡ INSTANT NOTIFICATION (FCM → Local bridge)
  static Future<void> showInstantNotification({
    required String title,
    required String body,
  }) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'fcm_default_channel', // channel id
      AppString.fcmChannelName, // channel name
      channelDescription: AppString.fcmChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );

    const NotificationDetails notificationDetails =
        NotificationDetails(android: androidDetails);

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000, // unique id
      title,
      body,
      notificationDetails,
    );
  }

  // ---------------------------------------------------------------------------
  // Initialize + notification response handling
  // ---------------------------------------------------------------------------

  static Future<void> initialize() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    const settings = InitializationSettings(android: android, iOS: ios);

    await _notifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (NotificationResponse response) =>
          handleNotificationResponse(response),
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    _initialized = true;
    await _createNotificationChannel();
  }

  /// Notification tap / action ka **single** handler (foreground + background).
  ///
  /// body tap -> prefilled Quick Add sheet
  /// `done`   -> water add (+ UNDO snackbar, foreground me)
  /// `snooze` -> 15 min baad wahi reminder
  static Future<void> handleNotificationResponse(
    NotificationResponse response, {
    bool fromBackground = false,
  }) async {
    final actionId = response.actionId ?? '';
    final payload = ReminderPayload.parse(response.payload);

    debugPrint(
      '🔔 Notification response -> '
      '"${actionId.isEmpty ? 'body-tap' : actionId}" '
      '(background: $fromBackground), payload: ${response.payload}',
    );

    switch (actionId) {
      case 'done':
        if (payload != null) {
          await ReminderActions.addWater(
            ml: payload.ml,
            reminderId: payload.reminderId,
            scheduledTime: payload.scheduledTime,
            fromBackground: fromBackground,
          );
        }
        break;
      case 'snooze':
        if (payload != null) {
          await ReminderActions.snoozeFromPayload(payload);
        }
        break;
      default:
        // Body tap -> app kholo + prefilled Quick Add sheet
        if (payload != null) {
          if (fromBackground) {
            // Main isolate zinda nahi -> prefs me cache, launch par utha lenge.
            await ReminderActions.savePendingQuickAdd(
              payload.toQuickAddRequest(),
            );
          } else {
            final request = payload.toQuickAddRequest();
            pendingQuickAdd.value = request;
            await ReminderActions.clearPendingQuickAdd();
            if (Get.currentRoute != AppRoutes.home) {
              Get.toNamed(AppRoutes.home);
            }

            // App already Home par ho to sheet turant dikhao; warna HomeView
            // ka postFrame `pendingQuickAdd` consume karega (fallback).
            final presenter = quickAddPresenter;
            if (presenter != null) {
              pendingQuickAdd.value = null;
              try {
                presenter(request);
              } catch (e) {
                debugPrint('⚠️ Quick add sheet could not open: $e');
                pendingQuickAdd.value = request;
              }
            }
          }
        }
        break;
    }

    // Sirf action press par notification hatao.
    // ⚠️ Body tap par Android khud dismiss karta hai; yahan cancel karne se
    //    iOS ka daily zonedSchedule reminder bhi cancel ho jata tha.
    if (actionId == 'done' || actionId == 'snooze') {
      await _notifications.cancel(response.id ?? 0);
    }
  }

  /// App kill state me notification tap se launch hui ho to response uthao.
  ///
  /// `main()` me `initialize()` ke baad aur `runApp` se pehle call hota hai.
  ///
  /// ⚠️ Killed state me plugin **koi callback nahi** deta (Dart ka method-call
  /// handler us waqt tak register hi nahi hota), isliye response sirf
  /// `getNotificationAppLaunchDetails()` se milta hai. Aur `showsUserInterface:
  /// true` wale actions (`done` / `snooze`) bhi isi raste aate hain — isliye
  /// yahan `actionId` handle karna zaroori hai, warna sirf app khulti hai aur
  /// kuch add nahi hota.
  static Future<void> captureLaunchQuickAdd() async {
    try {
      await _ensureInitialized();

      final launchDetails =
          await _notifications.getNotificationAppLaunchDetails();
      final launchedFromNotification =
          launchDetails?.didNotificationLaunchApp == true;
      final response = launchDetails?.notificationResponse;

      debugPrint(
        '🚀 Launch check -> launchedFromNotification: $launchedFromNotification, '
        'action: "${response?.actionId ?? ''}", payload: ${response?.payload}',
      );

      if (launchedFromNotification && response != null) {
        await _handleColdStartResponse(response);
      }

      // Background isolate ne cache kiya ho (broadcast action path) to wo bhi utha lo.
      pendingQuickAdd.value ??= await ReminderActions.takePendingQuickAdd();

      if (pendingQuickAdd.value != null) {
        debugPrint(
          '💧 Quick add ready: ${pendingQuickAdd.value!.ml} ml '
          '(reminder ${pendingQuickAdd.value!.reminderId})',
        );
      }
    } catch (e) {
      debugPrint('⚠️ captureLaunchQuickAdd failed: $e');
    }
  }

  /// Cold-start launch response ko process karo.
  ///
  /// UI (GetX / GetMaterialApp) abhi bani nahi hoti, isliye yahan:
  /// * `done`   -> DB me water add (UI sync/snackbar baad me HomeView karta hai)
  /// * `snooze` -> the same reminder again after 15 minutes
  /// * body tap -> `pendingQuickAdd` (HomeView shows a prefilled sheet after
  ///   the first frame)
  static Future<void> _handleColdStartResponse(
    NotificationResponse response,
  ) async {
    final actionId = response.actionId ?? '';
    final payload = ReminderPayload.parse(response.payload);

    if (payload == null) {
      debugPrint(
        '⚠️ Cold start: could not parse the notification payload '
        '(action: "$actionId") -> nothing to do',
      );
      return;
    }

    switch (actionId) {
      case 'done':
        final added = await ReminderActions.addWater(
          ml: payload.ml,
          reminderId: payload.reminderId,
          scheduledTime: payload.scheduledTime,
          // UI ready nahi hai -> sirf DB. UNDO snackbar HomeView dikhata hai.
          fromBackground: true,
        );
        if (added) {
          debugPrint('✅ Cold start: +${payload.ml} ml added (reminder '
              '${payload.reminderId})');
          pendingUndoRequest.value = payload.toQuickAddRequest();
        }
        break;
      case 'snooze':
        await ReminderActions.snoozeFromPayload(payload);
        break;
      default:
        // Body tap -> HomeView postFrame me prefilled Quick Add sheet.
        pendingQuickAdd.value = payload.toQuickAddRequest();
        break;
    }
  }

  /// Reminder notification ke details ek hi jagah se bante hain, taaki normal
  /// app isolate aur AlarmManager background isolate me same notification dikhe.
  static NotificationDetails _waterReminderDetails({
    required String amount,
    int snoozeCount = 0,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        waterChannelId,
        waterChannelName,
        channelDescription: waterChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        // sound specify nahi kar rahe -> phone ka apna default sound bajta hai.
        playSound: true,
        visibility: NotificationVisibility.public,
        enableVibration: true,
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            'done',
            AppString.doneAction(amount),
            showsUserInterface: true,
            cancelNotification: true,
          ),
          if (snoozeCount < maxSnoozeCount)
            AndroidNotificationAction(
              'snooze',
              AppString.snoozeAction,
              showsUserInterface: true,
              cancelNotification: true,
            ),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  static String _reminderBody(String amount, int snoozeCount) {
    final body = AppString.notificationBody(amount);
    return snoozeCount > 0
        ? AppString.notificationBodySnoozed(body)
        : body;
  }

  static String _waterReminderPayload({
    required int id,
    required String amount,
    int? hour,
    int? minute,
    int snoozeCount = 0,
    DateTime? scheduledFor,
  }) {
    return jsonEncode(<String, dynamic>{
      'scheduled_time': (scheduledFor ?? DateTime.now()).millisecondsSinceEpoch,
      'water_ml': amount,
      'reminder_id': id,
      if (hour != null) 'hour': hour,
      if (minute != null) 'minute': minute,
      'snooze_count': snoozeCount,
    });
  }

  /// Background isolate (AlarmManager callback) me plugin ko initialize karna
  /// padta hai. Wahan callbacks pass NAHI karte - warna main isolate ke
  /// registered notification-response handles overwrite ho jate hain.
  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _notifications.initialize(settings);
    _initialized = true;
  }

  /// Notification TURANT dikhao (schedule nahi).
  ///
  /// Ye AlarmManager callback se bhi call hoti hai jab app kill ho chuka hota
  /// hai, isliye yahan koi GetX controller / UI dependency use nahi hoti.
  static Future<void> showWaterReminder({
    required int id,
    required String amount,
    int? hour,
    int? minute,
    int snoozeCount = 0,
  }) async {
    await _ensureInitialized();
    await _createNotificationChannel();
    await _notifications.show(
      id,
      AppString.notificationTitle,
      _reminderBody(amount, snoozeCount),
      _waterReminderDetails(amount: amount, snoozeCount: snoozeCount),
      payload: _waterReminderPayload(
        id: id,
        amount: amount,
        hour: hour,
        minute: minute,
        snoozeCount: snoozeCount,
      ),
    );
  }

  /// iOS / fallback ke liye daily reminder (zonedSchedule).
  /// Android ka main path `ReminderAlarmService` (AlarmManager) hai.
  static Future<void> scheduleWaterReminder({
    required int id,
    required TimeOfDay time,
    required String amount,
  }) async {
    debugPrint(
        'Scheduling water reminder: $id at ${time.hour}:${time.minute} for $amount ML');

    try {
      final scheduleMode = await _scheduleMode();
      final now = tz.TZDateTime.now(tz.local);
      var scheduledTime = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        time.hour,
        time.minute,
      );
      if (scheduledTime.isBefore(now)) {
        scheduledTime = scheduledTime.add(const Duration(days: 1));
      }
      debugPrint('Scheduling notification for: $scheduledTime');

      await _notifications.zonedSchedule(
        id,
        AppString.notificationTitle,
        _reminderBody(amount, 0),
        scheduledTime,
        _waterReminderDetails(amount: amount),
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.time,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: _waterReminderPayload(
          id: id,
          amount: amount,
          hour: time.hour,
          minute: time.minute,
          scheduledFor: scheduledTime,
        ),
      );
    } catch (e) {
      debugPrint("Error scheduling notification: $e");
    }
  }

  static Future<void> cancelReminder(int id) async {
    await _notifications.cancel(id);
  }

  static Future<void> cancelAllReminders() async {
    await _notifications.cancelAll();
  }

  static Future<void> _createNotificationChannel() async {
    final androidImpl = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return;

    // Purane channels delete karo jinki custom "alarm" ringtone set thi.
    // (Channel sound immutable hoti hai, isliye same id par naya sound apply
    //  nahi hota - is baar naya id waterChannelId use ho raha hai.)
    for (final oldChannelId in const <String>[
      'water_channel',
      'water_channel_v1',
      'water_channel_v2',
    ]) {
      await androidImpl.deleteNotificationChannel(oldChannelId);
    }

    const androidChannel = AndroidNotificationChannel(
      waterChannelId,
      waterChannelName,
      importance: Importance.high,
      playSound: true,
      // sound: null -> phone ka default notification sound
      enableVibration: true,
      description: waterChannelDescription,
    );

    await androidImpl.createNotificationChannel(androidChannel);
  }

  static Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      final result = await _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      return result ?? false;
    } else if (Platform.isIOS) {
      final result = await _notifications
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          );
      return result ?? false;
    }
    return false;
  }

  /// Notifications can be turned OFF in Android 13+ / OEM settings (also after
  /// an app update). When OFF, alarms still get scheduled but nothing is ever
  /// shown — that is why the Settings "test notification" tile checks this.
  static Future<bool> areNotificationsEnabled() async {
    // iOS never reports the toggle to the plugin, so ask the OS directly.
    if (Platform.isIOS) {
      try {
        return (await Permission.notification.status).isGranted;
      } catch (e) {
        debugPrint('⚠️ areNotificationsEnabled (iOS) check failed: $e');
        return true;
      }
    }
    if (!Platform.isAndroid) return true;
    try {
      final androidImpl = _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      return await androidImpl?.areNotificationsEnabled() ?? true;
    } catch (e) {
      debugPrint('⚠️ areNotificationsEnabled check failed: $e');
      return true;
    }
  }

  /// Notification permission pakka karo — reminder save karne se **pehle**
  /// gating ke liye.
  ///
  /// * Permission already ON  -> `true` (koi dialog nahi).
  /// * Permission OFF         -> OS ka permission dialog dikhta hai.
  /// * Permanent deny / dialog nahi aaya -> `false`; caller
  ///   [openNotificationSettings] se user ko settings par bhej sakta hai.
  ///
  /// Return `true` sirf tab jab notification permission mil chuki ho.
  static Future<bool> ensureNotificationPermission() async {
    if (await areNotificationsEnabled()) return true;

    final granted = await requestPermissions();
    return granted || await areNotificationsEnabled();
  }

  /// App ki notification settings (system screen) kholo.
  static Future<void> openNotificationSettings() async {
    try {
      await openAppSettings();
    } catch (e) {
      debugPrint('⚠️ Could not open the app notification settings: $e');
    }
  }

  static Future<void> showTestNotification() async {
    const androidDetails = AndroidNotificationDetails(
      waterChannelId,
      waterChannelName,
      channelDescription: waterChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true, // phone's default notification sound
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    await _notifications.show(
      999,
      AppString.testNotificationTitle,
      AppString.testNotificationBody,
      const NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
    );
  }

  static Future<List<PendingNotificationRequest>>
      getPendingNotifications() async {
    return await _notifications.pendingNotificationRequests();
  }

  // Get all scheduled notifications with details
  static Future<Map<int, NotificationDetailModel>>
      getAllScheduledNotifications() async {
    final pending = await getPendingNotifications();
    final Map<int, NotificationDetailModel> notifications = {};

    for (var notification in pending) {
      try {
        final payload = notification.payload != null
            ? jsonDecode(notification.payload!)
            : {};

        final scheduledTime =
            payload is Map ? (payload['scheduled_time'] as int? ?? 0) : 0;

        debugPrint(
            'Notification ID: ${notification.id}, Scheduled Time: $scheduledTime');

        notifications[notification.id] = NotificationDetailModel(
          id: notification.id,
          title: notification.title,
          body: notification.body,
          scheduledTime: scheduledTime > 0
              ? DateTime.fromMillisecondsSinceEpoch(scheduledTime)
              : null,
          reminderId:
              payload is Map ? payload['reminder_id'] as int? : null,
          waterML: payload is Map ? payload['water_ml'] as String? : null,
        );
      } catch (e) {
        debugPrint('Error parsing notification payload: $e');
        notifications[notification.id] = NotificationDetailModel(
          id: notification.id,
          title: notification.title,
          body: notification.body,
        );
      }
    }

    return notifications;
  }

  static Future<void> deleteAllNotifications() async {
    try {
      // Pending + delivered notifications, dono clear ho jate hain.
      await _notifications.cancelAll();
    } catch (e) {
      debugPrint('Error deleting notifications: $e');
      throw Exception('Failed to delete notifications: $e');
    }
  }
}

