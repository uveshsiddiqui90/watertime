import 'package:get/get.dart';
import 'package:watertime/presentation/activity/activity_binding.dart';
import 'package:watertime/presentation/activity/activity_view.dart';
import 'package:watertime/presentation/boarding/boarding_binding.dart';
import 'package:watertime/presentation/boarding/boarding_view.dart';
import 'package:watertime/presentation/gender_selection/genderselection_binding.dart';
import 'package:watertime/presentation/gender_selection/genderselection_view.dart';
import 'package:watertime/presentation/home/homebinding.dart';
import 'package:watertime/presentation/home/homeview.dart';
import 'package:watertime/presentation/user_history/userhistory_view.dart';
import 'package:watertime/settings/setting.binding.dart';
import 'package:watertime/settings/setting_view.dart';
import '../weight_measure/weight_binding.dart';
import '../weight_measure/weight_view.dart';

class AppPages {
  static final routes = [
    GetPage(
      name: AppRoutes.boarding,
      page: () =>  BoardingView(),
      binding: BoardingBinding(), // ✨ This is where you link the binding!
    ),
    GetPage(
      name: AppRoutes.genderSelection,
      page: () =>  GenderselectionView(),
      binding: GenderselectionBinding(), // ✨ This is where you link the binding!
    ),
    GetPage(
      name: AppRoutes.weight,
      page: () =>  WeightView(),
      binding: WeightBinding(), // ✨ This is where you link the binding!
    ),
     GetPage(
      name: AppRoutes.activity,
      page: () =>  ActivityView(),
      binding: ActivityBinding(), // ✨ This is where you link the binding!
    ),
    GetPage(
      name: AppRoutes.home,
      page: () =>  HomeView(),
      binding: Homebinding(), // ✨ This is where you link the binding!
    ),
    GetPage(
      name: AppRoutes.setting,
      page: () =>  SettingView(),
      binding: SettingBinding(), // ✨ This is where you link the binding!
    ),
    GetPage(
      name: AppRoutes.userHistory,
      page: () =>  UserhistoryView(),
    )
    
  ];
}

/// All route names (paths) of the app are defined here.
class AppRoutes { // Holds the route name constants
    static const boarding = '/boarding';
    static const genderSelection = '/genderselection';
    static const weight = '/weight';
    static const activity = '/activity';
    static const home = '/home';
    static const setting = '/setting'; 
    static const userHistory = '/userhistory';
    
}