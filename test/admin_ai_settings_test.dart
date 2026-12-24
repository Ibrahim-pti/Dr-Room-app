import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_ai_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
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
  );
}

void main() {
  test('all 4 translation files stay in sync with admin_ai_* keys', () {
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
      'admin_ai_title',
      'admin_ai_subtitle',
      'admin_ai_key_input_label',
      'admin_ai_model_label',
      'admin_ai_test_btn',
      'admin_ai_save_btn',
      'admin_ai_clear_btn',
      'admin_ai_info_tip',
    ]) {
      expect(baseKeys.contains(key), isTrue);
    }
  });

  testWidgets('AdminAiSettingsScreen renders masked keys, model chips, action buttons, and zero BoxShadow',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const AdminAiSettingsScreen(
          initialData: {
            'has_gemini_key': true,
            'source': 'database',
            'keys_count': 2,
            'masked_keys': ['AIzaS••••••••1234', 'AIzaS••••••••5678'],
            'vision_model': 'gemini-2.5-flash',
            'available_models': [
              'gemini-3.5-flash-lite',
              'gemini-2.5-flash',
              'gemini-flash-latest',
            ],
            'groq_configured': true,
            'mistral_configured': false,
            'env_fallback_available': true,
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AIzaS••••••••1234'), findsOneWidget);
    expect(find.text('AIzaS••••••••5678'), findsOneWidget);
    expect(find.text('gemini-2.5-flash'), findsOneWidget);
    expect(find.text('gemini-3.5-flash-lite'), findsOneWidget);
    expect(find.text('admin_ai_test_btn'), findsOneWidget);
    expect(find.text('admin_ai_save_btn'), findsOneWidget);
    expect(find.text('admin_ai_clear_btn'), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });
}
