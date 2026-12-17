/// All user-visible text of the app lives here.
///
/// - Fixed text            -> `static const`
/// - Dynamic text (name / ml / time) -> `static String` method
///
/// NOTE: Only UI copy belongs here. DB / prefs keys, `debugPrint` messages,
/// payload keys and `DateFormat` patterns do not.
class AppString {
  const AppString._();

  //Common strings
  static const String appName = 'Water Time';
  static const String error = 'Error';
  static const String success = 'Success';
  static const String next = 'Next';
  static const String cancel = 'Cancel';
  static const String done = 'Done';
  static const String add = 'Add';
  static const String later = 'Later';
  static const String custom = 'Custom';
  static const String undo = 'UNDO';
  static const String redo = 'REDO';
  static const String on = 'ON';
  static const String off = 'OFF';
  static const String am = 'AM';
  static const String pm = 'PM';
  static const String timePlaceholder = '--:--';

  /// `60` -> `60 ml`
  static String milliliters(Object amount) => '$amount ml';

  //BoardingView....
  static const String welcomeMessage = ' Welcome to';
  static const String watertime = appName;
  static const String sipBySipReachYourDailyGoal =
      'Sip by Sip, Reach Your Daily Goal! 🎯';
  static const String getStarted = 'Get Started';
  static const String enterName = 'Enter your name';

  //GenderSelectionView....
  static const String selectYourGender = 'Select Your Gender';
  static const String male = 'Male';
  static const String female = 'Female';

  //WeightView....
  static const String selectYourWeight = 'Select Your \nWeight';
  static const String selectYourWeightKg = 'Select Your Weight (kg)';

  /// `70` -> `70 kg`
  static String weightKg(int weight) => '$weight kg';

  /// `70` -> `Selected: 70 kg`
  static String selectedWeightKg(int weight) => 'Selected: $weight kg';

  //ActivityView....
  static const String activityScreen = 'Activity';

  //HomeView (drawer)
  static const String menu = 'Menu';
  static const String history = 'History';
  static const String waterReminders = 'Water Reminders';
  static const String addEditReminderTimes = 'Add or edit reminder times';
  static const String editProfile = 'Edit Profile';
  static const String logOut = 'Log Out';

  //HomeView (greeting card)
  static String greeting(String name) => 'Hello $name';
  static const String tapToLogNextGlass = '\nTap + to log your next glass 💧';

  /// `10:30 AM` + `200` -> `10:30 AM - 200 ml` shown under the
  /// [nextReminderLabel] pill on the home card.
  static String nextReminderSummary(String time, String amountMl) =>
      '$time - $amountMl ml';

  /// Label of the next reminder pill on the home card.
  static const String nextReminderLabel = '⏰ Next reminder';

  /// `1 h 20 m` -> `In 1 h 20 m`
  static String timeRemaining(String remaining) => 'In $remaining';
  static String hoursMinutes(int hours, int minutes) => '$hours h $minutes m';
  static String minutesOnly(int minutes) => '$minutes minutes';

  //HomeView (reminder sheet)
  static const String setWaterReminder = 'Set Water Reminder';

  /// Tappable banner (`_ReminderPermissionBanner`) shown while reminders are
  /// not fully allowed: exact alarms OFF and/or battery optimization ON.
  ///
  /// The title states the problem (`Battery optimization is ON`) and the body
  /// tells the user that this row itself can be tapped.
  static const String reminderPermissionHintTitle =
      'Battery optimization is ON';
  static const String reminderPermissionHint =
      'Battery optimization can delay or block reminders. Tap here to turn it '
      'off, so reminders arrive on time even when the app is closed.';

  /// Same banner when only the OS "Alarms & reminders" access is OFF (battery
  /// optimization already exempted) — title/body batate hain ki asli problem
  /// kya hai, warna user ko galat cheez dikhti thi.
  static const String reminderPermissionExactTitle =
      '"Alarms & reminders" is OFF';
  static const String reminderPermissionExactBody =
      'Without it Android can delay a reminder by up to an hour (or skip it '
      'when the app is closed). Tap here to turn it on.';

