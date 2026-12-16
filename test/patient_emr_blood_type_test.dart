import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/records/patient_emr_screen.dart';
import 'package:dr_room/features/setup/health_profile_screen.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalFileAssetLoader extends AssetLoader {
  const _LocalFileAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final file = File('$path/${locale.languageCode}.json');
    if (!file.existsSync()) return {};
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

Widget _wrapRtlApp(Widget child) {
  return EasyLocalization(
    supportedLocales: const [
      Locale('ckb'),
      Locale('kmr'),
      Locale('ar'),
      Locale('en'),
    ],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _LocalFileAssetLoader(),
    child: Builder(
      builder: (context) => MaterialApp(
        locale: context.locale,
        supportedLocales: context.supportedLocales,
        localizationsDelegates: [
          ...context.localizationDelegates,
          const CkbMaterialLocalizations(),
          const CkbWidgetLocalizations(),
          const CkbCupertinoLocalizations(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (ctx, c) {
          final mq = MediaQuery.of(ctx);
          return MediaQuery(
            data: mq.copyWith(
              padding: const EdgeInsets.only(top: 24, bottom: 48),
              viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
            ),
            child: c!,
          );
        },
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Blood group BiDi direction and Android clearance', () {
    testWidgets(
      'PatientEmrScreen dropdown items and selected value force LTR text direction in RTL',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await EasyLocalization.ensureInitialized();

        await tester.pumpWidget(
          _wrapRtlApp(
            const PatientEmrScreen(
              isReadOnly: false,
              initialEmr: {
                'blood_type': 'AB+',
                'height_cm': '175',
                'weight_kg': '70',
                'chronic_diseases': <String>[],
                'allergies': <String>[],
                'current_medications': <String>[],
                'past_surgeries': <String>[],
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Selected blood type Text must have an immediate Directionality.ltr ancestor
        final selectedText = find.text('AB+');
        expect(selectedText, findsOneWidget);
        final selectedDir = tester.widget<Directionality>(
          find.ancestor(of: selectedText, matching: find.byType(Directionality)).first,
        );
        expect(selectedDir.textDirection, TextDirection.ltr);

        // Open the blood type DropdownButtonFormField
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();

        for (final blood in ['A+', 'A-', 'B+', 'B-', 'AB-', 'O+', 'O-']) {
          final finder = find.text(blood);
          expect(finder, findsWidgets);
          final dir = tester.widget<Directionality>(
            find.ancestor(of: finder.last, matching: find.byType(Directionality)).first,
          );
          expect(
            dir.textDirection,
            TextDirection.ltr,
            reason: '$blood must render LTR so +/- never flips in RTL',
          );
        }

        // Verify bottom Save button container clears Android 48dp navigation bar + 14dp extra
        final saveContainers = tester.widgetList<Container>(find.byType(Container));
        expect(
          saveContainers.any(
            (c) => (c.padding?.resolve(TextDirection.rtl).bottom ?? 0) >= 62.0,
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'HealthProfileScreen blood group chips force LTR text direction in RTL',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await EasyLocalization.ensureInitialized();

        await tester.pumpWidget(
          _wrapRtlApp(HealthProfileScreen(onFinished: () {})),
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 500));

        for (final blood in ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']) {
          final finder = find.text(blood);
          expect(finder, findsOneWidget);
          final dir = tester.widget<Directionality>(
            find.ancestor(of: finder, matching: find.byType(Directionality)).first,
          );
          expect(dir.textDirection, TextDirection.ltr);
        }
      },
    );
  });
}
