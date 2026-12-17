import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/pref_helper.dart';
import 'package:watertime/database/app_database.dart';
import '../routes/app_pages.dart';

class GenderselectionController extends GetxController {

  RxBool isMaleSelected = false.obs;
  RxBool isFemaleSelected = false.obs;
  RxString genderSelection = ''.obs;

  /// ⚠️ Live singleton — logout ke baad `AppDatabase.closeDb()` purani
  /// connection band kar deta hai, isliye field me cache nahi karte.
  AppDatabase get db => AppDatabase();

  RxString userName = ''.obs;


Future<void> saveGenderAndNavigate() async {
  
   if (genderSelection.isEmpty) {
    Get.snackbar(AppString.error, AppString.pleaseSelectGender);
    return;
  }

  try {
    final insertedId = await db.insertUser(userName.value, gender: genderSelection.value);
    if (insertedId > 0) 
    {
      await PrefHelper.saveStep(3);
      Get.offAllNamed(AppRoutes.weight); 
    }
    else 
    {
      Get.snackbar(AppString.error, AppString.failedToSaveUser);
    }
  } catch (e) {
    // DB error chup-chaap na mare (button "dead" lagta tha).
    debugPrint('❌ saveGenderAndNavigate failed: $e');
    Get.snackbar(AppString.error, AppString.failedToSaveUser);
  }
}




  // Controller logic goes here
  @override
  void onInit() {
    super.onInit();
    db.getLatestUser().then((user) {
      if (user != null) {
        userName.value = user.name ?? '';
      }
    });
       
    }
    
    // Initialization code
  


  @override
  void onClose() {
    // Cleanup code when the controller is closed
    super.onClose();
  }


}