  /// Both exact alarms and the battery exemption are missing.
  static const String reminderPermissionBothTitle =
      'Turn on reminder permissions';
  static const String reminderPermissionBothBody =
      '"Alarms & reminders" is OFF and battery optimization is ON. Both are '
      'needed so reminders arrive on time even when the app is closed. Tap here '
      'to turn them on.';

  /// Action chip on the right of the banner ("Enable ›").
  static const String reminderPermissionEnable = 'Enable';

  /// Same banner once exact alarms and the battery optimization exemption are
  /// both granted — it stays tappable so the user can review the settings.
  static const String reminderPermissionDoneTitle = 'Reminders are ready';
  static const String reminderPermissionDoneBody =
      'Battery optimization is off and exact alarms are allowed. Tap to review '
      'these settings.';
  static const String waterAmountMl = 'Water amount (ml)';
  static const String saveReminder = 'Save Reminder';
  static const String noRemindersYet = 'No reminders yet. Set a time above.';

  /// `200` -> `200 ml`
  static String reminderAmountMl(int amount) => '$amount ml';

  /// `10:30 AM` + `200` -> `10:30 AM • 200 ml`
  static String reminderListTile(String time, String amountMl) =>
      '$time • $amountMl ml';

  //Reminder permissions (Home sheet + Settings)
  static const String reminderPermissions = 'Reminder permissions';
  static const String reminderPermissionsBody =
      'Turn on exact alarms and allow Water Time to ignore battery '
      'optimization. Otherwise the system may deliver reminders late when the '
      'app is closed.';
  static const String remindersReady = '✅ Reminders ready';
  static const String remindersReadyBody =
      'Reminders will arrive on time even when the app is closed.';
  static const String permissionNeeded = '⚠️ Permission required';
  static String permissionNeededBody({
    required bool exact,
    required bool battery,
  }) =>
      'Exact alarm: ${exact ? on : off} • Battery optimization exemption: '
      '${battery ? on : off}. Turn both ON, otherwise your phone may delay '
      'reminders.';

  /// Settings -> "Send test notification" tile.
  ///
  /// Lets the user instantly verify that notification permission and the
  /// notification channel are working (useful when debugging killed-state
  /// reminders).
  static const String testNotificationTile = 'Send test notification';
  static const String testNotificationTileBody =
      'Sends a test notification so you can verify notification permission and '
      'the notification channel.';
  static const String testNotificationSent = '🔔 Test notification sent';
  static const String testNotificationSentBody =
      'It should appear in your notification shade. If it does not, enable '
      'notifications for Water Time in your phone settings.';
  static const String notificationsOff = '🔕 Notifications are off';
  static const String notificationsOffBody =
      'Allow notifications for Water Time in your phone settings. Otherwise '
      'reminders will never appear.';

  /// Gate shown when the user taps "Save Reminder" without notification
  /// permission — a reminder can never be shown until it is allowed.
  static const String notificationPermissionRequired =
      '🔕 Allow notifications first';
  static const String notificationPermissionRequiredBody =
      'Reminders are shown as notifications, so nothing would appear until '
      'notifications are allowed for Water Time. Allow them now and your '
      'reminder will be saved.';
  static const String allowNotifications = 'Allow notifications';
  static const String notNow = 'Not now';

  /// Snackbar action -> opens the system app-settings page.
  static const String openSettings = 'Settings';

