import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/home/widgets/top_labs_section.dart';
import 'package:dr_room/features/home/widgets/top_nurses_section.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileAssetLoader extends AssetLoader {
  const _FileAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    return jsonDecode(
      File('$path/${locale.languageCode}.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  }
}

Widget _wrapHome(Widget child) {
  return EasyLocalization(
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
        home: Scaffold(body: SingleChildScrollView(child: child)),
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

  testWidgets('TopLabsSection removes hardcoded 25-35 minutes and shows real API data with zero BoxShadow', (tester) async {
    final labs = [
      {
        'id': 1,
        'name': 'Bio Lab',
        'name_ckb': 'تاقیگەی بایۆ',
        'city_ckb': 'هەولێر',
        'tests_count': 14,
        'opening_hours': '08:00 AM - 10:00 PM',
        'rating': 4.8,
        'is_open': true,
      },
      {
        'id': 2,
        'name': 'Soran Lab',
        'name_ckb': 'تاقیگەی سۆران',
        'city_ckb': 'دهۆک',
        'tests_count': 0,
        'opening_hours': '09:00 AM - 08:00 PM',
        'rating': 0,
        'is_open': false,
      },
    ];

    await tester.pumpWidget(_wrapHome(TopLabsSection(topLabs: labs)));
    await tester.pumpAndSettle();

    expect(find.textContaining('٢٥-٣٥'), findsNothing);
    expect(find.textContaining('خولەک'), findsNothing);
    expect(find.text('14 پشکنینەکان'), findsOneWidget);
    expect(find.text('09:00 AM - 08:00 PM'), findsOneWidget);
    expect(find.text('کراوەیە'), findsOneWidget);
    expect(find.text('داخراوە'), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final dec = c.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
      }
    }
  });

  testWidgets('TopNursesSection renders real service_type, city, specialty, and rating without BoxShadow', (tester) async {
    final nurses = [
      {
        'id': 10,
        'name_ckb': 'کلینیکی هیوا',
        'specialty_ckb': 'پەرستاری خێرا',
        'city_ckb': 'هەولێر',
        'service_type': 'clinic',
        'rating': 4.7,
        'total_reviews': 12,
      },
      {
        'id': 11,
        'name_ckb': 'پەرستار کاروان',
        'specialty_ckb': 'چاودێری گشتی',
        'city_ckb': 'سلێمانی',
        'service_type': 'home_nursing',
        'rating': 0.0,
        'total_reviews': 0,
      },
    ];

    await tester.pumpWidget(_wrapHome(TopNursesSection(topNurses: nurses)));
    await tester.pumpAndSettle();

    expect(find.text('کلینیک'), findsOneWidget);
    expect(find.text('پەرستاری ماڵەوە'), findsOneWidget);
    expect(find.text('هەولێر'), findsOneWidget);
    expect(find.text('سلێمانی'), findsOneWidget);
    expect(find.text('4.7 (12)'), findsOneWidget);
    expect(find.text('0.0 (0)'), findsOneWidget);
    // Old fake 45 review fallback must never appear
    expect(find.text('(45)'), findsNothing);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final dec = c.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
      }
    }
  });
}
