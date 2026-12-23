import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/providers/order_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/core/utils/image_compress_helper.dart';
import 'package:dr_room/features/admin/admin_visit_reports_screen.dart';
import 'package:dr_room/features/driver/driver_order_clinical_card.dart';
import 'package:dr_room/features/driver/visit_report_form_sheet.dart';
import 'package:dr_room/features/orders/widgets/visit_report_summary_card.dart';
import 'package:dr_room/features/records/patient_emr_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Widget _wrap(Widget child) {
  return MaterialApp(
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
    home: Scaffold(body: child),
  );
}

void main() {
  test('all 4 translation files stay in sync with visit_report_* keys', () {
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
    for (final key in [
      'visit_report_title',
      'visit_report_vitals_title',
      'visit_report_summary_title',
      'visit_report_status_success',
      'visit_report_status_partial',
      'visit_report_status_not_completed',
      'visit_report_submit_complete_btn',
      'visit_report_submit_save_btn',
      'visit_report_badge_ready',
      'driver_patient_emr_btn',
      'driver_write_visit_report_btn',
      'driver_edit_visit_report_btn',
    ]) {
      expect(baseKeys.contains(key), isTrue);
    }
  });

  test('ImageCompressHelper shrinks large high-resolution PNG down to compact JPG', () async {
    final large = img.Image(width: 2400, height: 1800);
    for (var y = 0; y < large.height; y += 4) {
      for (var x = 0; x < large.width; x += 4) {
        large.setPixelRgb(x, y, (x * 13) % 255, (y * 7) % 255, ((x + y) * 5) % 255);
      }
    }
    final tmpIn = File('${Directory.systemTemp.path}/test_visit_large.png');
    await tmpIn.writeAsBytes(img.encodePng(large), flush: true);

    final compressedPath = await ImageCompressHelper.compressFile(
      tmpIn.path,
      maxDimension: 1200,
      quality: 60,
    );
    final compressedFile = File(compressedPath);
    expect(await compressedFile.exists(), isTrue);
    expect(await compressedFile.length(), lessThan(await tmpIn.length()));

    if (await tmpIn.exists()) await tmpIn.delete();
    if (compressedPath != tmpIn.path && await compressedFile.exists()) {
      await compressedFile.delete();
    }
  });

  test('OrderModel parses visit_report cleanly', () {
    final model = OrderModel.fromJson({
      'id': 33,
      'service_type': 'Nursing Services',
      'status': 'completed',
      'total_price': 90000,
      'created_at': '2026-12-23T09:00:00Z',
      'visit_report': {
        'id': 5,
        'order_id': 33,
        'order_number': '#33',
        'staff_name': 'karwan muhamad',
        'patient_name': 'aras muhama',
        'blood_pressure': '120/80 mmHg',
        'heart_rate': 76,
        'service_performed': 'پاکێجی چاودێری پاش نەشتەرگەری',
        'execution_status': 'success',
      },
    });
    expect(model.visitReport, isNotNull);
    expect(model.visitReport!['blood_pressure'], '120/80 mmHg');
  });

  testWidgets('VisitReportFormSheet auto-fills service, validates not_completed reason, and displays vitals', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        VisitReportFormSheet(
          order: {
            'id': 33,
            'service_type': 'Nursing Services',
            'patient': {'name': 'aras muhama'},
            'items': [
              {'name': 'دانانی کانۆلا'},
            ],
          },
          onSubmitted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('دانانی کانۆلا'), findsOneWidget);
    expect(find.text('visit_report_status_success'), findsOneWidget);
    expect(find.text('visit_report_status_not_completed'), findsOneWidget);

    // Selecting not_completed reveals failure reason input
    await tester.ensureVisible(find.text('visit_report_status_not_completed'));
    await tester.tap(find.text('visit_report_status_not_completed'));
    await tester.pumpAndSettle();
    expect(find.text('visit_report_failure_reason'), findsOneWidget);
  });

  testWidgets('AdminVisitReportsScreen renders summary KPIs, filter pills, VisitReportSummaryCard, and zero BoxShadow', (
    tester,
  ) async {
    final payload = {
      'summary': {
        'total': 2,
        'success_count': 1,
        'partial_count': 1,
        'not_completed_count': 0,
      },
      'data': [
        {
          'id': 1,
          'order_id': 33,
          'order_number': '#33',
          'staff_name': 'karwan muhamad',
          'patient_name': 'aras muhama',
          'blood_pressure': '120/80 mmHg',
          'heart_rate': 78,
          'temperature': 36.8,
          'oxygen_saturation': 98,
          'blood_glucose': 102,
          'service_performed': 'دانانی کانۆلا',
          'execution_status': 'success',
          'nurse_notes': 'دۆخی جێگیرە',
          'recorded_at_display': '2026-12-23 09:30 AM',
          'attachment_urls': const [],
        },
        {
          'id': 2,
          'order_id': 34,
          'order_number': '#34',
          'staff_name': 'sara ali',
          'patient_name': 'dara omar',
          'service_performed': 'برینپێچ',
          'execution_status': 'partial',
          'nurse_notes': 'بەشێکی کرا',
          'recorded_at_display': '2026-12-23 10:15 AM',
          'attachment_urls': const [],
        },
      ],
    };

    await tester.pumpWidget(
      _wrap(AdminVisitReportsScreen(initialPayload: payload)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(VisitReportSummaryCard), findsOneWidget);
    expect(find.text('120/80 mmHg'), findsOneWidget);
    expect(find.text('دۆخی جێگیرە'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(find.text('بەشێکی کرا'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, 320));
    await tester.pumpAndSettle();

    // Filter by partial
    final filterBar = find.byKey(const Key('visit_report_filter_list'));
    final partialChip = find.descendant(
      of: filterBar,
      matching: find.text('visit_report_filter_partial'),
    );
    await tester.ensureVisible(partialChip);
    await tester.tap(partialChip);
    await tester.pumpAndSettle();

    expect(find.byType(VisitReportSummaryCard), findsOneWidget);
    expect(find.text('بەشێکی کرا'), findsOneWidget);
    expect(find.text('دۆخی جێگیرە'), findsNothing);

    // Zero BoxShadows across rendered widgets
    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });

  testWidgets(
      'DriverOrderClinicalActionsCard shows EMR + Write Report on completed order #33 without report, opens read-only EMR, and renders inline report preview',
      (tester) async {
    final completedOrderNoReport = <String, dynamic>{
      'id': 33,
      'patient_id': 77,
      'status': 'completed',
      'delivery_status': 'delivered',
      'is_nursing': true,
      'service_type': 'Nursing Services',
      'patient': {'name': 'aras muhama'},
      'patient_emr': {
        'blood_type': 'O+',
        'allergies': ['Penicillin'],
        'chronic_diseases': ['Hypertension'],
        'current_medications': ['Amlodipine 5mg'],
        'past_surgeries': const [],
        'emergency_notes': 'Monitor BP before injection',
      },
      'visit_report': null,
      'items': [
        {'name': 'پاکێجی چاودێری پاش نەشتەرگەری', 'quantity': 1, 'price': 90000},
      ],
    };

    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: DriverOrderClinicalActionsCard(
            order: completedOrderNoReport,
            onReportSaved: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('O+'), findsOneWidget);
    expect(find.text('driver_patient_emr_btn'), findsOneWidget);
    expect(find.text('driver_write_visit_report_btn'), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }

    // Tap Patient Health File button -> opens read-only PatientEmrScreen populated from initialEmr
    await tester.tap(find.text('driver_patient_emr_btn'));
    await tester.pumpAndSettle();
    expect(find.byType(PatientEmrScreen), findsOneWidget);
    expect(find.text('Monitor BP before injection'), findsOneWidget);

    Navigator.of(tester.element(find.byType(PatientEmrScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(PatientEmrScreen), findsNothing);

    // Now verify card state when a visit report already exists
    final orderWithReport = Map<String, dynamic>.from(completedOrderNoReport)
      ..['visit_report'] = {
        'id': 9,
        'order_id': 33,
        'order_number': '#33',
        'staff_name': 'karwan muhamad',
        'patient_name': 'aras muhama',
        'blood_pressure': '120/80 mmHg',
        'heart_rate': 76,
        'temperature': 36.7,
        'oxygen_saturation': 98,
        'service_performed': 'پاکێجی چاودێری پاش نەشتەرگەری',
        'execution_status': 'success',
        'status_label': 'بە سەرکەوتوویی و بێ کێشە تەواو بوو',
        'nurse_notes': 'دۆخی جێگیرە',
        'attachment_urls': const [],
      };

    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: DriverOrderClinicalActionsCard(
            order: orderWithReport,
            onReportSaved: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BP 120/80 mmHg'), findsOneWidget);
    expect(find.text('HR 76'), findsOneWidget);
    expect(find.text('visit_report_view_btn'), findsOneWidget);
    expect(find.text('driver_edit_visit_report_btn'), findsOneWidget);
  });

  testWidgets('VisitReportFormSheet pre-fills initialReport when completeOrder is false',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        VisitReportFormSheet(
          completeOrder: false,
          initialReport: const {
            'blood_pressure': '118/78 mmHg',
            'heart_rate': 72,
            'service_performed': 'پاکێجی چاودێری پاش نەشتەرگەری',
            'execution_status': 'partial',
            'nurse_notes': 'تێبینی پێشتر',
          },
          order: const {
            'id': 33,
            'service_type': 'Nursing Services',
            'patient': {'name': 'aras muhama'},
            'items': [],
          },
          onSubmitted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('118/78 mmHg'), findsOneWidget);
    expect(find.text('تێبینی پێشتر'), findsOneWidget);
    expect(find.text('visit_report_submit_save_btn'), findsOneWidget);
  });
}
