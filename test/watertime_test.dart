// Unit tests for Water Time core logic.
// (the old default counter test was removed - it did not compile with `MyApp`)

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/waterprogress_indicator/waterprogress_controller.dart';
import 'package:watertime/model/quick_add_request.dart';
import 'package:watertime/model/reminder_payload.dart';
import 'package:watertime/presentation/home/homecontroller.dart' as home;
import 'package:watertime/services/reminder_actions.dart';

void main() {
  // Homecontroller is created together with WaterController, which holds an
  // AnimationController (ticker) -> the scheduler binding is required.
  TestWidgetsFlutterBinding.ensureInitialized();

  // The controller is built directly here (without the GetX lifecycle) — these
  // tests only call pure helpers: no DB / plugin / notification calls.
  late home.Homecontroller homeController;

  setUpAll(() {
    homeController = home.Homecontroller();
  });

  group('calculateWaterTarget', () {
    test('male: 35 ml per kg', () {
      expect(
          homeController.calculateWaterTarget(weightInKg: 70, gender: 'male'),
          2450);
    });

    test('female: 31 ml per kg', () {
      expect(
          homeController.calculateWaterTarget(
              weightInKg: 60, gender: 'female'),
          1860);
    });

    test('gender case-insensitive & unknown gender falls back to female', () {
      expect(
          homeController.calculateWaterTarget(weightInKg: 50, gender: 'MALE'),
          1750);
      expect(
          homeController.calculateWaterTarget(weightInKg: 50, gender: ''), 1550);
    });
  });

  group('formatTime (home controller helper)', () {
    test('formats midnight as 12:xx AM', () {
      expect(homeController.formatTime(const TimeOfDay(hour: 0, minute: 5)),
          '12:05 AM');
    });

    test('formats afternoon as 12h with padded minutes', () {
      expect(homeController.formatTime(const TimeOfDay(hour: 13, minute: 7)),
          '01:07 PM');
    });

    test('null returns placeholder', () {
      expect(homeController.formatTime(null), '--:--');
    });
  });

  group('getTimeRemaining (home controller helper)', () {
    test('returns minutes-only string for short gap', () {
      final inOneMinute = DateTime.now().add(const Duration(minutes: 1));
      final result = homeController.getTimeRemaining(
        TimeOfDay(hour: inOneMinute.hour, minute: inOneMinute.minute),
      );
      expect(result, contains('minute'));
    });
  });

  group('next reminder card strings', () {
    test('label tells the user this is the next reminder', () {
      expect(AppString.nextReminderLabel, contains('Next reminder'));
    });

    test('summary shows time + amount on a single line', () {
      expect(AppString.nextReminderSummary('10:30 AM', '200'),
          '10:30 AM - 200 ml');
    });

    test('timeRemaining renders the countdown as "In ..."', () {
      expect(AppString.timeRemaining('1 h 20 m'), 'In 1 h 20 m');
    });
  });

  group('WaterController', () {
    test('percentage is 0 (not NaN) when target is 0', () {
      final controller = WaterController();
      expect(controller.percentage, 0.0);
      expect(controller.percentage.isNaN, isFalse);
    });

    test('percentage clamps between 0 and 1', () {
      final controller = WaterController();
      controller.updateTargetAmount(2000);
      controller.updateConsumedAmount(1000);
      expect(controller.percentage, closeTo(0.5, 0.001));

      controller.addToConsumedAmount(5000);
      expect(controller.percentage, 1.0); // never above 100%
    });

    test('consumed amount never exceeds target', () {
      final controller = WaterController();
      controller.updateTargetAmount(1000);
      controller.updateConsumedAmount(5000);
      expect(controller.consumedAmount.value, 1000);
    });

    test('lowering the target also clamps consumed amount', () {
      final controller = WaterController();
      controller.updateTargetAmount(3000);
      controller.updateConsumedAmount(2500);
      controller.updateTargetAmount(1200);
      expect(controller.consumedAmount.value, 1200);
    });
  });

  group('ReminderPayload.parse', () {
    test('parses v2 payload (hour/minute/snooze_count)', () {
      final payload = ReminderPayload.parse(
        '{"scheduled_time":1712345678901,"water_ml":"200","reminder_id":7,'
        '"hour":9,"minute":30,"snooze_count":2}',
      );

      expect(payload, isNotNull);
      expect(payload!.ml, 200);
      expect(payload.amount, '200');
      expect(payload.reminderId, 7);
      expect(payload.scheduledTime, 1712345678901);
      expect(payload.hour, 9);
      expect(payload.minute, 30);
      expect(payload.snoozeCount, 2);
    });

    test('legacy payload (no hour/minute/snooze) still parses', () {
      final payload = ReminderPayload.parse(
        '{"scheduled_time":1712345678901,"water_ml":"150","reminder_id":3}',
      );

      expect(payload, isNotNull);
      expect(payload!.ml, 150);
      expect(payload.hour, isNull);
      expect(payload.minute, isNull);
      expect(payload.snoozeCount, 0);
    });

    test('invalid / zero amount payload -> null', () {
      expect(ReminderPayload.parse(null), isNull);
      expect(ReminderPayload.parse(''), isNull);
      expect(ReminderPayload.parse('not-json'), isNull);
      expect(ReminderPayload.parse('{"water_ml":"0"}'), isNull);
    });
  });

  group('ReminderActions.handledKey (idempotency)', () {
    test('same notification + same day -> same key (double add blocked)', () {
      final day = DateTime(2026, 11, 25);

      expect(
        ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 1000, day: day),
        ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 1000, day: day),
      );
    });

    test('next day -> different key (daily repeat not blocked)', () {
      expect(
        ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 1000, day: DateTime(2026, 11, 25)),
        isNot(ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 1000, day: DateTime(2026, 11, 26))),
      );
    });

    test('different reminder / fire time -> different key', () {
      final day = DateTime(2026, 11, 25);

      expect(
        ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 1000, day: day),
        isNot(ReminderActions.handledKey(
            reminderId: 2, scheduledTime: 1000, day: day)),
      );
      expect(
        ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 1000, day: day),
        isNot(ReminderActions.handledKey(
            reminderId: 1, scheduledTime: 2000, day: day)),
      );
    });
  });

  group('QuickAddRequest', () {
    test('json round-trip keeps ml / reminder / scheduled time', () {
      const request =
          QuickAddRequest(ml: 250, reminderId: 4, scheduledTime: 123456);

      final restored = QuickAddRequest.fromJson(request.toJson());

      expect(restored, isNotNull);
      expect(restored!.ml, 250);
      expect(restored.reminderId, 4);
      expect(restored.scheduledTime, 123456);
    });

    test('zero / missing amount -> null', () {
      expect(QuickAddRequest.fromJson({'water_ml': '0'}), isNull);
      expect(QuickAddRequest.fromJson({}), isNull);
    });
  });
}
