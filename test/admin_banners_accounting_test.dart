import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_banners_screen.dart';
import 'package:dr_room/features/admin/widgets/admin_pdf_actions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MapAssetLoader extends AssetLoader {
  const _MapAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => {};
}

Widget _wrapBanners(Widget child) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _MapAssetLoader(),
    saveLocale: false,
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
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  test('All 4 translation files contain aligned admin_banners and analytics_banner keys', () {
    const keys = [
      'admin_banners_title',
      'admin_banners_add',
      'admin_banners_price_label',
      'admin_banners_accounting_note',
      'admin_banners_tab_active',
      'admin_banners_tab_archive',
      'admin_banners_total_revenue',
      'admin_banners_general_account_badge',
      'admin_banners_archive_btn',
      'admin_banners_restore_btn',
      'analytics_banner_revenue',
      'analytics_banner_tag',
    ];
    final maps = <String, Map<String, dynamic>>{};
    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final map = jsonDecode(File('assets/translations/$code.json').readAsStringSync())
          as Map<String, dynamic>;
      maps[code] = map;
      for (final k in keys) {
        expect((map[k] ?? '').toString().trim(), isNotEmpty, reason: '$k missing in $code');
      }
    }
    final base = maps['ckb']!.keys.toSet();
    for (final code in ['kmr', 'ar', 'en']) {
      expect(maps[code]!.keys.toSet(), base, reason: 'Parity mismatch in $code');
    }
  });

  testWidgets(
    'AdminBannersScreen shows General Accounting totals, separates Active & Old Archive tabs, filters by weekday, and has zero BoxShadow',
    (tester) async {
      final sampleBanners = [
        {
          'id': 1,
          'title': 'تاقیگەی کوردستان',
          'advertiser_name': 'Kurdistan Lab',
          'price': 150000,
          'payment_method': 'cash',
          'ad_date': '2026-12-02', // Wednesday
          'is_active': true,
          'is_archived': false,
          'is_effectively_archived': false,
          'image_path': '',
        },
        {
          'id': 2,
          'title': 'ریکلامی کۆنی خەزان',
          'advertiser_name': 'Xezan Sazy',
          'price': 200000,
          'payment_method': 'fastpay',
          'ad_date': '2026-12-04', // Friday
          'is_active': false,
          'is_archived': true,
          'is_effectively_archived': true,
          'image_path': '',
        },
      ];

      await tester.pumpWidget(
        _wrapBanners(AdminBannersScreen(initialBannersOverride: sampleBanners)),
      );
      await tester.pumpAndSettle();

      // Totals: 350,000 total, 150,000 active, 200,000 archived
      expect(find.textContaining('350,000'), findsOneWidget);
      expect(find.textContaining('150,000'), findsWidgets);
      expect(find.textContaining('200,000'), findsWidgets);
      expect(find.byType(AdminPdfActions), findsOneWidget);

      // Tabs counts
      expect(find.text('admin_banners_tab_active (1)'), findsOneWidget);
      expect(find.text('admin_banners_tab_archive (1)'), findsOneWidget);

      // Active banner shows weekday + date
      expect(find.text('تاقیگەی کوردستان'), findsOneWidget);
      expect(find.textContaining('چوارشەممە'), findsWidgets);
      expect(find.text('ریکلامی کۆنی خەزان'), findsNothing);

      // Switch to Old Archive tab -> shows archived banner
      await tester.tap(find.text('admin_banners_tab_archive (1)'));
      await tester.pumpAndSettle();
      expect(find.text('ریکلامی کۆنی خەزان'), findsOneWidget);

      // Filter by Wednesday ('چوارشەممە') removes Friday archived ad
      await tester.ensureVisible(find.text('چوارشەممە'));
      await tester.tap(find.text('چوارشەممە'));
      await tester.pumpAndSettle();
      expect(find.text('admin_banners_tab_archive (0)'), findsOneWidget);
      expect(find.text('admin_banners_tab_active (1)'), findsOneWidget);

      // Zero BoxShadow on screen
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
