import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_staff_schedule_screen.dart';
import 'package:dr_room/features/admin/staff_schedule_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> _attendanceDrivers() {
  List<Map<String, dynamic>> makeWeek({bool saturdayOpen = true}) {
    return StaffScheduleHelper.saturdayToFridayDays.map((day) {
      return {
        'day_of_week': day,
        'is_available': day == 'Saturday' ? saturdayOpen : true,
        'start_time': '08:00',
        'end_time': '22:00',
        'shift_key': 'full_flex',
        'slot_minutes': 60,
        'slot_capacity': 2,
        'max_daily_orders': 20,
      };
    }).toList();
  }

  return [
    {
      'id': 1,
      'name': 'Online Staff',
      'phone': '07501110001',
      'city': 'هەولێر',
      'applicant_role': 'phlebotomist',
      'duty_status': 'available',
      'is_online': true,
      'is_on_shift_now': true,
      'is_on_leave_today': false,
      'has_pending_leave': false,
      'is_absent': false,
      'attendance_status': 'online',
      'today_day_of_week': 'Saturday',
      'days_summary': makeWeek(),
      'leave_requests': const [],
      'upcoming_count': 0,
      'upcoming_orders': const [],
    },
    {
      'id': 2,
      'name': 'Pending Leave Nurse',
      'phone': '07501110002',
      'city': 'سلێمانی',
      'applicant_role': 'mobile_nurse',
      'duty_status': 'offline',
      'is_online': false,
      'is_on_shift_now': false,
      'is_on_leave_today': false,
      'has_pending_leave': true,
      'is_absent': false,
      'attendance_status': 'pending_leave',
      'today_day_of_week': 'Saturday',
      // Day off on Saturday, yet has a pending leave request so Leave filter shows them
      'days_summary': makeWeek(saturdayOpen: false),
      'leave_requests': const [
        {
          'id': 91,
          'leave_date': '2026-12-22',
          'end_date': '2026-12-23',
          'leave_type': 'leave',
          'reason': 'مۆڵەتی خێزانی',
          'status': 'pending',
        },
      ],
      'upcoming_count': 0,
      'upcoming_orders': const [],
    },
    {
      'id': 3,
      'name': 'Absent Technician',
      'phone': '07501110003',
      'city': 'دهۆک',
      'applicant_role': 'phlebotomist',
      'duty_status': 'offline',
      'is_online': false,
      'is_on_shift_now': true,
      'is_on_leave_today': false,
      'has_pending_leave': false,
      'is_absent': true,
      'attendance_status': 'absent',
      'today_day_of_week': 'Saturday',
      'days_summary': makeWeek(),
      'leave_requests': const [
        {
          'id': 92,
          'leave_date': '2026-12-22',
          'end_date': '2026-12-22',
          'leave_type': 'absent',
          'reason': 'ئامادە نەبوو',
          'status': 'approved',
        },
      ],
      'upcoming_count': 0,
      'upcoming_orders': const [],
    },
  ];
}

