import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/model/quick_add_request.dart';
import 'package:watertime/presentation/home/homecontroller.dart';
import 'package:watertime/services/reminder_actions.dart';

/// Quick Add sheet ke presets (reminder sheet ke same: 150/200/250/300).
const List<int> quickAddPresetAmounts = <int>[150, 200, 250, 300];

/// Notification body tap par ye sheet dikhti hai — amount pehle se selected.
Future<void> showQuickAddSheet({required QuickAddRequest request}) {
  return Get.bottomSheet<void>(
    QuickAddSheet(request: request),
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
    ),
  );
}

class QuickAddSheet extends StatefulWidget {
  final QuickAddRequest request;

  const QuickAddSheet({super.key, required this.request});

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  static const Color _primary = Color(0xFF2F80ED);
  static const int _maxAmount = 5000;

  late final List<int> _amounts;
  late final TextEditingController _customController;

  late int _selected;
  bool _customMode = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.request.ml > 0 ? widget.request.ml : 200;
    // Reminder ka amount preset me na ho (jaise 175) to wo bhi chip ban jata hai.
    _amounts = (<int>{...quickAddPresetAmounts, _selected}.toList())..sort();
    _customMode = !quickAddPresetAmounts.contains(_selected);
    _customController = TextEditingController(text: '$_selected');
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  int get _amount {
    if (!_customMode) return _selected;
    return int.tryParse(_customController.text.trim()) ?? 0;
  }

  bool get _isValidAmount => _amount > 0 && _amount <= _maxAmount;

  Future<void> _add() async {
    if (_saving) return;

    final amount = _amount;
    if (!_isValidAmount) {
      Get.snackbar(
        AppString.invalidAmount,
        AppString.invalidAmountBody(_maxAmount),
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 3),
      );
      return;
    }

    setState(() => _saving = true);
    final request = widget.request;

    // Sheet band karo taaki added snackbar (UNDO) saaf dikhe.
    Navigator.of(context).pop();

    final added = await ReminderActions.addWater(
      ml: amount,
      reminderId: request.reminderId,
      scheduledTime: request.scheduledTime,
    );

    if (!added) {
      Get.snackbar(
        AppString.alreadyLogged,
        AppString.alreadyLoggedBody,
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
    }
  }

  /// Sheet band karke reminder ko Home card me daal do (data loss nahi).
  Future<void> _later() async {
    final request = widget.request;
    Navigator.of(context).pop();
    await ReminderActions.savePendingReminder(request);
    if (Get.isRegistered<Homecontroller>()) {
      await Get.find<Homecontroller>().loadPendingReminder();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reminderLabel = widget.request.ml > 0
        ? AppString.reminderAmountMl(widget.request.ml)
        : AppString.reminderLabelWater;

    return Padding(
      padding: EdgeInsets.only(
        left: 20.w,
        right: 20.w,
        top: 12.h,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16.h,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
            ),
            SizedBox(height: 14.h),
            Text(
              AppString.reminderSheetTitle(reminderLabel),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18.sp,
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              AppString.howMuchDidYouDrink,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.sp,
                color: Colors.grey.shade600,
              ),
            ),
            SizedBox(height: 14.h),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                ..._amounts.map(
                  (ml) => ChoiceChip(
                    label: Text('$ml'),
                    selected: !_customMode && _selected == ml,
                    onSelected: (_) => setState(() {
                      _customMode = false;
                      _selected = ml;
                    }),
                  ),
                ),
                ChoiceChip(
                  label: const Text(AppString.custom),
                  selected: _customMode,
                  onSelected: (_) => setState(() => _customMode = true),
                ),
              ],
            ),
            if (_customMode) ...[
              SizedBox(height: 12.h),
              TextField(
                controller: _customController,
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: AppString.amountMlLabel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
              ),
            ],
            SizedBox(height: 16.h),
            SizedBox(
              height: 48.h,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                onPressed: _saving ? null : _add,
                child: Text(
                  AppString.addAmountMl(_amount),
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: _later,
              child: Text(
                AppString.later,
                style: TextStyle(
                  fontSize: 14.sp,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
