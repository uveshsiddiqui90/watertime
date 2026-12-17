import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:watertime/constants/app_string.dart';
import 'package:watertime/model/quick_add_request.dart';

/// Small card on Home: when the user taps "Later" on a reminder notification,
/// the skipped amount is kept here so no data is lost.
class PendingReminderCard extends StatelessWidget {
  final QuickAddRequest request;
  final VoidCallback onAdd;
  final VoidCallback onLater;

  const PendingReminderCard({
    super.key,
    required this.request,
    required this.onAdd,
    required this.onLater,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: MediaQuery.of(context).size.width - 50,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: const Color(0xFF90CAF9)),
      ),
      child: Row(
        children: [
          Text('💧', style: TextStyle(fontSize: 18.sp)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              AppString.pendingReminder(request.ml),
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF2F80ED),
              ),
            ),
          ),
          TextButton(
            onPressed: onAdd,
            style: TextButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: 8.w),
              minimumSize: Size(0, 32.h),
            ),
            child: Text(
              AppString.add,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF2F80ED),
              ),
            ),
          ),
          TextButton(
            onPressed: onLater,
            style: TextButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: 8.w),
              minimumSize: Size(0, 32.h),
            ),
            child: Text(
              AppString.later,
              style: TextStyle(
                fontSize: 13.sp,
                color: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