  /// Snackbar shown right after a reminder is saved while the OS
  /// "Alarms & reminders" (`SCHEDULE_EXACT_ALARM`) access is still OFF.
  ///
  /// Iske bina Android `setAndAllowWhileIdle` use karta hai (inexact, ~1 ghante
  /// ka window) — app band hone par reminder late ya skip lagta hai.
  static const String exactAlarmsOff = '⏰ Enable "Alarms & reminders"';
  static const String exactAlarmsOffBody =
      'Your phone allows only inexact alarms right now, so a reminder can be '
      'delayed by up to an hour (or skipped when the app is closed). Turn on '
      '"Alarms & reminders" for Water Time to fix this.';

  //HomeView (goal animations)
  static const String dailyGoalCompleted = 'Daily Goal Completed 🎉';
  static String waterAdded(int amount) => 'Water added: $amount ml 🎉';

  //PendingReminderCard
  static String pendingReminder(int amount) => 'Reminder pending: $amount ml';

  //QuickAddSheet
  static const String reminderLabelWater = 'Water';
  static const String howMuchDidYouDrink = 'How much did you drink?';
  static const String amountMlLabel = 'Amount (ml)';
  static const String invalidAmount = 'Invalid amount';
  static const String alreadyLogged = 'Already logged';
  static const String alreadyLoggedBody =
      "This reminder was already added to today's intake.";

  /// `200 ml` -> `💧 Reminder: 200 ml`
  static String reminderSheetTitle(String label) => '💧 Reminder: $label';

  /// `5000` -> `Enter a value between 1 and 5000 ml.`
  static String invalidAmountBody(int maxAmount) =>
      'Enter a value between 1 and $maxAmount ml.';

  /// `200` -> `Add 200 ml`
  static String addAmountMl(int amount) => 'Add $amount ml';

  //SettingView
  static const String nameLabel = 'Name';
  static const String weightKgLabel = 'Weight (kg)';
  static const String saveChanges = 'Save Changes';

  //UserHistoryView
  static const String historyTitle = 'Last 7 Days History';
  static const String noHistoryFound = 'No history found';

  //Notifications
  static const String waterReminderChannelName = 'Water Reminders';
  static const String waterReminderChannelDescription =
      'Water reminder notifications';
  static const String fcmChannelName = 'FCM Notifications';
  static const String fcmChannelDescription =
      'Notifications from Firebase Cloud Messaging';
  static const String notificationTitle = '💧 Water Reminder';
  static const String drinkWaterTitle = 'Drink Water';
  static const String drinkWaterBody = 'Time to stay hydrated!';
  static const String testNotificationTitle = 'Test Notification';
  static const String testNotificationBody =
      'This is a test notification from your water reminder app';
  static const String snoozeAction = '⏰ 15 min';

  /// `200` -> `✅ 200 ml` (notification action)
  static String doneAction(String amount) => '✅ $amount ml';

  /// `200` -> `Time to drink 200 ml water — tap to log it`
  static String notificationBody(String amount) =>
      'Time to drink $amount ml water — tap to log it';
  static String notificationBodySnoozed(String body) => '$body (snoozed)';

  //Add water snackbar (notification / quick add)
  static const String undoHint = 'Tap UNDO if this was not your drink.';
  static const String undoRedoHint = 'Tap REDO to add it back.';

  /// `200` -> `✅ 200 ml added`
  static String addedTitle(int amount) => '✅ $amount ml added';

  /// `200` -> `↩️ 200 ml removed`
  static String undoneTitle(int amount) => '↩️ $amount ml removed';

  //Validation / info messages
  static const String nameCannotBeEmpty = 'Name cannot be empty';
  static const String failedToSaveUser = 'Failed to save user';
  static const String pleaseSelectGender = 'Please select your gender';
  static const String pleaseSelectWeight = 'Please select your weight';
  static const String pleaseEnterWaterAmount =
      'Please enter the water amount in ml';
  static const String invalidTime = 'Invalid Time';
  static const String selectFutureTime = 'Please select a valid future time';
  static const String dailyRequirementPositive =
      'Daily water requirement cannot be zero or negative';
  static const String allRemindersDeleted =
      'All reminders deleted successfully';
}
