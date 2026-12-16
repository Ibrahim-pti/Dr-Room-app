import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/records/medical_records_screen.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalFileAssetLoader extends AssetLoader {
  const _LocalFileAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    if (!file.existsSync()) return {};
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

List<dynamic> _sampleLabResults() => [
      {
        'id': 1,
        'lab_name': 'تاقیگەی ڕێبین',
        'lab_name_en': 'Rebin Lab',
        'lab_phone': '07501112233',
        'lab_city': 'Erbil',
        'lab_location': 'شەقامی ٦٠ مەتری',
        'test_name': 'پشکنینی گشتی خوێن (CBC)',
        'test_type': 'خوێن',
        'result_value': '14.2 g/dL',
        'status': 'completed',
        'notes': 'ئەنجام ئاساییە',
        'created_at': '2026-11-30 09:05',
      },
    ];

List<dynamic> _sampleNurseCares() => [
      {
        'id': 'order_10',
        'order_id': 10,
        'source': 'order',
        'title': 'پاکێجی چاودێری پاش نەشتەرگەری',
        'full_title': 'پاکێجی چاودێری پاش نەشتەرگەری',
        'services': ['پاکێجی چاودێری پاش نەشتەرگەری'],
        'items': [
          {
            'name': 'پاکێجی چاودێری پاش نەشتەرگەری',
            'quantity': 1,
            'price': 45000,
          },
        ],
        'nurse_name': 'karwan muhamad',
        'nurse_phone': '07509998877',
        'driver_name': 'Aram Driver',
        'driver_phone': '07507776655',
        'service_type': 'home_nursing',
        'address': 'هەولێر، ئیمپایەر',
        'total_price': 45000,
        'date': '2026-12-02 16:14',
        'notes': 'گۆڕینی پانسمان ڕۆژانە',
        'status': 'تەواوکراو',
        'created_at': '2026-12-02 16:14',
      },
      {
        'id': 'care_11',
        'source': 'care',
        'title': 'پاککردنەوەی برین',
        'full_title': 'پاککردنەوەی برین',
        'nurse_name': 'پەرستاری گەڕۆک',
        'service_type': 'home_nursing',
        'date': '26-11-2026 01:31',
        'status': 'تەواوکراو',
        'created_at': '26-11-2026 01:31',
      },
    ];

void _assertNoShadows(WidgetTester tester) {
  for (final c in tester.widgetList<Container>(find.byType(Container))) {
    final dec = c.decoration;
    if (dec is BoxDecoration) {
      expect(dec.boxShadow, anyOf(isNull, isEmpty));
    }
  }
  for (final ink in tester.widgetList<Ink>(find.byType(Ink))) {
    final dec = ink.decoration;
    if (dec is BoxDecoration) {
      expect(dec.boxShadow, anyOf(isNull, isEmpty));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MedicalRecordsScreen redesigned UI and 12-hour formatting', () {
    testWidgets(
      'displays nurse/lab labels, 12-hour dates, full details in modals, zero shadows, and Android clearance',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await EasyLocalization.ensureInitialized();

        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [
              Locale('ckb'),
              Locale('kmr'),
              Locale('ar'),
              Locale('en'),
            ],
            path: 'assets/translations',
            fallbackLocale: const Locale('ckb'),
            startLocale: const Locale('ckb'),
            assetLoader: const _LocalFileAssetLoader(),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: [
                  ...context.localizationDelegates,
                  const CkbMaterialLocalizations(),
                  const CkbWidgetLocalizations(),
                  const CkbCupertinoLocalizations(),
                  ...GlobalMaterialLocalizations.delegates,
                ],
                builder: (ctx, child) {
                  final mq = MediaQuery.of(ctx);
                  return MediaQuery(
                    data: mq.copyWith(
                      padding: const EdgeInsets.only(top: 24, bottom: 48),
                      viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
                    ),
                    child: child!,
                  );
                },
                home: MedicalRecordsScreen(
                  showBackButton: true,
                  initialLabResults: _sampleLabResults(),
                  initialNurseCares: _sampleNurseCares(),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle(const Duration(milliseconds: 500));

        // Explicit Nurse & Lab provider text and translated 12-hour clock timestamps on cards
        expect(find.text('پەرستار: karwan muhamad'), findsOneWidget);
        expect(find.text('پەرستار: پەرستاری گەڕۆک'), findsOneWidget);
        expect(find.text('تاقیگە: تاقیگەی ڕێبین'), findsOneWidget);
        expect(find.text('2 کانوونی یەکەم 2026 · 4:14 ئێوارە'), findsOneWidget);
        expect(find.text('30 تشرینی دووەم 2026 · 9:05 بەیانی'), findsOneWidget);
        expect(find.text('26 تشرینی دووەم 2026 · 1:31 شەو'), findsOneWidget);
        // Never raw 24-hour or reversed numeric date strings
        expect(find.textContaining('16:14'), findsNothing);
        expect(find.textContaining('26-11-2026'), findsNothing);
        _assertNoShadows(tester);

        // Open Nurse Care details modal
        await tester.tap(find.text('پاکێجی چاودێری پاش نەشتەرگەری'));
        await tester.pumpAndSettle();

        final sheet = find.byType(BottomSheet);
        expect(sheet, findsOneWidget);
        expect(
          find.descendant(of: sheet, matching: find.text('ناوی پەرستار')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('karwan muhamad')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('07509998877')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('Aram Driver • 07507776655'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('پەرستاری ماڵەوە')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('2 کانوونی یەکەم 2026 · 4:14 ئێوارە'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('هەولێر، ئیمپایەر')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('45,000 د.ع')),
          findsAtLeastNWidgets(1),
        );
        expect(
          find.descendant(of: sheet, matching: find.text('گۆڕینی پانسمان ڕۆژانە')),
          findsOneWidget,
        );
        expect(find.textContaining('16:14'), findsNothing);

        // AppBottomSheetContainer clears Android 48dp navigation bar + 20 extra
        final sheetContainers = tester.widgetList<Container>(
          find.descendant(of: sheet, matching: find.byType(Container)),
        );
        expect(
          sheetContainers.any(
            (c) => (c.padding?.resolve(TextDirection.rtl).bottom ?? 0) >= 68.0,
          ),
          isTrue,
        );
        _assertNoShadows(tester);

        // Close Nurse Care sheet
        final closeBtn = find.descendant(of: sheet, matching: find.text('داخستن'));
        await tester.ensureVisible(closeBtn);
        await tester.pumpAndSettle();
        await tester.tap(closeBtn);
        await tester.pumpAndSettle();

        // Open Lab Result details modal
        final labCard = find.text('پشکنینی گشتی خوێن (CBC)');
        await tester.ensureVisible(labCard);
        await tester.pumpAndSettle();
        await tester.tap(labCard);
        await tester.pumpAndSettle();

        expect(sheet, findsOneWidget);
        expect(
          find.descendant(of: sheet, matching: find.text('ناوی تاقیگە')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('تاقیگەی ڕێبین')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('07501112233')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('هەولێر · شەقامی ٦٠ مەتری'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('30 تشرینی دووەم 2026 · 9:05 بەیانی'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('14.2 g/dL')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('ئەنجام ئاساییە')),
          findsOneWidget,
        );
        _assertNoShadows(tester);
      },
    );

    test('all 4 translation files contain aligned records_* keys', () {
      const keys = [
        'records_sections_title',
        'records_all_files',
        'records_all_count',
        'records_lab_category',
        'records_lab_count',
        'records_nurse_category',
        'records_nurse_count',
        'records_list_title',
        'records_total_count',
        'records_provider_lab',
        'records_provider_nurse',
        'records_provider_driver',
        'records_lab_name_label',
        'records_nurse_name_label',
        'records_lab_phone_label',
        'records_nurse_phone_label',
        'records_lab_location_label',
        'records_date_time_label',
        'records_service_type_label',
        'records_address_label',
        'records_total_price_label',
        'records_default_lab_test',
        'records_default_lab_name',
        'records_default_nurse_care',
        'records_default_nurse_name',
        'records_nursing_services_count',
        'records_nursing_services_section',
        'records_status_completed',
        'records_status_recorded',
        'records_status_available',
        'records_status_pending',
        'records_empty_nurse',
        'records_empty_lab',
        'records_empty_all',
        'records_empty_subtitle',
        'records_result_section',
        'records_pdf_title',
        'records_pdf_hint',
        'records_pdf_open_btn',
        'records_lab_report_fallback',
        'records_branded_pdf_title',
        'records_branded_pdf_sub',
        'records_pdf_save_view',
        'records_share_btn',
        'records_symptoms_label',
        'records_vitals_label',
        'records_vital_bp',
        'records_vital_hr',
        'records_vital_temp',
        'records_medication_label',
        'records_provider_info_section',
        'records_source_order',
        'records_source_appointment',
        'records_source_care',
      ];

      for (final lang in ['ckb', 'kmr', 'ar', 'en']) {
        final raw = File('assets/translations/$lang.json').readAsStringSync();
        final map = jsonDecode(raw) as Map<String, dynamic>;
        for (final key in keys) {
          expect(
            map.containsKey(key),
            isTrue,
            reason: 'Missing "$key" in $lang.json',
          );
          expect(
            (map[key] ?? '').toString().trim().isNotEmpty,
            isTrue,
            reason: 'Empty "$key" in $lang.json',
          );
        }
      }
    });
  });
}
