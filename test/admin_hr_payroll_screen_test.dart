import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_hr_payroll_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _sampleHrOverview() {
  return {
    'month': '2026-12',
    'today': '2026-12-23',
    'client_ip': '192.168.1.10',
    'my_hr_staff_id': null,
    'office_config': {
      'office_name': 'DrRoom HQ',
      'office_lat': 36.1911,
      'office_lng': 44.0092,
      'office_radius_meters': 250,
      'allowed_ips': ['192.168.1.10'],
      'enforce_verification': true,
    },
    'summary': {
      'total_staff': 2,
      'online_count': 1,
      'late_count': 1,
      'on_leave_count': 0,
      'absent_count': 0,
      'total_net_payroll': 1730000,
    },
    'staff': [
      {
        'id': 1,
        'full_name': 'کاردۆ ئازاد عەلی',
        'phone': '07509001122',
        'job_title': 'department_head',
        'department': 'تاقیگە و نموونەوەرگرتن',
        'base_salary': 1000000,
        'overtime_hourly_rate': 15000,
        'monthly_bonus_default': 50000,
        'shift_start': '08:30',
        'shift_end': '16:30',
        'late_grace_minutes': 15,
        'today_status': 'online',
        'today_attendance': {
          'check_in_at': '2026-12-23 08:25:00',
          'check_out_at': '2026-12-23 18:25:00',
          'check_in_time': '08:25',
          'check_out_time': '18:25',
          'status': 'online',
          'verification_method': 'gps',
          'overtime_minutes': 120,
        },
        'payroll': {
          'base_salary': 1000000,
          'overtime_minutes': 120,
          'overtime_hours': 2.0,
          'overtime_amount': 30000,
          'bonus_amount': 150000,
          'advance_amount': 200000,
          'absence_days': 1,
          'absence_deduction': 33333,
          'net_salary': 946667,
          'status': 'pending',
        },
        'adjustments': [
          {
            'id': 10,
            'type': 'bonus',
            'amount': 100000,
            'note': 'کۆمیشنی مانگانە',
          },
          {
            'id': 11,
            'type': 'advance',
            'amount': 200000,
            'note': 'پێشینە',
          },
        ],
      },
      {
        'id': 2,
        'full_name': 'ئاریان سەردار محەمەد',
        'phone': '07504445566',
        'job_title': 'supervisor',
        'department': 'گەیاندن',
        'base_salary': 750000,
        'overtime_hourly_rate': 10000,
        'monthly_bonus_default': 0,
        'shift_start': '08:30',
        'shift_end': '16:30',
        'late_grace_minutes': 15,
        'today_status': 'late',
        'today_attendance': {
          'check_in_at': '2026-12-23 09:10:00',
          'check_out_at': null,
          'check_in_time': '09:10',
          'check_out_time': null,
          'status': 'late',
          'verification_method': 'ip',
          'overtime_minutes': 0,
        },
        'payroll': {
          'base_salary': 750000,
          'overtime_minutes': 0,
          'overtime_hours': 0,
          'overtime_amount': 0,
          'bonus_amount': 0,
          'advance_amount': 0,
          'net_salary': 750000,
          'status': 'paid',
          'expense_id': 77,
        },
        'adjustments': const [],
      },
    ],
    'admin_users': const [],
  };
}

void main() {
  test('all 4 translation files stay synced with admin_hr_* keys', () {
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
    for (final k in [
      'admin_hr_payroll_title',
      'admin_hr_tab_attendance',
      'admin_hr_tab_payroll',
      'admin_hr_mark_paid_btn',
      'admin_hr_add_advance_btn',
      'admin_hr_add_bonus_btn',
      'admin_hr_office_settings',
    ]) {
      expect(baseKeys.contains(k), isTrue);
    }
  });

  testWidgets('AdminHrPayrollScreen displays attendance, payroll calculations, filters, and zero BoxShadow', (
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
        home: AdminHrPayrollScreen(initialData: _sampleHrOverview()),
      ),
    );
    await tester.pumpAndSettle();

    // Staff profiles & departments appear
    expect(find.text('کاردۆ ئازاد عەلی'), findsOneWidget);
    expect(find.text('ئاریان سەردار محەمەد'), findsOneWidget);
    expect(find.text('تاقیگە و نموونەوەرگرتن'), findsOneWidget);

    // Verification badges appear in Attendance tab
    expect(find.text('admin_hr_verify_gps'), findsOneWidget);
    expect(find.text('admin_hr_verify_ip'), findsOneWidget);

    // Switch to Monthly Payroll tab -> shows Base, Overtime, Bonus, Advance, Net, Paid action & Paid badge
    await tester.tap(find.text('admin_hr_tab_payroll'));
    await tester.pumpAndSettle();

    expect(find.text('946,667 admin_hr_iqd_suffix'), findsOneWidget);
    expect(find.text('-33,333 admin_hr_iqd_suffix'), findsOneWidget);
    expect(find.text('admin_hr_add_deduction_btn'), findsOneWidget);
    expect(find.text('admin_hr_mark_paid_btn'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('admin_hr_paid_badge'),
      findsOneWidget,
    );

    await tester.drag(find.byType(ListView).first, const Offset(0, 350));
    await tester.pumpAndSettle();

    // Filter by Late -> shows only ئاریان سەردار محەمەد
    final filterBar = find.byKey(const Key('hr_status_filter_list'));
    final lateChip = find.descendant(
      of: filterBar,
      matching: find.text('admin_hr_status_late'),
    );
    await tester.ensureVisible(lateChip);
    await tester.tap(lateChip);
    await tester.pumpAndSettle();

    expect(find.text('ئاریان سەردار محەمەد'), findsOneWidget);
    expect(find.text('کاردۆ ئازاد عەلی'), findsNothing);

    // Zero BoxShadows across entire widget tree
    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });
}
