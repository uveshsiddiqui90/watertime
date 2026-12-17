import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/pref_helper.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/presentation/routes/app_pages.dart';

class BoardingController extends GetxController {
  /// ⚠️ Hamesha **live** singleton (`AppDatabase()`), field me cache nahi.
  /// Logout (`deleteDbFile`) purani connection close kar deta hai; cached
  /// instance "closed" reh jata tha aur "Get Started" par `insertUser` throw
  /// kar ke chup-chaap fail ho jata tha (app kill karne par hi chalta tha).
  AppDatabase get db => AppDatabase();

  Rx<TextEditingController> nameController = TextEditingController().obs;

  Future<void> saveUserAndNavigate() async {
    final name = nameController.value.text.trim();

    if (name.isEmpty) {
      Get.snackbar(AppString.error, AppString.nameCannotBeEmpty);
      return;
    }

    try {
      final insertedId = await db.insertUser(name);

      if (insertedId > 0) {
        await PrefHelper.saveStep(2); // ✅ Save current progress
        // ✅ User saved successfully
        Get.offAllNamed(AppRoutes.genderSelection);
        nameController.value.clear(); // Clear the text field.....
      } else {
        Get.snackbar(AppString.error, AppString.failedToSaveUser);
      }
    } catch (e) {
      // DB error chup-chaap mar na jaye — warna button "dead" lagta hai.
      debugPrint('❌ saveUserAndNavigate failed: $e');
      Get.snackbar(AppString.error, AppString.failedToSaveUser);
    }
  }

  // Controller logic goes here

  @override
  void onClose() {
    // Cleanup code when the controller is closed
    super.onClose();
  }
}
