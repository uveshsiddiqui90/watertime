import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:watertime/model/quick_add_request.dart';

/// Water reminder notification ke payload ka strongly-typed roop.
///
/// Purana payload (backward compat):
/// `{"scheduled_time": 123, "water_ml": "200", "reminder_id": 1}`
///
/// Naya payload (v2) me extra keys: `hour`, `minute`, `snooze_count`.
class ReminderPayload {
  /// Reminder id (notification id bhi yahi hai).
  final int reminderId;

  /// Amount numeric roop me (`water_ml` string payload se parse hota hai).
  final int ml;

  /// Amount jaisa notification me dikhana hai (`'200'`, `'175'` ...).
  final String amount;

  /// Notification fire time (epoch ms) — idempotency key ka hissa.
  final int scheduledTime;

  /// Reminder ka daily slot (snooze ke baad chain dobara lagane ke liye).
  final int? hour;
  final int? minute;

  /// Kitni baar snooze ho chuka hai (body me `(snoozed)` suffix, action hide).
  final int snoozeCount;

  const ReminderPayload({
    required this.reminderId,
    required this.ml,
    required this.amount,
    required this.scheduledTime,
    this.hour,
    this.minute,
    this.snoozeCount = 0,
  });

  QuickAddRequest toQuickAddRequest() => QuickAddRequest(
        ml: ml,
        reminderId: reminderId,
        scheduledTime: scheduledTime,
      );

  /// Payload JSON parse karo. Invalid / khaali payload par `null`.
  static ReminderPayload? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;

      final amount = '${data['water_ml'] ?? ''}'.trim();
      final ml = int.tryParse(amount) ?? 0;
      if (ml <= 0) return null;

      final reminderId = int.tryParse('${data['reminder_id'] ?? ''}') ?? 0;
      final scheduledTime = int.tryParse('${data['scheduled_time'] ?? ''}') ??
          DateTime.now().millisecondsSinceEpoch;

      return ReminderPayload(
        reminderId: reminderId,
        ml: ml,
        amount: amount,
        scheduledTime: scheduledTime,
        hour: int.tryParse('${data['hour'] ?? ''}'),
        minute: int.tryParse('${data['minute'] ?? ''}'),
        snoozeCount: int.tryParse('${data['snooze_count'] ?? ''}') ?? 0,
      );
    } catch (e) {
      debugPrint('⚠️ Reminder payload parse failed: $e');
      return null;
    }
  }
}
