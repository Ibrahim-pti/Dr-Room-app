import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/providers/cart_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/nursing/nursing_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('all translation locales contain nursing_default_place key', () {
    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(
        (map['nursing_default_place'] ?? '').toString().trim(),
        isNotEmpty,
        reason: 'Missing nursing_default_place in $code.json',
      );
    }
  });

  testWidgets(
    'NursingHubScreen price modal renders dashboard place instead of duration without shadows',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      final sampleServices = [
        {
          'id': 'svc_1',
          'name': 'لێدانی دەرزی',
          'name_kmr': 'لێدانا دەرزیێ',
          'name_en': 'Injection',
          'name_ar': 'حقن',
          'price': 15000.0,
          'place': 'پەرستاری سەربەخۆ',
          'place_kmr': 'پەرستارێ سەربەخۆ',
          'place_en': 'Independent Nurse',
          'place_ar': 'ممرض مستقل',
          'icon': Iconsax.health,
        },
        {
          'id': 'svc_2',
          'name': 'دانانی کانیۆلا',
          'name_kmr': 'دانانا کانیۆلا',
          'name_en': 'Cannula',
          'name_ar': 'كانيولا',
          'price': 20000.0,
          'place': 'کلینیکی ڕۆژ',
          'place_kmr': 'کلینیکا ڕۆژ',
          'place_en': 'Roj Clinic',
          'place_ar': 'عيادة روج',
          'icon': Iconsax.activity,
        },
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MaterialApp(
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
            home: NursingHubScreen(initialPriceList: sampleServices),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the Price List modal
      final priceCardFinder = find.text('nursing_item_4');
      await tester.ensureVisible(priceCardFinder);
      await tester.tap(priceCardFinder);
      await tester.pumpAndSettle();

      // Displays dashboard-configured places instead of duration
      expect(find.text('لێدانی دەرزی'), findsOneWidget);
      expect(find.text('پەرستاری سەربەخۆ'), findsOneWidget);
      expect(find.text('کلینیکی ڕۆژ'), findsOneWidget);
      expect(find.textContaining('nursing_duration'), findsNothing);
      expect(find.textContaining('ماوە'), findsNothing);

      // Crisp search icon + search filtering by place works
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'سەربەخۆ');
      await tester.pumpAndSettle();
      expect(find.text('لێدانی دەرزی'), findsOneWidget);
      expect(find.text('دانانی کانیۆلا'), findsNothing);

      // Zero BoxShadows across Containers
      for (final c in tester.widgetList<Container>(find.byType(Container))) {
        final deco = c.decoration;
        if (deco is BoxDecoration) {
          expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
        }
      }
    },
  );

  testWidgets(
    'NursingHubScreen localizes service name and place in Badini (kmr)',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      final sampleServices = [
        {
          'id': 'svc_1',
          'name': 'لێدانی دەرزی',
          'name_kmr': 'لێدانا دەرزیێ',
          'name_en': 'Injection',
          'name_ar': 'حقن',
          'price': 15000.0,
          'place': 'پەرستاری سەربەخۆ',
          'place_kmr': 'پەرستارێ سەربەخۆ',
          'place_en': 'Independent Nurse',
          'place_ar': 'ممرض مستقل',
          'icon': Iconsax.health,
        },
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MaterialApp(
            locale: const Locale('kmr'),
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
            home: NursingHubScreen(initialPriceList: sampleServices),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('nursing_item_4'));
      await tester.tap(find.text('nursing_item_4'));
      await tester.pumpAndSettle();

      expect(find.text('لێدانا دەرزیێ'), findsOneWidget);
      expect(find.text('پەرستارێ سەربەخۆ'), findsOneWidget);
    },
  );
}