void main() {
  test('all 4 translation files stay in sync with leave/absent/online keys', () {
    final files = ['ckb', 'kmr', 'ar', 'en'];
    final maps = <String, Map<String, dynamic>>{};
    for (final lang in files) {
      final raw = File('assets/translations/$lang.json').readAsStringSync();
      maps[lang] = jsonDecode(raw) as Map<String, dynamic>;
    }
    final baseKeys = maps['ckb']!.keys.toSet();
    for (final lang in files) {
      expect(maps[lang]!.keys.toSet(), equals(baseKeys));
    }
    for (final requiredKey in [
      'admin_staff_schedule_kpi_leave',
      'admin_staff_schedule_kpi_absent',
      'admin_staff_schedule_att_online',
      'admin_staff_schedule_att_leave',
      'admin_staff_schedule_att_absent',
      'admin_staff_schedule_leave_approve',
      'admin_staff_schedule_leave_reject',
      'admin_staff_schedule_record_leave_btn',
      'driver_request_leave_btn',
    ]) {
      expect(baseKeys.contains(requiredKey), isTrue);
    }
  });

  test('StaffScheduleHelper counts and filters online, leave, and absent accurately', () {
    final list = _attendanceDrivers();

    expect(
      StaffScheduleHelper.countForAttendance(list, StaffScheduleHelper.attendanceOnline),
      1,
    );
    expect(
      StaffScheduleHelper.countForAttendance(list, StaffScheduleHelper.attendanceLeave),
      1,
    );
    expect(
      StaffScheduleHelper.countForAttendance(list, StaffScheduleHelper.attendanceAbsent),
      1,
    );

    final leaveRows = StaffScheduleHelper.filterDrivers(
      list,
      roleFilter: StaffScheduleHelper.roleAll,
      selectedDay: 'Saturday',
      selectedShift: StaffScheduleHelper.shiftAll,
      attendanceFilter: StaffScheduleHelper.attendanceLeave,
    );
    expect(leaveRows.map((e) => e['name']).toList(), ['Pending Leave Nurse']);

    final absentRows = StaffScheduleHelper.filterDrivers(
      list,
      roleFilter: StaffScheduleHelper.roleAll,
      selectedDay: 'Saturday',
      selectedShift: StaffScheduleHelper.shiftAll,
      attendanceFilter: StaffScheduleHelper.attendanceAbsent,
    );
    expect(absentRows.map((e) => e['name']).toList(), ['Absent Technician']);

    final onlineRows = StaffScheduleHelper.filterDrivers(
      list,
      roleFilter: StaffScheduleHelper.roleAll,
      selectedDay: 'Saturday',
      selectedShift: StaffScheduleHelper.shiftAll,
      attendanceFilter: StaffScheduleHelper.attendanceOnline,
    );
    expect(onlineRows.map((e) => e['name']).toList(), ['Online Staff']);
  });

  testWidgets('AdminStaffScheduleScreen shows Leave, Absent, and Online filters and actions with zero BoxShadow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ckb'),
        supportedLocales: const [
          Locale('ckb'),
          Locale('kmr'),
          Locale('ar'),
          Locale('en'),
        ],
        localizationsDelegates: const [
          CkbMaterialLocalizations(),
          CkbWidgetLocalizations(),
          CkbCupertinoLocalizations(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: AdminStaffScheduleScreen(
          embedded: true,
          initialDrivers: _attendanceDrivers(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 5 KPI tiles & Attendance filter pills exist
    final attList = find.byKey(const Key('staff_schedule_attendance_list'));
    expect(attList, findsOneWidget);

    final leaveChip = find.descendant(
      of: attList,
      matching: find.text('admin_staff_schedule_att_leave'),
    );
    final absentChip = find.descendant(
      of: attList,
      matching: find.text('admin_staff_schedule_att_absent'),
    );
    final onlineChip = find.descendant(
      of: attList,
      matching: find.text('admin_staff_schedule_att_online'),
    );

    expect(leaveChip, findsOneWidget);
    expect(absentChip, findsOneWidget);
    expect(onlineChip, findsOneWidget);

    // Filter to Leave Req -> off-duty nurse with pending leave shows up with Approve & Reject buttons
    await tester.ensureVisible(leaveChip);
    await tester.tap(leaveChip);
    await tester.pumpAndSettle();

    expect(find.text('Pending Leave Nurse'), findsOneWidget);
    expect(find.text('Online Staff'), findsNothing);
    expect(find.text('admin_staff_schedule_leave_approve'), findsOneWidget);
    expect(find.text('admin_staff_schedule_leave_reject'), findsOneWidget);

    // Filter to Absent -> Absent Technician shows up
    await tester.ensureVisible(absentChip);
    await tester.tap(absentChip);
    await tester.pumpAndSettle();
    expect(find.text('Absent Technician'), findsOneWidget);
    expect(find.text('Pending Leave Nurse'), findsNothing);

    // Filter to Online -> Online Staff shows up
    await tester.ensureVisible(onlineChip);
    await tester.tap(onlineChip);
    await tester.pumpAndSettle();
    expect(find.text('Online Staff'), findsOneWidget);
    expect(find.text('Absent Technician'), findsNothing);

    // Zero BoxShadows across the rendered screen
    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });
}
