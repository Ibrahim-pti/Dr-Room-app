import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_reviews_screen.dart';
import 'package:dr_room/features/pharmacy/models/pharmacy_model.dart';
import 'package:dr_room/features/pharmacy/screens/pharmacy_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return ProviderScope(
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
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  test('all 4 translation files stay in sync with feedback and review filter keys', () {
    final files = ['ckb', 'kmr', 'ar', 'en'];
    final maps = <String, Map<String, dynamic>>{};
    for (final lang in files) {
      final raw = File('assets/translations/$lang.json').readAsStringSync();
      maps[lang] = jsonDecode(raw) as Map<String, dynamic>;
    }
    final baseKeys = maps['ckb']!.keys.toSet();
    for (final lang in files) {
      expect(maps[lang]!.keys.toSet(), equals(baseKeys));
    }
    for (final key in [
      'admin_reviews_type_doctor',
      'admin_reviews_type_pharmacy',
      'feedback_menu_title',
      'feedback_no_active_survey',
      'feedback_sign_in_required',
    ]) {
      expect(baseKeys.contains(key), isTrue);
    }
  });

  testWidgets('AdminReviewsScreen exposes all 4 provider type filter chips (nurse, lab, doctor, pharmacy)',
      (tester) async {
    await tester.pumpWidget(_wrap(const AdminReviewsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('admin_reviews_type_all'), findsAtLeastNWidgets(1));
    expect(find.text('admin_reviews_type_nurse'), findsOneWidget);
    expect(find.text('admin_reviews_type_lab'), findsOneWidget);
    expect(find.text('admin_reviews_type_doctor'), findsOneWidget);
    expect(find.text('admin_reviews_type_pharmacy'), findsOneWidget);
  });

  testWidgets('PharmacyDetailScreen displays real totalReviews=0 instead of fake hardcoded 12',
      (tester) async {
    final pharmacy = Pharmacy(
      id: 99,
      name: 'Shifa Pharmacy',
      rating: 4.5,
      totalReviews: 0,
      isOpen: true,
    );

    await tester.pumpWidget(_wrap(PharmacyDetailScreen(pharmacy: pharmacy)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('هەڵسەنگاندن و فیدباک (12)'), findsNothing);
  });
}
