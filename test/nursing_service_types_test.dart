import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/nursing/nurse_list_screen.dart';
import 'package:dr_room/features/nursing/nursing_service_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
