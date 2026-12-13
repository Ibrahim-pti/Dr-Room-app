import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_staff_schedule_screen.dart';
import 'package:dr_room/features/admin/staff_schedule_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> _sampleDrivers() {
  List<Map<String, dynamic>> makeWeek({
    required String start,
    required String end,
    required String shiftKey,
    bool fridayOpen = true,
    String? thursdayStart,
    String? thursdayEnd,
    String? thursdayShift,
  }) {
    return StaffScheduleHelper.saturdayToFridayDays.map((day) {
      final isThu = day == 'Thursday';
      final isFri = day == 'Friday';
      return {
        'day_of_week': day,
        'is_available': isFri ? fridayOpen : true,
        'start_time': (isThu && thursdayStart != null) ? thursdayStart : start,
        'end_time': (isThu && thursdayEnd != null) ? thursdayEnd : end,
        'shift_key': (isThu && thursdayShift != null)
            ? thursdayShift
            : shiftKey,
        'slot_minutes': 60,
        'slot_capacity': 2,
        'max_daily_orders': 20,
      };
    }).toList();
  }

  return [
    {
      'id': 1,
      'name': 'Barez Salar',
      'phone': '07503578191',
      'city': 'هەولێر',
      'applicant_role': 'phlebotomist',
      'duty_status': 'available',
      'is_on_shift_now': true,
      'availability_shift': 'morning',
      'work_days': 'weekdays',
      'today_day_of_week': 'Saturday',
      'days_summary': makeWeek(
        start: '08:00',
        end: '16:00',
        shiftKey: 'morning',
        fridayOpen: false,
      ),
      'upcoming_count': 0,
      'upcoming_orders': const [],
    },
    {
      'id': 2,
      'name': 'Sara Ali',
      'phone': '07501112233',
      'city': 'سلێمانی',
      'applicant_role': 'mobile_nurse',
      'duty_status': 'offline',
      'is_on_shift_now': false,
      'availability_shift': 'evening',
      'work_days': 'daily',
      'today_day_of_week': 'Saturday',
      'days_summary': makeWeek(
        start: '16:00',
        end: '00:00',
        shiftKey: 'evening',
        fridayOpen: true,
        thursdayStart: '09:00',
        thursdayEnd: '13:00',
        thursdayShift: 'custom',
      ),
      'upcoming_count': 1,
      'upcoming_orders': const [
        {
          'id': 55,
          'patient_name': 'Ahmed',
          'scheduled_at': '2026-12-12 17:00',
          'day_of_week': 'Saturday',
        },
      ],
    },
    {
      'id': 3,
      'name': 'Dara Omar',
      'phone': '07509998877',
      'city': 'دهۆک',
      'applicant_role': 'both',
      'duty_status': 'available',
      'is_on_shift_now': true,
      'availability_shift': 'night',
      'work_days': 'daily',
      'today_day_of_week': 'Saturday',
      'days_summary': makeWeek(
        start: '00:00',
        end: '08:00',
        shiftKey: 'night',
        fridayOpen: true,
      ),
      'upcoming_count': 0,
      'upcoming_orders': const [],
    },
  ];
}

