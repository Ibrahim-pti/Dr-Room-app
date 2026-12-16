import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_labs_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

List<dynamic> _sampleLabs() {
  return [
    {
      'id': 11,
      'name': 'کاژین احمد',
      'name_en': 'Kazhin Ahmad',
      'name_ar': 'كازين أحمد',
      'phone': '07501112222',
      'email': 'kazhin@lab.test',
      'status': 'approved',
      'created_at': '2026-12-01T10:00:00Z',
      'lab': {
        'id': 5,
        'lab_type': 'تاقیگەی پزیشکی',
        'city': 'Erbil',
        'location': 'هەولێر',
        'opening_hours': '08:00 AM - 10:00 PM',
        'about_us': 'تاقیگەی پزیشکی پێشکەوتوو بۆ هەموو پشکنینەکان',
        'license_number': 'LIC-4091',
        'home_sample_collection': true,
        'equipment_level': 'Roche Cobas',
        'available_days': ['شەممە', 'یەکشەممە'],
        'discount': 10,
        'rating': 4.9,
        'total_reviews': 14,
        'latitude': '36.1911',
        'longitude': '44.0091',
        'tests': [
          {'id': 1, 'name': 'CBC Blood Test', 'price': 10000, 'discount': 10},
        ],
        'packages': [
          {
            'id': 2,
            'name': 'پاکێجی تەندروستی گشتی',
            'description': '١٠ پشکنینی سەرەکی',
            'price': 45000,
          },
        ],
      },
    },
  ];
}

void main() {
  group('AdminLabsScreen complete profile details', () {
    testWidgets(
      'displays opening_hours, about_us, home_sample_collection, email, tests, packages without shadows',
      (tester) async {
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
            home: AdminLabsScreen(initialLabs: _sampleLabs()),
          ),
        );

        await tester.pumpAndSettle();

        // Switch to Approved tab (index 1)
        await tester.tap(find.byType(Tab).last);
        await tester.pumpAndSettle();

        expect(find.text('کاژین احمد'), findsOneWidget);

        // Open Lab Details modal
        await tester.tap(find.text('admin_lab_view_profile'));
        await tester.pumpAndSettle();

        final sheet = find.byType(BottomSheet);
        expect(sheet, findsOneWidget);

        expect(
          find.descendant(
            of: sheet,
            matching: find.text('08:00 AM - 10:00 PM'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('تاقیگەی پزیشکی پێشکەوتوو بۆ هەموو پشکنینەکان'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('LIC-4091')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('kazhin@lab.test')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('Roche Cobas')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text('CBC Blood Test')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('پاکێجی تەندروستی گشتی'),
          ),
          findsOneWidget,
        );
        // Localized city "Erbil" should display cleanly without duplicating "Erbil - هەولێر"
        expect(find.text('Erbil - هەولێر'), findsNothing);
        expect(
          find.descendant(of: sheet, matching: find.text('هەولێر')),
          findsOneWidget,
        );

        // Verify modal bottom bar respects Android system navigation clearance (48dp + 14)
        final modalContainers = tester.widgetList<Container>(
          find.descendant(of: sheet, matching: find.byType(Container)),
        );
        expect(
          modalContainers.any(
            (c) => (c.padding?.resolve(TextDirection.rtl).bottom ?? 0) >= 62.0,
          ),
          isTrue,
        );

        // Verify zero BoxShadow across list and modal
        for (final c in tester.widgetList<Container>(find.byType(Container))) {
          final dec = c.decoration;
          if (dec is BoxDecoration) {
            expect(dec.boxShadow, anyOf(isNull, isEmpty));
          }
        }
      },
    );

    test('all 4 translation files contain aligned admin_labs keys', () {
      const keys = [
        'admin_labs_title',
        'admin_labs_subtitle',
        'admin_labs_search_hint',
        'admin_labs_tab_pending',
        'admin_labs_tab_approved',
        'admin_labs_empty_pending',
        'admin_labs_empty_approved',
        'admin_lab_details_title',
        'admin_lab_default_type',
        'admin_lab_view_profile',
        'admin_lab_contact_section',
        'admin_lab_license_services_section',
        'admin_lab_phone',
        'admin_lab_email',
        'admin_lab_city_address',
        'admin_lab_coordinates',
        'admin_lab_registered_at',
        'admin_lab_license_number',
        'admin_lab_opening_hours',
        'admin_lab_available_days',
        'admin_lab_home_sample',
        'admin_lab_equipment',
        'admin_lab_discount',
        'admin_lab_youtube',
        'admin_lab_rating',
        'admin_lab_rating_value',
        'admin_lab_about',
        'admin_lab_tests_section',
        'admin_lab_packages_section',
        'admin_lab_not_registered',
        'admin_lab_not_specified',
        'admin_lab_available_yes',
        'admin_lab_available_no',
        'admin_lab_status_approved',
        'admin_lab_status_pending',
        'admin_lab_status_rejected',
        'admin_lab_approve',
        'admin_lab_reject',
        'admin_lab_delete',
      ];

      final locales = ['ckb', 'kmr', 'ar', 'en'];
      final placeholderRegex = RegExp(r'\{\}');
      final ckb = jsonDecode(File('assets/translations/ckb.json').readAsStringSync())
          as Map<String, dynamic>;

      for (final loc in locales) {
        final map = jsonDecode(File('assets/translations/$loc.json').readAsStringSync())
            as Map<String, dynamic>;
        for (final k in keys) {
          final v = map[k] as String?;
          expect(v, isNotNull, reason: 'Missing $k in $loc');
          expect(v!.trim(), isNotEmpty, reason: 'Empty $k in $loc');
          expect(
            placeholderRegex.allMatches(v).length,
            placeholderRegex.allMatches(ckb[k] as String).length,
            reason: 'Placeholder mismatch for $k in $loc',
          );
        }
      }
    });
  });
}
