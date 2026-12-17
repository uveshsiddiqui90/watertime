import 'package:get/get.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/presentation/routes/app_pages.dart';

class ActivityController extends GetxController {
  /// ⚠️ Live singleton — logout ke baad `AppDatabase.closeDb()` purani
  /// connection band kar deta hai, isliye field me cache nahi karte.
  AppDatabase get db => AppDatabase();

  /// Activity screen ke baad user ko Home par bhejta hai.
  void navigateToHomeView() {
    Get.offAllNamed(AppRoutes.home);
  }

  /// Latest user DB se load karta hai (onboarding ke baad Activity screen par).
  Future<void> getUser() async {
    await db.getLatestUser();
  }
}