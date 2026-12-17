import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/providers/cart_provider.dart';
import 'package:dr_room/core/providers/order_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/lab/upload_prescription_screen.dart';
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

Widget _wrap(Widget child) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _MapAssetLoader(),
    saveLocale: false,
    child: MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => CartProvider())],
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

  test('All 4 translation files contain required nursing staff reply keys', () {
    const requiredKeys = [
      'nursing_team_reply_note_title',
      'nursing_team_reply_note_desc',
      'nursing_staff_reply_section_title',
      'nursing_staff_reply_empty',
      'nursing_staff_reply_awaiting',
      'nursing_staff_reply_send',
      'nursing_staff_reply_hint',
      'nursing_staff_reply_sent_ok',
      'nursing_staff_reply_button',
      'nursing_staff_reply_order_ref',
      'nursing_staff_reply_refresh',
    ];

    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final raw = File('assets/translations/$code.json').readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      for (final key in requiredKeys) {
        expect(
          decoded[key],
          isA<String>(),
          reason: 'Missing $key in assets/translations/$code.json',
        );
        expect(
          (decoded[key] as String).trim(),
          isNotEmpty,
          reason: 'Empty $key in assets/translations/$code.json',
        );
      }
      if (code == 'ckb') {
        expect(
          decoded['nursing_team_reply_note_desc'],
          'پاشان وەڵام ئەدرێتەوە لەلایەن ستافی دکتۆر رووم',
        );
        expect(
          decoded['nursing_staff_reply_section_title'],
          'وەڵامی ستافی دکتۆر رووم',
        );
      }
    }
  });

  test('OrderModel parses staff_reply and multi-locale author names', () {
    final order = OrderModel.fromJson({
      'id': 42,
      'service_type': 'nursing',
      'status': 'processing',
      'total_price': 15000,
      'created_at': '2026-12-16T10:00:00Z',
      'staff_reply': 'پەرستار بە ١٥ خولەک دەگاتە لات',
      'staff_reply_at': '2026-12-16T10:15:00Z',
      'staff_reply_at_display': '2026-12-16 01:15 PM',
      'staff_reply_by_name': 'Sarwar Nurse',
      'staff_reply_by_name_ckb': 'پەرستار سەروەر',
      'staff_reply_by_name_kmr': 'پەرستار سەروەر',
      'staff_reply_by_name_ar': 'الممرض سرور',
      'staff_reply_by_name_en': 'Nurse Sarwar',
    });

    expect(order.staffReply, 'پەرستار بە ١٥ خولەک دەگاتە لات');
    expect(order.staffReplyAtDisplay, '2026-12-16 01:15 PM');
    expect(order.staffReplyByNameCkb, 'پەرستار سەروەر');
    expect(order.staffReplyByNameEn, 'Nurse Sarwar');
  });

  testWidgets(
    'UploadPrescriptionScreen nursing mode displays follow-up note and Dr. Room staff reply list without BoxShadow',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          UploadPrescriptionScreen(
            serviceType: 'nursing',
            availableProvidersOverride: const [
              {
                'id': 1,
                'name': 'Sara Ali',
                'specialty': 'Home Nurse',
                'city': 'Erbil',
                'service_type': 'home_nursing',
              },
            ],
            staffRepliesOverride: () async => [
              {
                'order_id': 88,
                'staff_reply': 'تکایە ئاوی زۆر بخۆرەوە و پشووبدە.',
                'has_reply': true,
                'staff_reply_at_display': '2026-12-16 02:30 PM',
                'status_label': 'لە قۆناغی جێبەجێکردندایە',
                'nurse_name': 'Sarwar Nurse',
                'nurse_name_ckb': 'پەرستار سەروەر',
              },
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('nursing_team_reply_note_title'), findsOneWidget);
      expect(find.text('nursing_team_reply_note_desc'), findsOneWidget);
      expect(find.text('nursing_staff_reply_section_title'), findsOneWidget);
      expect(find.text('تکایە ئاوی زۆر بخۆرەوە و پشووبدە.'), findsOneWidget);
      expect(find.text('پەرستار سەروەر'), findsOneWidget);

      // Verify none of the reply section Containers introduce BoxShadow
      final boxes = tester.widgetList<Container>(find.byType(Container));
      for (final b in boxes) {
        final dec = b.decoration;
        if (dec is BoxDecoration) {
          expect(dec.boxShadow ?? const [], isEmpty);
        }
      }
    },
  );

  testWidgets(
    'UploadPrescriptionScreen nursing mode displays empty state when no staff replies exist',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          UploadPrescriptionScreen(
            serviceType: 'nursing',
            availableProvidersOverride: const [],
            staffRepliesOverride: () async => const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('nursing_staff_reply_section_title'), findsOneWidget);
      expect(find.text('nursing_staff_reply_empty'), findsOneWidget);
    },
  );
}