void main() {
  group('StaffScheduleHelper', () {
    test('classifies canonical and custom shift bounds', () {
      expect(StaffScheduleHelper.classifyShift('08:00', '16:00'), 'morning');
      expect(StaffScheduleHelper.classifyShift('16:00:00', '00:00:00'), 'evening');
      expect(StaffScheduleHelper.classifyShift('00:00', '08:00'), 'night');
      expect(StaffScheduleHelper.classifyShift('08:00', '22:00'), 'full_flex');
      expect(StaffScheduleHelper.classifyShift('09:00', '13:00'), 'custom');
    });

    test('role filters support all, lab, and nurse including both', () {
      final drivers = _sampleDrivers();
      expect(StaffScheduleHelper.countForRole(drivers, 'all'), 3);
      expect(StaffScheduleHelper.countForRole(drivers, 'lab'), 2);
      expect(StaffScheduleHelper.countForRole(drivers, 'nurse'), 2);
    });

    test('dynamicShiftsForDay adapts to selected day and role', () {
      final drivers = _sampleDrivers();

      // Saturday: morning(1), evening(1), night(1)
      final satAll = StaffScheduleHelper.dynamicShiftsForDay(
        drivers,
        dayOfWeek: 'Saturday',
        roleFilter: 'all',
      );
      expect(satAll.map((s) => s.key).toList(), [
        'all',
        'morning',
        'evening',
        'night',
      ]);
      expect(satAll.first.count, 3);

      // Friday: morning driver is off -> only evening(1) and night(1)
      final friAll = StaffScheduleHelper.dynamicShiftsForDay(
        drivers,
        dayOfWeek: 'Friday',
        roleFilter: 'all',
      );
      expect(friAll.map((s) => s.key).toList(), ['all', 'evening', 'night']);
      expect(friAll.first.count, 2);

      // Thursday with nurse role: evening nurse has custom 09:00-13:00, both has night
      final thuNurse = StaffScheduleHelper.dynamicShiftsForDay(
        drivers,
        dayOfWeek: 'Thursday',
        roleFilter: 'nurse',
      );
      expect(thuNurse.map((s) => s.key).toList(), ['all', 'night', 'custom']);
    });

    test('filterDrivers filters by role, day, shift, and search query', () {
      final drivers = _sampleDrivers();

      final satMorning = StaffScheduleHelper.filterDrivers(
        drivers,
        roleFilter: 'all',
        selectedDay: 'Saturday',
        selectedShift: 'morning',
      );
      expect(satMorning.map((d) => d['name']).toList(), ['Barez Salar']);

      final friLab = StaffScheduleHelper.filterDrivers(
        drivers,
        roleFilter: 'lab',
        selectedDay: 'Friday',
        selectedShift: 'all',
      );
      expect(friLab.map((d) => d['name']).toList(), ['Dara Omar']);

      final searchPatient = StaffScheduleHelper.filterDrivers(
        drivers,
        roleFilter: 'all',
        selectedDay: 'Saturday',
        selectedShift: 'all',
        query: 'Ahmed',
      );
      expect(searchPatient.map((d) => d['name']).toList(), ['Sara Ali']);
    });
  });

  test('all translation locales contain staff schedule keys', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    const keys = [
      'admin_staff_schedule_filter_all',
      'admin_staff_schedule_role_lab',
      'admin_staff_schedule_role_nurse',
      'admin_staff_schedule_header_title',
      'admin_staff_schedule_header_sub',
      'admin_staff_schedule_kpi_total',
      'admin_staff_schedule_kpi_on_shift',
      'admin_staff_schedule_kpi_online',
      'admin_staff_schedule_search_hint',
      'admin_staff_schedule_no_match',
      'admin_staff_schedule_show_off_staff',
      'admin_staff_schedule_all_shifts',
      'admin_staff_schedule_shift_morning_title',
      'admin_staff_schedule_shift_evening_title',
      'admin_staff_schedule_shift_night_title',
      'admin_staff_schedule_shift_full_title',
      'admin_staff_schedule_shifts_section',
      'admin_staff_schedule_days_section',
      'admin_staff_schedule_quick_shift',
      'admin_staff_schedule_on_shift_now',
      'admin_staff_schedule_outside_hours',
      'admin_staff_schedule_off_today',
      'admin_staff_schedule_off_day_note',
      'admin_staff_schedule_slot_meta',
      'admin_staff_schedule_upcoming_orders_count',
      'admin_staff_schedule_more_people',
    ];

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in keys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing "$key" in $code.json',
        );
      }
    }
  });

  testWidgets(
    'AdminStaffScheduleScreen shows role pills, weekly days, dynamic shifts, and no shadows',
    (tester) async {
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
            initialDrivers: _sampleDrivers(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Role filter bar contains only All, Lab, Nurse (no on_shift/online/booked filter pills)
      expect(find.text('admin_staff_schedule_filter_all'), findsOneWidget);
      expect(
        find.text('admin_staff_schedule_role_lab'),
        findsAtLeastNWidgets(1),
      );
      expect(
        find.text('admin_staff_schedule_role_nurse'),
        findsAtLeastNWidgets(1),
      );
      expect(find.textContaining('نۆرەدار'), findsNothing);

      // Card still preserves duty status and on-shift status tags
      expect(
        find.text('admin_staff_schedule_duty_online'),
        findsAtLeastNWidgets(1),
      );
      expect(
        find.text('admin_staff_schedule_on_shift_now'),
        findsAtLeastNWidgets(1),
      );

      final daysListFinder = find.byKey(const Key('staff_schedule_days_list'));
      final shiftsListFinder = find.byKey(
        const Key('staff_schedule_shifts_list'),
      );

      final satChip = find.descendant(
        of: daysListFinder,
        matching: find.text('admin_staff_schedule_day_saturday'),
      );
      final friChip = find.descendant(
        of: daysListFinder,
        matching: find.text('admin_staff_schedule_day_friday'),
      );
      final morningChip = find.descendant(
        of: shiftsListFinder,
        matching: find.text('admin_staff_schedule_shift_morning_title'),
      );
      final eveningChip = find.descendant(
        of: shiftsListFinder,
        matching: find.text('admin_staff_schedule_shift_evening_title'),
      );
      final nightChip = find.descendant(
        of: shiftsListFinder,
        matching: find.text('admin_staff_schedule_shift_night_title'),
      );

      // Weekly days Saturday -> Friday appear and dynamic shifts show on Saturday
      expect(satChip, findsOneWidget);
      expect(friChip, findsOneWidget);
      expect(morningChip, findsOneWidget);
      expect(eveningChip, findsOneWidget);
      expect(nightChip, findsOneWidget);
      expect(find.text('Barez Salar'), findsOneWidget);

      // Tap Friday -> Morning shift vanishes dynamically, Barez Salar disappears
      await tester.ensureVisible(friChip);
      await tester.tap(friChip);
      await tester.pumpAndSettle();

      expect(morningChip, findsNothing);
      expect(find.text('Barez Salar'), findsNothing);
      expect(find.text('Dara Omar'), findsOneWidget);

      // Tap Evening shift chip on Friday -> only Sara Ali remains
      await tester.ensureVisible(eveningChip);
      await tester.tap(eveningChip);
      await tester.pumpAndSettle();
      expect(find.text('Sara Ali'), findsOneWidget);
      expect(find.text('Dara Omar'), findsNothing);

      // Scroll back to top role filter bar & tap Lab role filter -> resets shift & shows only lab/both on Friday (Dara Omar)
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('admin_staff_schedule_role_lab').first,
      );
      await tester.tap(find.text('admin_staff_schedule_role_lab').first);
      await tester.pumpAndSettle();
      expect(find.text('Dara Omar'), findsOneWidget);
      expect(find.text('Sara Ali'), findsNothing);

      // Zero BoxShadows across the screen
      for (final c in tester.widgetList<Container>(find.byType(Container))) {
        final deco = c.decoration;
        if (deco is BoxDecoration) {
          expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
        }
      }
    },
  );
}
