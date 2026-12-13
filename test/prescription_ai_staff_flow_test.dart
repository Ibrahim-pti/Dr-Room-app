import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/providers/cart_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/lab/prescription_ai_summary_screen.dart';
import 'package:dr_room/features/lab/prescription_select_staff_screen.dart';
import 'package:dr_room/features/lab/upload_prescription_screen.dart';
import 'package:dr_room/features/nursing/nursing_service_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const List<int> _k1x1PngBytes = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
];

List<Map<String, dynamic>> _sampleNurses() => [
      {
        'id': '1',
        'nurse_id': '11',
        'name': 'Sara Ali',
        'name_en': 'Sara Ali',
        'specialty': 'Home Nurse',
        'city': 'Erbil',
        'service_type': 'home_nursing',
        'visit_fee': 15000.0,
        'rating': 4.9,
      },
      {
        'id': '2',
        'nurse_id': '22',
        'name': 'Hana Clinic',
        'name_en': 'Hana Clinic',
        'specialty': 'Clinic Care',
        'city': 'Duhok',
        'service_type': 'clinic',
        'visit_fee': 20000.0,
        'rating': 4.8,
      },
    ];

Widget _wrapWithApp(Widget child, {CartProvider? cart}) {
  return ChangeNotifierProvider<CartProvider>(
    create: (_) => cart ?? CartProvider(),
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
      home: child,
    ),
  );
}

void _expectNoBoxShadows(WidgetTester tester) {
  for (final c in tester.widgetList<Container>(find.byType(Container))) {
    final deco = c.decoration;
    if (deco is BoxDecoration) {
      expect(
        deco.boxShadow == null || deco.boxShadow!.isEmpty,
        isTrue,
        reason: 'Unexpected BoxShadow found in Container',
      );
    }
  }
}

