import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_time_picker_spinner/flutter_time_picker_spinner.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:lottie/lottie.dart';
import 'package:watertime/constants/app_image.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/constants/waterprogress_indicator/water_progress.dart';
import 'package:watertime/constants/waterprogress_indicator/waterprogress_controller.dart';
import 'package:watertime/model/quick_add_request.dart';
import 'package:watertime/presentation/home/homecontroller.dart';
import 'package:watertime/presentation/home/pending_reminder_card.dart';
import 'package:watertime/presentation/home/quick_add_sheet.dart';
import 'package:watertime/presentation/routes/app_pages.dart';
import 'package:watertime/services/notification_service.dart';
import 'package:watertime/services/reminder_actions.dart';
import 'package:watertime/services/reminder_alarm_service.dart';

class HomeView extends StatelessWidget 
{
  final Homecontroller homecontroller = Get.put(Homecontroller());
  final WaterController waterController = Get.put(WaterController());
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) 
    {
      // ✅ Yahan `updateConsumedAmount(homecontroller.waterConsumed.value)` NAHI chalana:
      //    pehle build par ye 0 hota tha aur asli progress ko 0 kar deta tha.
      //    Consumed amount Homecontroller.getConsumedAmount()/addWater() se sync hota hai.
      if (homecontroller.targetAmount.value > 0) {
        waterController.updateTargetAmount(homecontroller.targetAmount.value.toDouble());
        waterController.updateConsumedAmount(homecontroller.waterConsumed.value.toDouble());
      }

      // Notification body tap par sheet dikhane ka presenter register karo
      // (app pehle se Home par ho to postFrame dobara nahi chalta).
      NotificationService.quickAddPresenter =
          (request) => showQuickAddSheet(request: request);

      // ✅ Cold start (app kill) me `Done` dabaya ho to water add `main()` me
      //    ho chuka hota hai — yahan sirf UNDO snackbar dikhana baaki hai.
      final pendingUndo = NotificationService.pendingUndoRequest.value;
      if (pendingUndo != null) {
        NotificationService.pendingUndoRequest.value = null;
        ReminderActions.showAddedSnackbar(
          ml: pendingUndo.ml,
          reminderId: pendingUndo.reminderId,
          scheduledTime: pendingUndo.scheduledTime,
        );
      }

      // 💧 Notification body tap (app kill ya background) se aaya quick add
      //    request -> prefilled sheet. Request ek hi baar consume hoti hai.
      final pendingQuickAdd = NotificationService.pendingQuickAdd.value;
      if (pendingQuickAdd != null) {
        NotificationService.pendingQuickAdd.value = null;
        if (context.mounted) {
          _presentQuickAddSheet(pendingQuickAdd);
        }
      }
    });
    return Scaffold(
        key: _scaffoldKey,
        drawer: Drawer(
    child: ListView(
      padding: EdgeInsets.zero,
      children: [
        SizedBox(
          height: 150.h,
          child: DrawerHeader(
            decoration: BoxDecoration(
               gradient: LinearGradient(
                colors: [Colors.blue, Colors.blueAccent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
            ),
            ),
            curve: Curves.easeInOut,
            child: Padding(
              padding:  EdgeInsets.only(top: 20.h),
              child: Text(
                AppString.menu,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30.sp,
                ),
                textAlign: TextAlign.left,
              ),
            ),
          ),
        ),
        Card(
           shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
       elevation: 2,
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),

          child: ListTile(
            leading: Icon(Icons.history),
            title: Text(AppString.history),
            onTap: () {
              Get.toNamed(AppRoutes.userHistory);
            },
          ),
        ),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
          margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            leading: Icon(Icons.notifications_active),
            title: Text(AppString.waterReminders),
            subtitle: Text(AppString.addEditReminderTimes),
            onTap: () {
              Get.back(); // close the drawer
              openReminderSheet(Get.context!);
            },
          ),
        ),
        Card(
          shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
       elevation: 2,
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ListTile(
            leading: Icon(Icons.edit),
            title: Text(AppString.editProfile),
            onTap: () {
              Get.toNamed(AppRoutes.setting);

         },
          ),
        ),
        Card(
          shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
       elevation: 2,
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ListTile(
            leading: Icon(Icons.logout),
            title: Text(AppString.logOut),
            onTap: () {
              homecontroller.deleteDbFile();

                         },
          ),
        ),

      ],
    ),
  ),
      body: SafeArea(
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(color: Colors.white),
          child: Stack(
            children: [
              Positioned(
                right: 65.w,
                top: 20.h,
                child: InkWell(
                  onTap: () => openReminderSheet(context),
                  child: Icon(Icons.notifications_active, size: 28, color: Colors.blueAccent,))),
              Positioned(
                right: 20.w,
                top: 20.h,
                child: InkWell(
                  onTap: () 
                  {
                    _scaffoldKey.currentState?.openDrawer();
                  },
                  child: Icon(Icons.settings, size: 30, color: Colors.blueAccent,))),
              
              Column(
                
                children: [
                  WaterLevelWidget(),
                  SizedBox(height: 20.h),
                   Obx(
                     () {
                       final now = homecontroller.currentTime.value; 
                       final nextReminder = homecontroller.getNextReminder(homecontroller.waterRemindList);
                       
                           if (nextReminder != null) {
                           DateTime  reminderTime = DateTime(
                               now.year,
                               now.month,
                               now.day,
                               nextReminder.timeOfDay!.hour,
                               nextReminder.timeOfDay!.minute,
                             );
                   
                             if (reminderTime.isBefore(now)) {
                               reminderTime = reminderTime.add(Duration(days: 1));
                             }
                            
                              }
                        return Container(
                          width: MediaQuery.of(context).size.width - 50,
                          decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 6,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Center(                          
                          child: Padding(
                            padding:  EdgeInsets.only(top: 15.h),
                            child: Column(
                               mainAxisAlignment: MainAxisAlignment.center,
                             children: [
                               Text.rich(
                                 TextSpan(
                              children: [
                                  TextSpan(
                                 text: AppString.greeting(
                                     homecontroller.userName.toUpperCase()), // Heading part
                                 style: TextStyle(
                                   fontSize: 18.sp,
                                   fontFamily: 'Poppins',
                                   fontWeight: FontWeight.w700,
                                   color: Color(0xFF2F80ED),
                                   // Royal Blue (Heading)
                                 ),),
                               
                               TextSpan(
                                 text: AppString.tapToLogNextGlass,
                                 style: TextStyle(
                                   fontSize: 15.sp,
                                   fontWeight: FontWeight.bold,
                                   color: Colors.indigoAccent,
                                   fontStyle: FontStyle.italic

                                   
                                    
                                 ),
                               ),
                                                           ],
                                                         ),
                                                         textAlign: TextAlign.center,
                                                       ),
                                                    
                              SizedBox(height: 10.h),

                              // ⏰ Agla reminder: pehle label (user ko pata
                              //    chale ki ye "next reminder" ka message hai),
                              //    phir time + amount, phir countdown.
                              if (nextReminder != null) ...[
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 10.w,
                                    vertical: 3.h,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE3F2FD),
                                    borderRadius: BorderRadius.circular(20.r),
                                    border: Border.all(
                                      color: const Color(0xFF90CAF9),
                                    ),
                                  ),
                                  child: Text(
                                    AppString.nextReminderLabel,
                                    style: TextStyle(
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF2F80ED),
                                    ),
                                  ),
                                ),
                                SizedBox(height: 6.h),
                                Text(
                                  AppString.nextReminderSummary(
                                    nextReminder.timeOfDay?.format(context) ??
                                        '',
                                    nextReminder.waterML ?? '',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.indigo,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15.sp,
                                  ),
                                ),
                                SizedBox(height: 4.h),
                                Text(
                                  AppString.timeRemaining(
                                    homecontroller.getTimeRemaining(
                                        nextReminder.timeOfDay ??
                                            TimeOfDay.now()),
                                  ),
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.blueAccent,
                                  ),
                                ),
                              ],
                              
                            ],
                            ),
                          ),
                        ),
                                               );
                     
                     
                    }),

                    // 💧 Sheet par "Later" dabaya ho to reminder yahan dikhta
                    //    hai (ye reminder data loss nahi hota).
                    Obx(() {
                      final pending = homecontroller.pendingReminder.value;
                      if (pending == null) return const SizedBox.shrink();
                      return PendingReminderCard(
                        request: pending,
                        onAdd: () => homecontroller.addPendingReminder(),
                        onLater: () =>
                            homecontroller.dismissPendingReminder(),
                      );
                    }),

                    SizedBox(height: 20.h),

                    Expanded(
                      child: Container(
                        width: MediaQuery.of(context).size.width,
                        height: 200.h,
                        decoration: BoxDecoration(
                        
                      //  color: Colors.orange,
                       gradient: LinearGradient(
                      colors: [
                        Color(0xFFE0F7FA), // Soft Light Cyan
                        Color(0xFFB2EBF2), // Aqua Tint
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    )
                        ),
                       child: Center(
                          child: IconButton(onPressed: (){
                             
                             if(homecontroller.waterConsumed.value < homecontroller.targetAmount.value)
                             {
                              homecontroller.addWater(200);
                              }else{
                                homecontroller.playGoalCompletedAnimation();
                              } 
                                


                              

                                                 
                          }, icon: Image.asset(AppImage.addwater, width: 200.w, height: 200.h
                         ),
                         
                          
                  
              ))))],
               ),
               

                     waterAddedAnimation(),
                    
                     achievementAnimateion()
                   

                   
  
  
  ],
          ),
        ),
      ),
    );
  }

  /// Water reminder set karne ka bottom sheet.
  /// NOTE: pehle `addWaterRemind()` ko app me kahin se call hi nahi kiya jata tha,
  /// isliye reminders kabhi create hi nahi hote the (Notification table hamesha khali).
  void openReminderSheet(BuildContext context) {
    homecontroller.waterMLController.value.text = '200';
    final now = DateTime.now();
    homecontroller.timeFornotification.value = now;
    homecontroller.getSelectedTime.value = DateFormat('hh : mm a').format(now);

    Get.bottomSheet(
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      Padding(
        padding: EdgeInsets.only(
          left: 20.w,
          right: 20.w,
          top: 16.h,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16.h,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppString.setWaterReminder,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18.sp,
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF2F80ED),
                ),
              ),
              // 🔔 Background reliability banner: exact alarm permission +
              // battery optimization exemption. Without both, the OS may
              // delay or block reminders (especially on OEM battery savers).
              _ReminderPermissionBanner(
                onEnable: () async {
                  final exact =
                      await ReminderAlarmService.requestExactAlarmPermission();
                  final battery = await ReminderAlarmService
                      .requestIgnoreBatteryOptimizations();
                  if (!context.mounted) return false;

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
                  return allGood;
                },
              ),
              buildTimePicker(context, homecontroller),
              TextField(
                controller: homecontroller.waterMLController.value,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: AppString.waterAmountMl,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
              ),
              SizedBox(height: 10.h),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8.w,
                children: [150, 200, 250, 300].map((ml) {
                  return ActionChip(
                    label: Text(AppString.reminderAmountMl(ml)),
                    onPressed: () {
                      homecontroller.waterMLController.value.text = '$ml';
                    },
                  );
                }).toList(),
              ),
              SizedBox(height: 14.h),
              SizedBox(
                height: 48.h,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2F80ED),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                  ),
                  onPressed: () async {
                    final saved = await homecontroller.addWaterRemind();
                    if (saved && Get.isBottomSheetOpen == true) {
                      Get.back();
                    }
                  },
                  child: Text(
                    AppString.saveReminder,
                    style: TextStyle(
                        fontSize: 16.sp, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              SizedBox(height: 8.h),
              Obx(() {
                final reminders = homecontroller.waterRemindList;
                if (reminders.isEmpty) {
                  return Padding(
                    padding: EdgeInsets.only(top: 8.h),
                    child: Text(
                      AppString.noRemindersYet,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.sp, color: Colors.grey),
                    ),
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(),
                    ...reminders.map((r) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.alarm,
                              color: Colors.blueAccent),
                          title: Text(
                            AppString.reminderListTile(
                              r.timeOfDay?.format(context) ?? r.time ?? '',
                              r.waterML ?? '',
                            ),
                            style: TextStyle(fontSize: 14.sp),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent),
                            onPressed: () =>
                                homecontroller.deleteNotification(r.id!),
                          ),
                        )),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildTimePicker(BuildContext context, Homecontroller homecontroller) {
    return Container(
      padding: EdgeInsets.only(top: 0, left: 0, right: 0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          
          SizedBox(height: 20),
          TimePickerSpinner(
            is24HourMode: false,
            time: DateTime.now(),
            itemWidth: 60,
            itemHeight: 80,
            alignment: Alignment.center,
            isShowSeconds: false,
            normalTextStyle: TextStyle(fontSize: 24, color: Colors.grey[400]),
            highlightedTextStyle: TextStyle(
              fontSize: 32,
              color: Colors.blue[800],
              fontWeight: FontWeight.w600,
            ),
            spacing: 20,
            minutesInterval: 1, 
            onTimeChange: (time) {          
               final formattedTime = DateFormat('hh : mm a').format(time);
              homecontroller.getSelectedTime.value = formattedTime;
              homecontroller.timeFornotification.value = time;
              }
      )
        ]));
  }


 


/// Show the Quick Add sheet that was opened from a notification.
///
/// Cold start par sheet **first frame ke turant baad** kholne par GetMaterialApp
/// ka initial route transition usse band kar sakta hai, isliye pehla attempt
/// thoda delay se hota hai. Fail hone par chhota retry, aur phir bhi fail ho to
/// request wapas `pendingQuickAdd` me daal di jati hai (next Home build / next
/// launch par try ho jayegi, data loss nahi).
void _presentQuickAddSheet(QuickAddRequest request, {int attempt = 0}) {
  final delay = attempt == 0
      ? const Duration(milliseconds: 450)
      : const Duration(milliseconds: 350);

  Future<void>.delayed(delay, () {
    try {
      // Koi doosri sheet (reminder sheet) khuli ho to uske band hone ka wait.
      if (Get.isBottomSheetOpen == true) {
        throw StateError('another bottom sheet is open');
      }
      showQuickAddSheet(request: request);
    } catch (e) {
      debugPrint('⚠️ Quick add sheet open failed (attempt ${attempt + 1}): $e');
      if (attempt >= 2) {
        NotificationService.pendingQuickAdd.value = request;
        return;
      }
      _presentQuickAddSheet(request, attempt: attempt + 1);
    }
  });
}

Widget floatingText(String text) {
  return TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 800),
    builder: (context, value, child) {
      return Transform.translate(
        offset: Offset(0, -30 * value),
        child: Opacity(
          opacity: 1 - value,
          child: Text(
            text,

            style: TextStyle(
              fontSize: 30.sp,
              fontWeight: FontWeight.bold,
              color: Colors.blueAccent,
              fontStyle: FontStyle.italic,

            ),
          ),
        ),
      );
    },
  );
}



