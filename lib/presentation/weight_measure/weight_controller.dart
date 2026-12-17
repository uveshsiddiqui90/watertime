import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/pref_helper.dart';
import 'package:watertime/database/app_database.dart';
import 'package:watertime/presentation/routes/app_pages.dart';


class WeightController extends GetxController 
{
  final RxInt userWeight = 70.obs;
  RxString userName = ''.obs;
  RxString genderSelection = ''.obs;  

  /// ⚠️ Live singleton — logout ke baad `AppDatabase.closeDb()` purani
  /// connection band kar deta hai, isliye field me cache nahi karte.
  AppDatabase get db => AppDatabase();

  RxDouble baseAmount = 0.0.obs;

 Future<void> saveWeightandNavigate() async {
  
   if (userWeight.value <= 0) {
    Get.snackbar(AppString.error, AppString.pleaseSelectWeight);
    return;
  }

  try {
    final insertedId = await db.insertUser(userName.value,gender:genderSelection.value,weight: userWeight.value.toDouble()); 

    if (insertedId > 0) 
    {
      calculateDailyWaterRequirement();
      if(calculateDailyWaterRequirement() <= 0) {
        Get.snackbar(AppString.error, AppString.dailyRequirementPositive);
        return;
      }
       await PrefHelper.saveStep(4);
      Get.offAllNamed(AppRoutes.home,
      arguments: {'initialWaterGoal': calculateDailyWaterRequirement().toStringAsFixed(1)});
    }
  } catch (e) {
    // DB error chup-chaap na mare (button "dead" lagta tha).
    debugPrint('❌ saveWeightandNavigate failed: $e');
    Get.snackbar(AppString.error, AppString.failedToSaveUser);
  }
 }


double calculateDailyWaterRequirement() 
{
  baseAmount.value = userWeight.value.toDouble() * 0.033;
  
  // Gender adjustments (men typically need slightly more)
  if (genderSelection.value.toLowerCase() == AppString.male.toLowerCase()) {
    return baseAmount.value * 1.1; // 10% more for males
  } else if (genderSelection.value.toLowerCase() ==
      AppString.female.toLowerCase()) {
    return baseAmount.value * 0.9; // 10% less for females
  }
   return baseAmount.value; // Default if gender not specified
}


@override
  void onInit() {
    // Latest user DB se naam / gender prefill karo.
    super.onInit();
    db.getLatestUser().then((user) {
      if (user != null) {
        userName.value = user.name ?? '';
        genderSelection.value = user.gender ?? '';

        }});
        }
 

  }
