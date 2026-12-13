import 'dart:convert';
import 'dart:io';

import 'package:dr_room/features/admin/admin_menu_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

void main() {
  test('all translation files contain admin_menu keys', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    const keys = [
      'admin_menu_title',
      'admin_menu_subtitle',
      'admin_menu_sec_system',
      'admin_menu_sec_monitoring',
      'admin_menu_sec_finance',
      'admin_menu_sec_admin_staff',
      'admin_menu_report_branding',
      'admin_menu_report_branding_sub',
      'admin_menu_service_fee_sub',
      'admin_menu_commission',
      'admin_menu_commission_sub',
      'admin_menu_lab_results_sub',
      'admin_menu_reviews',
      'admin_menu_reviews_sub',
      'admin_menu_emergency',
      'admin_menu_emergency_sub',
      'admin_menu_expenses_sub',
      'admin_menu_patients',
      'admin_menu_patients_sub',
      'admin_menu_staff',
      'admin_menu_staff_sub',
      'admin_menu_activity_log',
      'admin_menu_activity_log_sub',
      'admin_menu_logout_sub',
      'admin_menu_logout_title',
      'admin_menu_logout_confirm_msg',
      'admin_menu_logout_confirm_btn',
      'service_fee',
      'lab_results_monitor',
      'budget_and_expenses',
      'log_out',
    ];

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in keys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing or empty "$key" in $code.json',
        );
      }
    }
  });

  testWidgets('AdminMenuScreen hides recruitment options item and has no shadows', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AdminMenuScreen(),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(find.byIcon(Iconsax.book_1), findsNothing);
    expect(find.textContaining('بڕوانامە'), findsNothing);

    final containers = tester.widgetList<Container>(find.byType(Container));
    for (final c in containers) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(
          deco.boxShadow == null || deco.boxShadow!.isEmpty,
          isTrue,
          reason: 'Expected no BoxShadow in AdminMenuScreen',
        );
      }
    }
  });
}
