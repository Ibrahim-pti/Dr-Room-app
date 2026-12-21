import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/settings/settings_screen.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileAssetLoader extends AssetLoader {
  const _FileAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'test-admin-token',
      'is_admin': true,
      'user_name': 'Admin User',
      'user_phone': '07500000000',
    });
    await EasyLocalization.ensureInitialized();
  });

  test('All 4 languages translate admin_panel_title as System Management', () {
    final expectedTitles = {
      'ckb': 'بەڕێوەبردنی سیستەم',
      'kmr': 'رێڤەبرنا سیستەمی',
      'ar': 'إدارة النظام',
      'en': 'System Management',
    };
    for (final entry in expectedTitles.entries) {
      final data = jsonDecode(
        File('assets/translations/${entry.key}.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(data['admin_panel_title'], entry.value);
      expect(data['admin_panel_subtitle'].toString(), isNotEmpty);
    }
  });

  testWidgets('SettingsScreen renders System Management card translated without BoxShadow', (tester) async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'test-admin-token',
      'is_admin': true,
      'user_name': 'Admin User',
      'user_phone': '07500000000',
    });
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
        path: 'assets/translations',
        fallbackLocale: const Locale('ckb'),
        startLocale: const Locale('ckb'),
        assetLoader: const _FileAssetLoader(),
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
            home: const SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('بەڕێوەبردنی سیستەم'), findsOneWidget);
    expect(find.text('بەڕێوەبردنی پەرستاری، تاقیگەکان و تەواوی سیستەم'), findsOneWidget);
    expect(find.text('داشبۆردی ئەدمین (Admin Panel)'), findsNothing);

    final cardFinder = find.ancestor(
      of: find.text('بەڕێوەبردنی سیستەم'),
      matching: find.byType(Container),
    );
    for (final container in tester.widgetList<Container>(cardFinder)) {
      final dec = container.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
      }
    }
  });
}