Widget achievementAnimateion() {

  return Obx(() {
  if (!homecontroller.showGoalAnimation.value) {
    return const SizedBox.shrink();
  }

  return Positioned.fill(
    child: IgnorePointer(
      ignoring: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // dark overlay
          Container(color: Colors.black.withValues(alpha: 0.35)),

          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 🎉 CONFETTI / SUCCESS LOTTIE
              Lottie.asset(
                AppLottie.addWater,
                fit: BoxFit.cover,
                repeat: false,
              ),

              const SizedBox(height: 16),

              // 🏆 TEXT
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.7, end: 1),
                duration: const Duration(milliseconds: 600),
                builder: (context, value, child) {
                  return Transform.scale(
                    scale: value,
                    child: Text(
                      AppString.dailyGoalCompleted,
                      style: TextStyle(
                        fontSize: 22.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            blurRadius: 20,
                            color: Colors.blueAccent,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
});

            
}


Widget waterAddedAnimation() {
  return Obx(() {
    if (!homecontroller.showLottie.value) {
      return const SizedBox.shrink();
    }

  return Positioned.fill(
    child: IgnorePointer(
      ignoring: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // dark overlay
          Container(color: Colors.black.withValues(alpha: 0.35)),

          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 🎉 CONFETTI / SUCCESS LOTTIE
              Lottie.asset(
                AppLottie.addWater,
                fit: BoxFit.cover,
                repeat: false,
              ),

              const SizedBox(height: 16),

              // 🏆 TEXT
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.7, end: 1),
                duration: const Duration(milliseconds: 600),
                builder: (context, value, child) {
                  return Transform.scale(
                    scale: value,
                    child: Text(
                      AppString.waterAdded(homecontroller.addedML.value),
                      style: TextStyle(
                        fontSize: 22.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        fontStyle: FontStyle.italic,
                        shadows: [
                          Shadow(
                            blurRadius: 20,
                            color: Colors.blueAccent,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
});

}
}

/// Tappable card at the top of the reminder sheet that explains *why*
/// reminders can be late and how to fix it.
///
/// Two states:
/// * **Action needed** — exact alarms OFF or battery optimization ON: amber
///   card, `Battery optimization is ON` title and an `Enable ›` chip, so the
///   user can see that the row is a button (not just a hint text).
/// * **Ready** — both granted: green card with `Reminders are ready`; it stays
///   tappable so the settings can be reviewed again.
///
/// The state is read from the OS when the sheet opens and refreshed after the
/// user comes back from the system dialogs.
class _ReminderPermissionBanner extends StatefulWidget {
  const _ReminderPermissionBanner({required this.onEnable});

  /// Opens the exact-alarm and battery-optimization system dialogs, shows the
  /// result snackbar and returns `true` when both permissions are granted.
  final Future<bool> Function() onEnable;

  @override
  State<_ReminderPermissionBanner> createState() =>
      _ReminderPermissionBannerState();
}

class _ReminderPermissionBannerState extends State<_ReminderPermissionBanner> {
  bool _checking = true;
  bool _busy = false;
  bool _exactOk = false;
  bool _batteryOk = false;

  bool get _allGood => _exactOk && _batteryOk;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// Reads the current permission state from the OS (never from cached UI
  /// state) so the card is correct when the sheet reopens.
  Future<void> _refresh() async {
    final exact = await ReminderAlarmService.hasExactAlarmAccess();
    final battery = await ReminderAlarmService.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    setState(() {
      _exactOk = exact;
      _batteryOk = battery;
      _checking = false;
    });
  }

  Future<void> _handleTap() async {
    if (_busy || _checking) return;
    setState(() => _busy = true);
    try {
      if (_allGood) {
        // Dono already allowed hain -> review ke liye system settings kholo.
        await ReminderAlarmService.openExactAlarmSettings();
        if (mounted) await _refresh();
        return;
      }
      await widget.onEnable();
      if (!mounted) return;
      // OS se dobara padho (kaunsi permission mili, kaunsi nahi).
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    final needsAction = !_allGood;
    final Color background =
        needsAction ? const Color(0xFFFFF4E5) : const Color(0xFFE8F5E9);
    final Color border =
        needsAction ? const Color(0xFFFFB74D) : const Color(0xFFA5D6A7);
    final Color accent =
        needsAction ? const Color(0xFFE65100) : const Color(0xFF2E7D32);
    final bool loading = _checking || _busy;

    // Card ka text us permission ke hisaab se jo *asli me* OFF hai — pehle
    // hamesha "Battery optimization is ON" dikhta tha, chahe problem exact
    // alarms ki ho.
    final String title;
    final String body;
    if (_allGood) {
      title = AppString.reminderPermissionDoneTitle;
      body = AppString.reminderPermissionDoneBody;
    } else if (!_exactOk && !_batteryOk) {
      title = AppString.reminderPermissionBothTitle;
      body = AppString.reminderPermissionBothBody;
    } else if (!_exactOk) {
      title = AppString.reminderPermissionExactTitle;
      body = AppString.reminderPermissionExactBody;
    } else {
      title = AppString.reminderPermissionHintTitle;
      body = AppString.reminderPermissionHint;
    }

    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(12.r),
          onTap: loading ? null : _handleTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Icon(
                  needsAction
                      ? (_exactOk ? Icons.battery_alert : Icons.alarm_off)
                      : Icons.verified_user,
                  color: accent,
                  size: 22.sp,
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 12.5.sp,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 10.5.sp,
                          height: 1.25,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                if (loading)
                  SizedBox(
                    width: 16.sp,
                    height: 16.sp,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accent,
                    ),
                  )
                else if (needsAction)
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2F80ED),
                      borderRadius: BorderRadius.circular(20.r),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppString.reminderPermissionEnable,
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 14.sp,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  )
                else
                  Icon(Icons.chevron_right, color: accent, size: 20.sp),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
