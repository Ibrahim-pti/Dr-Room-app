import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/nursing/nurse_list_screen.dart';
import 'package:dr_room/features/nursing/nursing_service_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

void main() {
  group('NursingServiceTypes', () {
    test('normalizes legacy and localized service_type values to portal canonical keys', () {
      expect(NursingServiceTypes.normalizeServiceType(null), 'home_nursing');
      expect(NursingServiceTypes.normalizeServiceType(''), 'home_nursing');
      expect(NursingServiceTypes.normalizeServiceType('home'), 'home_nursing');
      expect(
        NursingServiceTypes.normalizeServiceType('home_nursing'),
        'home_nursing',
      );
      expect(NursingServiceTypes.normalizeServiceType('پەرستاری ماڵەوە'), 'home_nursing');
      expect(NursingServiceTypes.normalizeServiceType('Clinic'), 'clinic');
      expect(NursingServiceTypes.normalizeServiceType('کلینیک'), 'clinic');
      expect(NursingServiceTypes.normalizeServiceType('Hospital'), 'hospital');
      expect(NursingServiceTypes.normalizeServiceType('نەخۆشخانە'), 'hospital');
      expect(NursingServiceTypes.normalizeServiceType('خەستەخانە'), 'hospital');
    });

    test('provides localized labels for all 4 locales', () {
      expect(
        NursingServiceTypes.label('home_nursing', localeCode: 'ckb'),
        'پەرستاری ماڵەوە',
      );
      expect(
        NursingServiceTypes.label('home_nursing', localeCode: 'kmr'),
        'پەرستاریا مالێ',
      );
      expect(
        NursingServiceTypes.label('home_nursing', localeCode: 'ar'),
        'تمريض منزلي',
      );
      expect(
        NursingServiceTypes.label('home_nursing', localeCode: 'en'),
        'Home Nursing',
      );
      expect(
        NursingServiceTypes.label('hospital', localeCode: 'ckb'),
        'نەخۆشخانە',
      );
      expect(
        NursingServiceTypes.label('hospital', localeCode: 'ar'),
        'مستشفى',
      );
      expect(NursingServiceTypes.label('clinic', localeCode: 'en'), 'Clinic');
    });

    test('canonicalizes and deduplicates cities across languages', () {
      final cities = NursingServiceTypes.extractCityKeys([
        {'city': 'Erbil'},
        {'city': 'هەولێر'},
        {'city': 'أربيل'},
        {'city': 'دهۆک'},
      ]);
      expect(cities, ['all', 'erbil', 'duhok']);
      expect(
        NursingServiceTypes.cityDisplayName('erbil', localeCode: 'ckb'),
        'هەولێر',
      );
      expect(
        NursingServiceTypes.cityDisplayName('erbil', localeCode: 'ar'),
        'أربيل',
      );
      expect(
        NursingServiceTypes.cityDisplayName('هەولێر', localeCode: 'en'),
        'Erbil',
      );
    });

    test('filterNurses matches service_type, localized city, and multilingual search', () {
      final nurses = <Map<String, dynamic>>[
        {
          'id': 1,
          'name': 'سارا',
          'name_en': 'Sara Home',
          'specialty': 'چاودێری گشتی',
          'city': 'هەولێر',
          'city_en': 'Erbil',
          'service_type': null, // legacy null -> home_nursing
          'custom_services': [
            {'name': 'دانانی کانیۆلا', 'name_en': 'IV Cannula'},
          ],
        },
        {
          'id': 2,
          'name': 'نەخۆشخانەی هیوا',
          'specialty': 'فریاکەوتن',
          'city': 'Duhok',
          'service_type': 'hospital',
        },
        {
          'id': 3,
          'name': 'کلینیکی ژین',
          'specialty': 'دەرزی و پانسمان',
          'city': 'سلێمانی',
          'service_type': 'clinic',
        },
      ];

      expect(
        NursingServiceTypes.filterNurses(
          nurses,
          selectedServiceType: NursingServiceTypes.homeNursing,
        ).map((e) => e['id']),
        [1],
      );
      expect(
        NursingServiceTypes.filterNurses(
          nurses,
          selectedServiceType: NursingServiceTypes.hospital,
        ).map((e) => e['id']),
        [2],
      );
      expect(
        NursingServiceTypes.filterNurses(
          nurses,
          selectedCity: 'Erbil',
        ).map((e) => e['id']),
        [1],
      );
      // Search by English custom service finds row #1
      expect(
        NursingServiceTypes.filterNurses(
          nurses,
          query: 'cannula',
        ).map((e) => e['id']),
        [1],
      );
    });
  });

  test('all translation locales contain nursing portal type and city keys', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    const keys = [
      'nursing_type_all',
      'nursing_type_home',
      'nursing_type_clinic',
      'nursing_type_hospital',
      'nursing_search_hint',
      'nursing_empty_results',
      'nursing_filter_modal_title',
      'nursing_filter_by_service_type',
      'city_zakho',
      'city_soran',
      'city_koya',
      'city_ranya',
      'city_garmian',
      'city_shaqlawa',
      'city_akre',
    ];

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in keys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing "$key" in $code.json',
        );
      }
    }
  });

  testWidgets('NurseListScreen displays portal service_type chips without shadows', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ckb'),
        supportedLocales: [
          Locale('ckb'),
          Locale('kmr'),
          Locale('ar'),
          Locale('en'),
        ],
        localizationsDelegates: [
          CkbMaterialLocalizations(),
          CkbWidgetLocalizations(),
          CkbCupertinoLocalizations(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: NurseListScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('هەمووی'), findsOneWidget);
    expect(find.text('پەرستاری ماڵەوە'), findsOneWidget);
    expect(find.text('کلینیک'), findsOneWidget);
    expect(find.text('نەخۆشخانە'), findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });

  test('normalizes Kurdish/Arabic Unicode variants, empty city fields, and compound service types', () {
    final mixedNurses = <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'شۆڕش کوید',
        'city': '',
        'city_en': 'Erbil',
        'service_type': 'clinic',
      },
      {
        'id': 2,
        'name': 'پەرستاری کەرکوک',
        'city': 'کەرکوک',
        'service_type': 'ماڵەوە و کلینیک',
      },
      {
        'id': 3,
        'name': 'سەنتەری هەلەبجە',
        'city': 'ھەولێر', // Arabic ھ variant
        'service_type': 'hospital',
      },
    ];

    expect(
      NursingServiceTypes.extractCityKeys(mixedNurses),
      ['all', 'erbil', 'kirkuk'],
    );
    expect(
      NursingServiceTypes.cityDisplayName('all', localeCode: 'ckb'),
      'هەموو شارەکان',
    );
    expect(
      NursingServiceTypes.cityDisplayName('all', localeCode: 'en'),
      'All Cities',
    );
    // Compound 'ماڵەوە و کلینیک' matches both home_nursing & clinic
    expect(
      NursingServiceTypes.filterNurses(
        mixedNurses,
        selectedServiceType: NursingServiceTypes.clinic,
      ).map((e) => e['id']),
      [1, 2],
    );
    expect(
      NursingServiceTypes.filterNurses(
        mixedNurses,
        selectedServiceType: NursingServiceTypes.homeNursing,
      ).map((e) => e['id']),
      [2],
    );
    // Keyboard variants match Erbil & Kirkuk
    expect(
      NursingServiceTypes.filterNurses(
        mixedNurses,
        selectedCity: 'هه‌ولێر', // ZWNJ variant
      ).map((e) => e['id']),
      [1, 3],
    );
    expect(
      NursingServiceTypes.filterNurses(
        mixedNurses,
        query: 'كركوك', // Arabic ك variant
      ).map((e) => e['id']),
      [2],
    );
  });

  testWidgets('NurseListScreen filter modal filters accurately by service type and city without shadows', (
    tester,
  ) async {
    final sampleNurses = <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'شۆڕش کوید',
        'specialty': 'کلینیک',
        'city': 'Erbil',
        'service_type': 'clinic',
        'is_available': true,
        'rating': 4.8,
      },
      {
        'id': 2,
        'name': 'پەرستار سارا',
        'specialty': 'چاودێری گشتی',
        'city': 'Duhok',
        'service_type': 'home_nursing',
        'is_available': true,
        'rating': 4.9,
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ckb'),
        supportedLocales: const [Locale('ckb'), Locale('en')],
        localizationsDelegates: const [
          CkbMaterialLocalizations(),
          CkbWidgetLocalizations(),
          CkbCupertinoLocalizations(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              padding: const EdgeInsets.only(top: 24, bottom: 48),
              viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
            ),
            child: child!,
          );
        },
        home: NurseListScreen(initialNurses: sampleNurses),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('شۆڕش کوید'), findsOneWidget);
    expect(find.text('پەرستار سارا'), findsOneWidget);

    // Open filter modal
    await tester.tap(find.byIcon(Iconsax.setting_4));
    await tester.pumpAndSettle();

    // Verify city "All" label says "هەموو شارەکان" (not "هەمووی")
    expect(find.text('هەموو شارەکان'), findsOneWidget);

    // Select Duhok + clinic inside modal -> yields empty state with reset button
    await tester.tap(find.text('دهۆک').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('کلینیک').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('apply_filter'));
    await tester.pumpAndSettle();

    expect(find.text('شۆڕش کوید'), findsNothing);
    expect(find.text('پەرستار سارا'), findsNothing);
    expect(find.text('nursing_empty_results'), findsOneWidget);
    expect(find.text('reset_filter'), findsAtLeastNWidgets(1));

    // Tap active reset chip -> restores both nurses
    await tester.tap(find.text('reset_filter').first);
    await tester.pumpAndSettle();

    expect(find.text('شۆڕش کوید'), findsOneWidget);
    expect(find.text('پەرستار سارا'), findsOneWidget);

    // Verify list clears Android 48dp navbar + 16dp extra
    final list = tester.widget<ListView>(find.byType(ListView).last);
    final pad = list.padding!.resolve(TextDirection.rtl);
    expect(pad.bottom, greaterThanOrEqualTo(64.0));
  });
}
