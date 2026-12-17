/// Notification body tap se aaya "quick add" request.
///
/// Sheet me amount prefilled dikhane ke liye aur (app kill ho jaye to)
/// SharedPreferences me cache karne ke liye use hota hai.
class QuickAddRequest {
  /// Reminder ka suggested amount (ml).
  final int ml;

  /// DB reminder id (notification id bhi yahi hoti hai).
  final int reminderId;

  /// Notification fire time (epoch ms) — payload ka `scheduled_time`.
  /// Idempotency key me use hota hai, taaki ek notification ek hi baar add ho.
  final int scheduledTime;

  const QuickAddRequest({
    required this.ml,
    required this.reminderId,
    required this.scheduledTime,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'water_ml': ml,
        'reminder_id': reminderId,
        'scheduled_time': scheduledTime,
        'saved_at': DateTime.now().millisecondsSinceEpoch,
      };

  /// JSON se request banao. Invalid / khaali amount par `null`.
  static QuickAddRequest? fromJson(Map<String, dynamic> json) {
    final ml = int.tryParse('${json['water_ml'] ?? ''}') ?? 0;
    if (ml <= 0) return null;

    final reminderId = int.tryParse('${json['reminder_id'] ?? ''}') ?? 0;
    final scheduledTime = int.tryParse('${json['scheduled_time'] ?? ''}') ??
        DateTime.now().millisecondsSinceEpoch;

    return QuickAddRequest(
      ml: ml,
      reminderId: reminderId,
      scheduledTime: scheduledTime,
    );
  }
}
