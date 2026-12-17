import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/widgets.dart';
import 'package:watertime/presentation/home/homecontroller.dart';
import 'package:watertime/services/notification_service.dart';
import 'package:watertime/services/reminder_alarm_service.dart';
import 'package:watertime/settings/setting_controller.dart';

class SettingView extends StatelessWidget {
  
  final SettingController settingController = Get.put(SettingController());
  final Homecontroller homecontroller  = Get.put(Homecontroller());

  SettingView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppString.editProfile),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [

            /// 👤 Name Input
            TextField(
              controller: settingController.nameTxt.value,
              decoration: InputDecoration(
                labelText: AppString.nameLabel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
                prefixIcon: Icon(Icons.person_2_outlined),
              ),
              onChanged: (String name){
                homecontroller.userName.value = name;
              },
            ),
            SizedBox(height: 16),

            /// ⚖️ Weight Input
            TextField(
             controller: settingController.weightTxt.value,
             keyboardType: TextInputType.number,
             readOnly: true, // Make it read-only to prevent manual input
              onTap: () {
                showDialog(
                  context: context,
                  builder: (_) => WeightPickerDialog(initialWeight: settingController.userWeight.toInt(),),
                );
              },
              
                           //  enabled: false,
             decoration: InputDecoration(
               labelText: AppString.weightKgLabel,
                prefixIcon: Icon(Icons.fitness_center_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
                
                           
             ),
                           ),
            SizedBox(height: 20.h),
  /// 🚻 Gender Selection
            Obx(() => Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
            
                          Row(children: [
                            GestureDetector(
                              onTap: (){
                               settingController.selectedGender.value = AppString.male;
                              },
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.rectangle,
                                  color: settingController.selectedGender.value == AppString.male ? Colors.blue : Colors.transparent,
                                  border: Border.all(
                                    width: 1
                                ),
                              ),
                              child: Center(
                                 child: Icon(
                                  Icons.check,
                                  size: 16,
                                  color: settingController.selectedGender.value == AppString.male ? Colors.white : Colors.transparent,
                              ),
                            ))),
                            SizedBox(width: 5.w,),
                            
                            Text(AppString.male, style: TextStyle(fontSize: 16)),
                           ],),
                          Row(children: [
                            InkWell(
                              onTap: (){
                                settingController.selectedGender.value = AppString.female;
                              },
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.rectangle,
                                  color:settingController.selectedGender.value == AppString.female ? Colors.blue : Colors.transparent,
                                  border: Border.all(
                                    width: 1
                                ),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.check,
                                     size: 16,
                        color: settingController.selectedGender.value == AppString.female ? Colors.white : Colors.transparent,
                    ),
                  )
                    
                    ),
                    
            ),
            SizedBox(width: 5.w,),
                Text(AppString.female, style: TextStyle(fontSize: 16)),
            
            ]  ),
                
              ],)),


                SizedBox(height: 24),

            /// ⏰ Reminder permissions
            /// On Android 12+, the OS delays or blocks reminders without the
            /// exact alarm permission and the battery optimization exemption
            /// (especially when the app is killed). Both are enabled here in a
            /// single tap.
            Card(
              elevation: 0,
              color: const Color(0xFFEAF2FE),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.alarm_on,
                  color: Color(0xFF2F80ED),
                ),
                title: Text(
                  AppString.reminderPermissions,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  AppString.reminderPermissionsBody,
                  style: TextStyle(fontSize: 11.sp),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final exact =
                      await ReminderAlarmService.requestExactAlarmPermission();
                  final battery = await ReminderAlarmService
                      .requestIgnoreBatteryOptimizations();
                  if (!context.mounted) return;

                  final allGood = exact && battery;
                  Get.snackbar(
                    allGood ? AppString.remindersReady : AppString.permissionNeeded,
                    allGood
                        ? AppString.remindersReadyBody
                        : AppString.permissionNeededBody(
                            exact: exact,
                            battery: battery,
                          ),
                    snackPosition: SnackPosition.TOP,
                    duration: const Duration(seconds: 4),
                    margin: EdgeInsets.all(12.w),
                  );
                },
              ),
            ),
            SizedBox(height: 12.h),

            /// 🔔 Test notification
            /// Lets the user instantly verify notification permission and the
            /// notification channel without waiting for the next reminder.
            Card(
              elevation: 0,
              color: const Color(0xFFEAF2FE),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.notifications_active_outlined,
                  color: Color(0xFF2F80ED),
                ),
                title: Text(
                  AppString.testNotificationTile,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  AppString.testNotificationTileBody,
                  style: TextStyle(fontSize: 11.sp),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final enabled =
                      await NotificationService.areNotificationsEnabled();
                  if (!context.mounted) return;

                  if (!enabled) {
                    // Permission OFF -> the notification can never be shown.
                    Get.snackbar(
                      AppString.notificationsOff,
                      AppString.notificationsOffBody,
                      snackPosition: SnackPosition.TOP,
                      duration: const Duration(seconds: 5),
                      margin: EdgeInsets.all(12.w),
                    );
                    await openAppSettings();
                    return;
                  }

                  await NotificationService.showTestNotification();
                  if (!context.mounted) return;
                  Get.snackbar(
                    AppString.testNotificationSent,
                    AppString.testNotificationSentBody,
                    snackPosition: SnackPosition.TOP,
                    duration: const Duration(seconds: 4),
                    margin: EdgeInsets.all(12.w),
                  );
                },
              ),
            ),
            SizedBox(height: 12.h),

            /// ✅ Save Button
            ElevatedButton.icon(
              icon: Icon(Icons.save),
              label: Text(AppString.saveChanges),
              style: ElevatedButton.styleFrom(
                minimumSize: Size(double.infinity, 50),
              ),
              onPressed: () async{
                // await settingController.db.insertUser(settingController.nameTxt.value.text,
                // weight: double.tryParse(settingController.weightTxt.value.text),
                // gender: settingController.selectedGender.value.isNotEmpty ? settingController.selectedGender.value : ''
                // );
                await settingController.db.updateUserData(
                  settingController.userId.value,
                  name:  settingController.nameTxt.value.text,
                  weight: double.tryParse(settingController.weightTxt.value.text),
                  gender: settingController.selectedGender.value.isNotEmpty ? settingController.selectedGender.value : ''
                );
                settingController.updateTagetAmount();

                Get.back();
           
              },
            ),

      ],),
            
          
          
    ),
    );
    
  }
}