void main() {
  late Directory tempDir;
  late File tempPrescriptionFile;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('rx_flow_test_');
    tempPrescriptionFile = File('${tempDir.path}/rx.png')
      ..writeAsBytesSync(_k1x1PngBytes);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('all 4 translation files share parity and define prescription step keys', () {
    const requiredKeys = [
      'rx_step_review_services',
      'rx_step_choose_staff',
      'rx_next_select_staff',
      'rx_next_select_lab',
      'rx_select_staff_page_subtitle',
      'rx_confirm_and_go_cart',
      'rx_selected_staff_label',
      'rx_selected_lab_label',
      'rx_no_staff_selected_hint',
      'rx_no_lab_selected_hint',
      'rx_lab_tests_extracted_title',
      'rx_lab_price_determined_note',
      'rx_reanalyze_ai',
      'rx_add_general_home_nursing_btn',
      'rx_home_nursing_general_title',
      'rx_default_service_cost_sub',
      'rx_select_lab_min_one',
      'rx_ai_read_failed',
      'rx_ai_analyze_error',
      'rx_medical_lab_default',
      'rx_nurse_default_service_title',
      'rx_lab_default_test_title',
      'rx_self_med_default_title',
    ];

    final loaded = <String, Map<String, dynamic>>{};
    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      loaded[code] = map;
      for (final key in requiredKeys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing or empty "$key" in $code.json',
        );
      }
    }

    final baseKeys = loaded['ckb']!.keys.toSet();
    for (final code in ['kmr', 'ar', 'en']) {
      expect(loaded[code]!.keys.toSet(), equals(baseKeys));
    }
  });

  testWidgets(
    'AI summary opens Select Staff step instead of jumping to payment and forbids broadcast or auto-select',
    (tester) async {
      final cart = CartProvider();
      final nurses = _sampleNurses();

      await tester.pumpWidget(
        _wrapWithApp(
          cart: cart,
          PrescriptionAiSummaryScreen(
            prescriptionImage: tempPrescriptionFile,
            serviceType: 'nursing',
            availableProviders: nurses,
            // Even if callers pass an initial provider, step 2 must NOT auto-pick.
            initialSelectedProvider: nurses.first,
            aiAnalyzeOverride: (img, lang) async => {
              'patient_summary': 'Clinical summary',
              'nurse_services': [
                {
                  'id': 'inj_1',
                  'title': 'IM Injection',
                  'title_en': 'IM Injection',
                  'title_ar': 'حقن',
                  'title_kmr': 'لێدانا دەرزیێ',
                  'subtitle': 'Service Cost: 5,000 IQD',
                  'cost': 5000.0,
                  'icon_type': 'injection',
                },
              ],
              'self_medications': [
                {
                  'title': 'Paracetamol 500mg',
                  'subtitle': '1 tablet twice daily',
                  'icon_type': 'tablet',
                },
              ],
            },
            uploadPrescriptionOverride: (img) async => (
              url: 'https://cdn.example/prescriptions/rx.png',
              path: 'prescriptions/rx.png',
            ),
            cartScreenBuilder: (_) => const Scaffold(
              body: Center(child: Text('MOCK_CART_SCREEN')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Step 1: AI Summary shows extracted services & Step 1 badge, never auto-adds to cart.
      expect(find.text('rx_step_review_services'), findsOneWidget);
      expect(find.text('IM Injection'), findsOneWidget);
      expect(find.text('Paracetamol 500mg'), findsOneWidget);
      expect(find.text('rx_next_select_staff'), findsOneWidget);
      expect(find.text('Sara Ali'), findsNothing);
      expect(find.text('MOCK_CART_SCREEN'), findsNothing);
      expect(cart.items, isEmpty);
      _expectNoBoxShadows(tester);

      // Tapping CTA must go to PrescriptionSelectStaffScreen (never Cart/Checkout).
      await tester.tap(find.text('rx_next_select_staff'));
      await tester.pumpAndSettle();

      expect(find.byType(PrescriptionSelectStaffScreen), findsOneWidget);
      expect(find.text('MOCK_CART_SCREEN'), findsNothing);
      expect(cart.items, isEmpty);

      // Dedicated Select Staff screen must NEVER auto-select first nurse and NEVER allow broadcast.
      expect(find.text('rx_step_choose_staff'), findsOneWidget);
      expect(find.text('rx_no_staff_selected_hint'), findsOneWidget);
      expect(find.text('nurse_broadcast_title'), findsNothing);
      expect(find.text('Sara Ali'), findsOneWidget);
      expect(find.text('Hana Clinic'), findsOneWidget);
      _expectNoBoxShadows(tester);

      // Tapping Add to Cart without choosing staff blocks navigation and prompts user.
      await tester.tap(find.text('rx_confirm_and_go_cart'));
      await tester.pumpAndSettle();
      expect(find.text('rx_please_select_nurse'), findsOneWidget);
      expect(find.text('MOCK_CART_SCREEN'), findsNothing);
      expect(cart.items, isEmpty);

      // Filter by Clinic chip narrows down to Hana Clinic only.
      await tester.tap(
        find
            .text(
              NursingServiceTypes.label(
                NursingServiceTypes.clinic,
                localeCode: 'ckb',
              ),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Hana Clinic'), findsOneWidget);
      expect(find.text('Sara Ali'), findsNothing);

      // Select Hana Clinic and proceed -> navigates to Cart (not straight to payment).
      await tester.tap(find.text('Hana Clinic'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Hana Clinic'),
        findsWidgets,
      );

      await tester.tap(find.text('rx_confirm_and_go_cart'));
      await tester.pumpAndSettle();

      expect(find.text('MOCK_CART_SCREEN'), findsOneWidget);
      expect(cart.items, hasLength(1));
      final added = cart.items.first;
      expect(added.extraData?['staff_id'], '2');
      expect(added.extraData?['nurse_id'], '22');
      expect(added.extraData?['nurse_name'], 'Hana Clinic');
      expect(added.extraData?['staff_name'], 'Hana Clinic');
      expect(
        added.extraData?['prescription_url'],
        'https://cdn.example/prescriptions/rx.png',
      );
      expect(added.extraData?['nurse_broadcast'], isNull);
    },
  );

  testWidgets(
    'UploadPrescriptionScreen nursing staff tab requires picking specific staff and goes to Cart instead of CheckoutDetails',
    (tester) async {
      final cart = CartProvider();

      await tester.pumpWidget(
        _wrapWithApp(
          cart: cart,
          UploadPrescriptionScreen(
            serviceType: 'nursing',
            availableProvidersOverride: _sampleNurses(),
            initialImageOverride: tempPrescriptionFile,
            uploadPrescriptionOverride: (img) async => (
              url: 'https://cdn.example/prescriptions/direct.png',
              path: 'prescriptions/direct.png',
            ),
            cartScreenBuilder: (_) => const Scaffold(
              body: Center(child: Text('MOCK_CART_SCREEN')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tab 1 ("Dr. Room Staff")
      await tester.tap(find.text('tab_select_staff'));
      await tester.pumpAndSettle();

      // Must show staff list & never broadcast box
      expect(find.text('nurse_broadcast_title'), findsNothing);
      expect(find.text('select_nurse_step'), findsOneWidget);
      expect(find.text('Sara Ali'), findsOneWidget);
      expect(find.text('Hana Clinic'), findsOneWidget);
      _expectNoBoxShadows(tester);

      // Confirm without selecting nurse is blocked
      await tester.tap(find.text('rx_confirm_and_go_cart'));
      await tester.pumpAndSettle();
      expect(find.text('please_select_nurse_first'), findsOneWidget);
      expect(cart.items, isEmpty);
      expect(find.text('MOCK_CART_SCREEN'), findsNothing);

      // Pick Sara Ali -> proceeds to Cart with her IDs and zero nurse_broadcast
      await tester.ensureVisible(find.text('Sara Ali'));
      await tester.tap(find.text('Sara Ali'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('rx_confirm_and_go_cart'));
      await tester.pumpAndSettle();

      expect(find.text('MOCK_CART_SCREEN'), findsOneWidget);
      expect(cart.items, hasLength(1));
      expect(cart.items.first.extraData?['nurse_id'], '11');
      expect(cart.items.first.extraData?['staff_id'], '1');
      expect(cart.items.first.extraData?['nurse_broadcast'], isNull);
    },
  );
}
