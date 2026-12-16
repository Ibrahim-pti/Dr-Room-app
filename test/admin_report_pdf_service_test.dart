import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_labs_screen.dart';
import 'package:dr_room/features/admin/services/admin_report_pdf_service.dart';
import 'package:dr_room/features/admin/widgets/admin_pdf_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AdminReportPdfService', () {
    test('builds valid multi-page PDF for health centers and delivery lists', () async {
      final payload = AdminReportPayload(
        reportTitle: 'ڕاپۆرتی ناوەندە تەندروستییەکان و پەرستاران',
        reportSubtitle: 'هەموو ناوەند و پەرستارە تۆمارکراوەکان 🎉',
        fileNamePrefix: 'HealthCenters',
        accentColor: AdminReportPdfService.pink,
        badgeLabel: 'ناوەندە تەندروستییەکان',
        generatedAt: DateTime(2026, 12, 16, 16, 20),
        filterNotes: const ['شار: هەولێر', 'جۆر: پەرستاری ماڵەوە'],
        kpis: const [
          AdminPdfKpi(label: 'کۆی گشتی', value: '65', color: AdminReportPdfService.pink),
          AdminPdfKpi(label: 'پەسەندکراو', value: '58', color: AdminReportPdfService.emerald),
          AdminPdfKpi(label: 'چاوەڕێکراو', value: '7', color: AdminReportPdfService.amber),
          AdminPdfKpi(label: 'ئێستا لە هێڵ', value: '24', color: AdminReportPdfService.blue),
        ],
        sections: [
          AdminPdfSection(
            title: 'لیستی ناوەندە تەندروستییەکان',
            columns: const [
              AdminPdfColumn(header: 'ناو', flex: 2.0),
              AdminPdfColumn(header: 'مۆبایل', flex: 1.3),
              AdminPdfColumn(header: 'شار', flex: 1.0),
              AdminPdfColumn(header: 'جۆر', flex: 1.3),
              AdminPdfColumn(header: 'دۆخ', flex: 1.0),
            ],
            rows: List.generate(
              65,
              (i) => [
                AdminPdfCell('ناوەندی تەندروستی #$i', bold: true),
                const AdminPdfCell('07501112233'),
                const AdminPdfCell('هەولێر'),
                const AdminPdfCell('پەرستاری ماڵەوە'),
                AdminPdfCell(
                  i % 5 == 0 ? 'چاوەڕێکراو' : 'پەسەندکراو',
                  bold: true,
                  color: i % 5 == 0
                      ? AdminReportPdfService.amber
                      : AdminReportPdfService.emerald,
                ),
              ],
            ),
          ),
        ],
      );

      final doc = await AdminReportPdfService.generate(
        payload,
        fetchRemoteLogo: false,
      );
      final bytes = await doc.save();
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(3000));
    });

    test('builds valid profile PDF with info grid and handles empty tables', () async {
      final payload = AdminReportPayload(
        reportTitle: 'کاروان محمد',
        reportSubtitle: 'کارمەندی گەیاندن (دلیڤەری)',
        fileNamePrefix: 'Delivery_1',
        accentColor: AdminReportPdfService.emerald,
        generatedAt: DateTime(2026, 12, 16, 9, 15),
        infoSectionTitle: 'زانیارییە سەرەکییەکان',
        infoItems: const [
          AdminPdfInfoItem(label: 'ناو', value: 'کاروان محمد'),
          AdminPdfInfoItem(label: 'مۆبایل', value: '07509998877'),
          AdminPdfInfoItem(label: 'شار', value: 'هەولێر'),
          AdminPdfInfoItem(label: 'دۆخ', value: 'ئامادە'),
        ],
        sections: const [
          AdminPdfSection(
            title: 'گەیاندنەکان',
            columns: [
              AdminPdfColumn(header: 'ژمارە'),
              AdminPdfColumn(header: 'نرخ'),
            ],
            rows: [],
            emptyMessage: 'هیچ گەیاندنێک نییە',
          ),
        ],
      );

      final doc = await AdminReportPdfService.generate(
        payload,
        fetchRemoteLogo: false,
      );
      final bytes = await doc.save();
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(1500));
    });

    test('formats dates and times strictly in 12-hour format across locales', () {
      final ckbPm = AdminReportPdfService.formatDateTime12(
        '2026-12-16 16:14',
        localeCode: 'ckb',
      );
      expect(ckbPm, contains('4:14'));
      expect(ckbPm, contains('ئێوارە'));
      expect(ckbPm.contains('16:14'), isFalse);

      final enPm = AdminReportPdfService.formatDateTime12(
        DateTime(2026, 12, 16, 16, 14),
        localeCode: 'en',
      );
      expect(enPm, contains('4:14 PM'));
    });
  });

  group('AdminPdfActions widget & translations', () {
    testWidgets('compact mode opens export sheet without shadows and full mode renders both icons', (tester) async {
      final samplePayload = AdminReportPayload(
        reportTitle: 'Test Report',
        fileNamePrefix: 'Test',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AdminPdfActions(
                  compact: false,
                  buildPayload: () => samplePayload,
                ),
                AdminPdfActions(
                  compact: true,
                  buildPayload: () => samplePayload,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byIcon(Iconsax.export_1), findsOneWidget);
      expect(find.byIcon(Iconsax.document_download), findsNWidgets(2));

      // Tap compact PDF button to open modal sheet
      await tester.tap(find.byIcon(Iconsax.document_download).last);
      await tester.pumpAndSettle();

      expect(find.text('admin_pdf_choose_action'), findsOneWidget);
      expect(find.text('activity_log_pdf_save'), findsOneWidget);
      expect(find.text('activity_log_pdf_send'), findsOneWidget);

      for (final c in tester.widgetList<Container>(find.byType(Container))) {
        final dec = c.decoration;
        if (dec is BoxDecoration) {
          expect(dec.boxShadow, anyOf(isNull, isEmpty));
        }
      }
    });

    testWidgets('AdminLabsScreen renders PDF export actions in AppBar', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ckb'),
          supportedLocales: [Locale('ckb'), Locale('en')],
          localizationsDelegates: [
            CkbMaterialLocalizations(),
            CkbWidgetLocalizations(),
            CkbCupertinoLocalizations(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: AdminLabsScreen(initialLabs: []),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Iconsax.document_download), findsOneWidget);
      expect(find.byIcon(Iconsax.export_1), findsOneWidget);
    });

    test('all 4 translation files contain admin_pdf keys', () {
      const keys = [
        'admin_pdf_report',
        'admin_pdf_download',
        'admin_pdf_generating',
        'admin_pdf_no_data',
        'admin_pdf_choose_action',
        'activity_log_pdf_save',
        'activity_log_pdf_send',
        'activity_log_pdf_err',
      ];
      for (final lang in ['ckb', 'kmr', 'ar', 'en']) {
        final raw = File('assets/translations/$lang.json').readAsStringSync();
        final map = jsonDecode(raw) as Map<String, dynamic>;
        for (final k in keys) {
          expect(map.containsKey(k), isTrue, reason: 'Missing $k in $lang.json');
          expect((map[k] ?? '').toString().trim().isNotEmpty, isTrue);
        }
      }
    });
  });
}
