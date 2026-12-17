import 'package:dr_room/core/providers/cart_provider.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/core/widgets/section_hub_components.dart';
import 'package:dr_room/features/lab/lab_hub_screen.dart';
import 'package:dr_room/features/nursing/nursing_hub_screen.dart';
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

Widget _wrapHub(Widget child) {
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

void _verifyBlueHeaderAndLightBlueCards(WidgetTester tester) {
  expect(find.byType(SectionHubHeader), findsOneWidget);
  expect(find.byType(SectionHubFeatureCard), findsNWidgets(5));

  final headerContainer = tester.widget<Container>(
    find.descendant(
      of: find.byType(SectionHubHeader),
      matching: find.byType(Container),
    ).first,
  );
  final headerDec = headerContainer.decoration! as BoxDecoration;
  expect(headerDec.boxShadow ?? const [], isEmpty);
  final grad = headerDec.gradient! as LinearGradient;
  expect(grad.colors, const [Color(0xFF1D4ED8), Color(0xFF2563EB)]);

  final cards = tester.widgetList<SectionHubFeatureCard>(
    find.byType(SectionHubFeatureCard),
  );
  for (final card in cards) {
    final boxes = tester.widgetList<Container>(
      find.descendant(
        of: find.byWidget(card),
        matching: find.byType(Container),
      ),
    );
    bool foundLightBlueCard = false;
    for (final box in boxes) {
      final dec = box.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
        if (dec.color == const Color(0xFFF0F7FF)) {
          foundLightBlueCard = true;
        }
      }
    }
    expect(foundLightBlueCard, isTrue);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  testWidgets(
    'NursingHubScreen renders blue header and light-blue shadowless cards',
    (tester) async {
      await tester.pumpWidget(
        _wrapHub(const NursingHubScreen(initialPriceList: [])),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      _verifyBlueHeaderAndLightBlueCards(tester);
    },
  );

  testWidgets(
    'LabHubScreen renders blue header and light-blue shadowless cards',
    (tester) async {
      await tester.pumpWidget(_wrapHub(const LabHubScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      _verifyBlueHeaderAndLightBlueCards(tester);
    },
  );
}
