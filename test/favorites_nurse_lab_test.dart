import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/providers/cart_provider.dart';
import 'package:dr_room/core/providers/favorite_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/doctors/favorite_doctors_screen.dart';
import 'package:dr_room/features/lab/lab_details_screen.dart';
import 'package:dr_room/features/nursing/nurse_details_screen.dart';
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

Widget _wrapWithProviders(
  Widget child, {
  required FavoriteProvider favoriteProvider,
}) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _MapAssetLoader(),
    saveLocale: false,
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider<FavoriteProvider>.value(value: favoriteProvider),
        ChangeNotifierProvider(create: (_) => CartProvider()),
      ],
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('All 4 translation files updated favorites copy for nurses & labs with parity', () {
    const requiredKeys = [
      'favorite_doctors',
      'no_favorites',
      'add_favorites_subtitle',
      'no_favorites_yet',
      'favorite_doctors_desc',
      'favorites_filter_all',
      'favorites_filter_nurses',
      'favorites_filter_labs',
      'favorites_badge_nurse',
      'favorites_badge_lab',
    ];

    final allMaps = <String, Map<String, dynamic>>{};
    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final map = jsonDecode(File('assets/translations/$code.json').readAsStringSync())
          as Map<String, dynamic>;
      allMaps[code] = map;
      for (final key in requiredKeys) {
        expect((map[key] ?? '').toString().trim(), isNotEmpty, reason: '$key missing in $code');
      }
    }

    expect(allMaps['ckb']!['favorite_doctors_desc'].toString(), contains('پەرستار'));
    expect(allMaps['ckb']!['favorite_doctors_desc'].toString(), contains('تاقیگ'));
    expect(allMaps['ckb']!['favorite_doctors_desc'].toString(), isNot(contains('پزیشک')));
    expect(allMaps['en']!['favorite_doctors_desc'].toString().toLowerCase(), contains('nurses'));
    expect(allMaps['en']!['favorite_doctors_desc'].toString().toLowerCase(), contains('labs'));
    expect(allMaps['en']!['favorite_doctors_desc'].toString().toLowerCase(), isNot(contains('doctors')));

    final baseKeys = allMaps['ckb']!.keys.toSet();
    for (final code in ['kmr', 'ar', 'en']) {
      expect(allMaps[code]!.keys.toSet(), baseKeys, reason: 'Key parity mismatch for $code');
    }
  });

  test('FavoriteProvider separates nurse/lab IDs, persists to SharedPreferences, and clears cleanly', () async {
    final provider = FavoriteProvider(loadFromStorage: false);

    provider.toggleFavorite({'id': 1, 'name': 'Sara Nurse', 'service_type': 'home_nursing'}, type: 'nurse');
    provider.toggleFavorite({'id': 1, 'name': 'Pro Lab', 'city': 'Erbil'}, type: 'lab');

    expect(provider.isFavorite(1, type: 'nurse'), isTrue);
    expect(provider.isFavorite(1, type: 'lab'), isTrue);
    expect(provider.favoriteNurses.length, 1);
    expect(provider.favoriteLabs.length, 1);
    expect(provider.favoriteNursesAndLabs.length, 2);

    // Wait a tick for async SharedPreferences save
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final restored = FavoriteProvider(loadFromStorage: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(restored.isFavorite(1, type: 'nurse'), isTrue);
    expect(restored.isFavorite(1, type: 'lab'), isTrue);

    provider.clear();
    expect(provider.favoriteNursesAndLabs, isEmpty);
  });

  testWidgets(
    'FavoriteDoctorsScreen shows nurses & labs, filters accurately, has zero BoxShadow, and navigates cleanly',
    (tester) async {
      final fav = FavoriteProvider(loadFromStorage: false);

      await tester.pumpWidget(
        _wrapWithProviders(const FavoriteDoctorsScreen(), favoriteProvider: fav),
      );
      await tester.pumpAndSettle();

      // Empty state uses updated nurses & labs description key
      expect(find.text('no_favorites_yet'), findsOneWidget);
      expect(find.text('favorite_doctors_desc'), findsOneWidget);

      fav.toggleFavorite(
        {
          'id': 10,
          'name': 'پەرستار کاروان',
          'specialty': 'چاودێری ماڵەوە',
          'service_type': 'home_nursing',
        },
        type: 'nurse',
      );
      fav.toggleFavorite(
        {
          'id': 20,
          'name': 'تاقیگەی پرۆفیشنال',
          'city': 'Erbil',
        },
        type: 'lab',
      );
      await tester.pumpAndSettle();

      expect(find.text('پەرستار کاروان'), findsOneWidget);
      expect(find.text('تاقیگەی پرۆفیشنال'), findsOneWidget);

      // Filter by nurses only
      await tester.ensureVisible(find.text('favorites_filter_nurses (1)'));
      await tester.tap(find.text('favorites_filter_nurses (1)'));
      await tester.pumpAndSettle();
      expect(find.text('پەرستار کاروان'), findsOneWidget);
      expect(find.text('تاقیگەی پرۆفیشنال'), findsNothing);

      // Filter by labs only
      await tester.ensureVisible(find.text('favorites_filter_labs (1)'));
      await tester.tap(find.text('favorites_filter_labs (1)'));
      await tester.pumpAndSettle();
      expect(find.text('پەرستار کاروان'), findsNothing);
      expect(find.text('تاقیگەی پرۆفیشنال'), findsOneWidget);

      // Verify zero BoxShadow on screen
      final boxes = tester.widgetList<Container>(find.byType(Container));
      for (final b in boxes) {
        final dec = b.decoration;
        if (dec is BoxDecoration) {
          expect(dec.boxShadow ?? const [], isEmpty);
        }
      }

      // Tap lab card navigates to LabDetailsScreen
      await tester.tap(find.text('تاقیگەی پرۆفیشنال'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(LabDetailsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'NurseDetailsScreen heart button toggles persistent FavoriteProvider state',
    (tester) async {
      final fav = FavoriteProvider(loadFromStorage: false);
      final nurse = {
        'id': 77,
        'name': 'پەرستار هێڤی',
        'specialty': 'چاودێری گشتی',
        'service_type': 'home_nursing',
        'city': 'Erbil',
      };

      await tester.pumpWidget(
        _wrapWithProviders(NurseDetailsScreen(nurse: nurse), favoriteProvider: fav),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(fav.isFavorite(77, type: 'nurse'), isFalse);

      await tester.tap(find.byIcon(Icons.favorite_rounded).evaluate().isNotEmpty
          ? find.byIcon(Icons.favorite_rounded)
          : find.byWidgetPredicate((w) => w is Icon && w.size == 19));
      await tester.pump();

      expect(fav.isFavorite(77, type: 'nurse'), isTrue);
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    },
  );
}
