import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:watertime/services/notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint("📩 Background message: ${message.notification?.title}");
}




class FCMService {
  static final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  /// Ek hi process me sirf ek baar init (warna logout/login par `onMessage`
  /// listeners duplicate ho jate hain aur notification do baar aati hai).
  static bool _initialized = false;

  /// 🔥 CALL ONLY AFTER runApp()
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      // 🔐 Permission
      await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      // ⚠️ TOKEN FETCH WITH TIMEOUT
      final token = await _fcm
          .getToken()
          .timeout(const Duration(seconds: 5));

      debugPrint("🔥 FCM TOKEN: $token");

      // 🔄 Token refresh
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        debugPrint("🔁 Token refreshed: $newToken");
      });

      // 📲 Foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        if (message.notification != null) {
          NotificationService.showInstantNotification(
            title: message.notification!.title ?? "Water Time",
            body: message.notification!.body ?? "Drink water 💧",
          );
        }
      });
    } catch (e) {
      // ⚠️ NET OFF → SILENT FAIL
      debugPrint("⚠️ FCM init failed (offline): $e");
    }
  }

  /// 📡 Topic subscribe (SAFE)
  static Future<void> subscribeToAllUsers() async {
    try {
      await FirebaseMessaging.instance
          .subscribeToTopic('all_users')
          .timeout(const Duration(seconds: 5));

      debugPrint("✅ Subscribed to all_users");
    } catch (e) {
      debugPrint("⚠️ Topic subscribe skipped (offline)");
    }
  }
}

