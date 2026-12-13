import 'dart:convert';
import 'dart:io';

import 'package:dr_room/features/admin/admin_activity_log_screen.dart';
import 'package:dr_room/features/admin/admin_ui.dart';
import 'package:dr_room/features/admin/services/activity_log_pdf_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all translation locales contain activity log and review moderation keys', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    const requiredKeys = [
      'activity_log_title',
      'activity_log_subtitle',
      'activity_filter_hid_review',
      'activity_filter_restored_review',
      'activity_filter_deleted_review',
      'activity_action_hid_review',
      'activity_action_restored_review',
      'activity_action_deleted_review',
      'subject_lab_review',
      'subject_nurse_review',
      'subject_doctor_review',
      'subject_pharmacy_review',
      'admin_reviews_title',
      'admin_reviews_hide_btn',
      'admin_reviews_restore_btn',
      'admin_reviews_delete_btn',
    ];

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in requiredKeys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing "$key" in $code.json',
        );
      }
    }
  });

  test('AdminUi.cardDecoration renders cleanly without BoxShadow', () {
    final deco = AdminUi.cardDecoration;
    expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
  });

  testWidgets('AdminActivityLogScreen includes review moderation filter chips without shadows', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AdminActivityLogScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('activity_filter_hid_review'), findsOneWidget);
    expect(find.text('activity_filter_restored_review'), findsOneWidget);
    expect(find.text('activity_filter_deleted_review'), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });

  test('ActivityLogPdfService builds valid PDF when filtering hid_review', () async {
    final doc = await ActivityLogPdfService.generate({
      'logs': [
        {
          'id': 1,
          'user_name': 'Admin User',
          'user_role': 'admin',
          'action': 'hid_review',
          'subject_type': 'App\\Models\\NurseReview',
          'subject_label': 'هەڵسەنگاندن #5 (1★)',
          'created_at': '2026-12-01T10:00:00Z',
        },
      ],
      'summary': {
        'total': 1,
        'staff': 1,
        'by_action': {'hid_review': 1},
      },
      'filters': {'from': '', 'to': '', 'action': 'hid_review', 'search': ''},
      'truncated': false,
      'branding': {},
      'generated_at': '2026-12-01 13:00',
    });

    final bytes = await doc.save();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
