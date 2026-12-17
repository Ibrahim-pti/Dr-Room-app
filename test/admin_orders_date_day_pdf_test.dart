import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/providers/admin_order_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/core/utils/date_format_utils.dart';
import 'package:dr_room/features/admin/admin_orders_screen.dart';
import 'package:dr_room/features/admin/widgets/admin_pdf_actions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MapAssetLoader extends AssetLoader {
  const _MapAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => {};
}

Widget _wrapOrders(Widget child) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _MapAssetLoader(),
    saveLocale: false,
    child: MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => AdminOrderProvider())],
      child: Builder(
        builder: (ctx) => MaterialApp(
          locale: ctx.locale,
          supportedLocales: ctx.supportedLocales,
          localizationsDelegates: [
            ...ctx.localizationDelegates,
            const CkbMaterialLocalizations(),
            const CkbWidgetLocalizations(),
            const CkbCupertinoLocalizations(),
          ],
          home: child,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  test('All 4 translation files contain admin_orders date/day/pdf keys', () {
    const keys = [
      'admin_orders_all_dates',
      'admin_orders_today',
      'admin_orders_pick_date',
      'admin_orders_pick_range',
      'admin_orders_all_days',
      'admin_orders_print_pdf',
      'admin_orders_clear_filter',
      'admin_orders_filter_date_note',
      'admin_orders_filter_day_note',
    ];
    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final map = jsonDecode(File('assets/translations/$code.json').readAsStringSync())
          as Map<String, dynamic>;
      for (final k in keys) {
        expect((map[k] ?? '').toString().trim(), isNotEmpty, reason: '$k missing in $code');
      }
    }
  });

  test('DateFormatUtils.formatLocalizedDateTimeWithWeekday12 includes weekday and 12h time in all locales', () {
    // 2026-12-02 is Wednesday
    const sample = '2026-12-02 16:13:00';
    expect(
      DateFormatUtils.formatLocalizedDateTimeWithWeekday12(sample, localeCode: 'ckb'),
      contains('چوارشەممە'),
    );
    expect(
      DateFormatUtils.formatLocalizedDateTimeWithWeekday12(sample, localeCode: 'kmr'),
      contains('چوارشەم'),
    );
    expect(
      DateFormatUtils.formatLocalizedDateTimeWithWeekday12(sample, localeCode: 'ar'),
      contains('الأربعاء'),
    );
    expect(
      DateFormatUtils.formatLocalizedDateTimeWithWeekday12(sample, localeCode: 'en'),
      contains('Wednesday'),
    );
  });

  testWidgets(
    'AdminOrdersScreen filters orders by weekday & date and renders PDF print controls without card shadows',
    (tester) async {
      final now = DateTime.now();
      // Pick two distinct weekdays: 2026-12-02 (Wednesday) & 2026-12-04 (Friday)
      final sampleOrders = [
        {
          'id': 33,
          'status': 'completed',
          'service_type': 'nursing',
          'total_price': 90000,
          'created_at': '2026-12-02 16:13:00',
          'patient_details': {'name': 'Aras Muhamad', 'phone': '07500000000'},
          'assigned_nurse': {'name': 'Karwan Muhamad', 'phone': '07502332020'},
          'items': [
            {'item_name': 'Nursing', 'quantity': 1, 'price': 90000},
          ],
        },
        {
          'id': 34,
          'status': 'completed',
          'service_type': 'lab',
          'total_price': 45000,
          'created_at': '2026-12-04 10:05:00',
          'patient_details': {'name': 'Sara Ali', 'phone': '07501112233'},
          'assigned_lab': {'name': 'Professional Lab', 'phone': '07505828185'},
          'items': [
            {'item_name': 'CBC', 'quantity': 1, 'price': 45000},
          ],
        },
        {
          'id': 35,
          'status': 'pending',
          'service_type': 'nursing',
          'total_price': 25000,
          'created_at': now.toIso8601String(),
          'patient_details': {'name': 'Today Patient', 'phone': '07509998877'},
          'assigned_nurse': {'name': 'Harez Ahmad', 'phone': '07704455656'},
          'items': [
            {'item_name': 'Injection', 'quantity': 1, 'price': 25000},
          ],
        },
      ];

      await tester.pumpWidget(
        _wrapOrders(AdminOrdersScreen(initialOrdersOverride: sampleOrders)),
      );
      await tester.pumpAndSettle();

      // Both top AdminPdfActions and inline Print/PDF pill + date/day chips appear
      expect(find.byType(AdminPdfActions), findsOneWidget);
      expect(find.text('admin_orders_print_pdf'), findsOneWidget);
      expect(find.text('admin_orders_today'), findsOneWidget);
      expect(find.text('admin_orders_all_days'), findsOneWidget);
      expect(find.text('چوارشەممە'), findsOneWidget);
      expect(find.text('هەینی'), findsOneWidget);

      // Initially: 1 pending (#35), 2 completed (#33 & #34)
      expect(find.text('نوێ (1)'), findsOneWidget);
      expect(find.text('تەواوبوو (2)'), findsOneWidget);

      // Filter by Wednesday ('چوارشەممە') -> #33 stays completed, #34 filtered out
      await tester.ensureVisible(find.text('چوارشەممە'));
      await tester.tap(find.text('چوارشەممە'));
      await tester.pumpAndSettle();
      expect(find.text('تەواوبوو (1)'), findsOneWidget);

      // Clear filter restores all orders, then tap Today ('admin_orders_today') -> 1 pending, 0 completed
      await tester.ensureVisible(find.text('admin_orders_clear_filter'));
      await tester.tap(find.text('admin_orders_clear_filter'));
      await tester.pumpAndSettle();
      expect(find.text('تەواوبوو (2)'), findsOneWidget);

      await tester.ensureVisible(find.text('admin_orders_today'));
      await tester.tap(find.text('admin_orders_today'));
      await tester.pumpAndSettle();
      expect(find.text('نوێ (1)'), findsOneWidget);
      expect(find.text('تەواوبوو (0)'), findsOneWidget);

      // Verify zero BoxShadow on screen
      final boxes = tester.widgetList<Container>(find.byType(Container));
      for (final b in boxes) {
        final dec = b.decoration;
        if (dec is BoxDecoration) {
          expect(dec.boxShadow ?? const [], isEmpty);
        }
      }
    },
  );
}
