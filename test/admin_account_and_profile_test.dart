import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_account_screen.dart';
import 'package:dr_room/features/settings/personal_information_screen.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileAssetLoader extends AssetLoader {
  const _FileAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    return jsonDecode(
      File('$path/${locale.languageCode}.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  }
}

Widget _wrapApp(Widget child) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _FileAssetLoader(),
    saveLocale: false,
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
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'tok',
      'user_name': 'Yahya Admin',
      'user_phone': '07506148003',
    });
    await EasyLocalization.ensureInitialized();
  });

  test('All 4 translation files stay in exact parity with admin_account_* keys', () {
    const required = [
      'admin_account_title',
      'admin_account_subtitle',
      'admin_account_password_section',
      'admin_account_current_password',
      'admin_account_new_password',
      'admin_account_confirm_password',
      'admin_account_updated_ok',
    ];
    final maps = <String, Map<String, dynamic>>{};
    for (final lang in ['ckb', 'kmr', 'ar', 'en']) {
      maps[lang] = jsonDecode(
        File('assets/translations/$lang.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final k in required) {
        expect(maps[lang]![k]?.toString().trim(), isNotEmpty, reason: '$lang missing $k');
      }
    }
    final base = maps['ckb']!.keys.toSet();
    for (final lang in ['kmr', 'ar', 'en']) {
      expect(maps[lang]!.keys.toSet(), base);
    }
  });

  testWidgets('AdminAccountScreen renders Yahya Admin account details and password fields with zero BoxShadow', (tester) async {
    await tester.pumpWidget(
      _wrapApp(
        const AdminAccountScreen(
          initialAccountOverride: {
            'name': 'Yahya Admin',
            'phone': '07506148003',
            'email': 'admin@drroom.com',
            'role_label': 'ئەدمین',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('هەژمار و وشەی تێپەڕ'), findsOneWidget);
    expect(find.text('Yahya Admin'), findsAtLeastNWidgets(1));
    expect(find.text('07506148003'), findsAtLeastNWidgets(1));
    expect(find.text('گۆڕینی وشەی تێپەڕ (ئارەزوومەندانە)'), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final dec = c.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
      }
    }
  });

  testWidgets('PersonalInformationScreen exposes editable phone field and password change section', (tester) async {
    await tester.pumpWidget(_wrapApp(const PersonalInformationScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Yahya Admin'), findsOneWidget);
    expect(find.text('07506148003'), findsOneWidget);
    final passSection = find.text('گۆڕینی وشەی تێپەڕ (ئارەزوومەندانە)');
    expect(passSection, findsOneWidget);

    await tester.ensureVisible(passSection);
    await tester.tap(passSection);
    await tester.pumpAndSettle();

    expect(find.text('وشەی تێپەڕی ئێستا'), findsOneWidget);
    expect(find.text('وشەی تێپەڕی نوێ'), findsOneWidget);
  });
}
