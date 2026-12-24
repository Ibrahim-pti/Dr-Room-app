import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/services/app_version_service.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_app_version_screen.dart';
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
  test('all 4 translation files stay in sync with app_update & admin_version keys', () {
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
      'app_update_force_notice',
      'admin_version_title',
      'admin_version_latest_label',
      'admin_version_min_label',
      'admin_version_force_label',
      'admin_version_sync_btn',
      'admin_version_save_btn',
    ]) {
      expect(baseKeys.contains(key), isTrue);
    }
  });

  test('AppVersionService.evaluateResponse respects latest_version and min_required_version', () {
    // Up-to-date build -> no update dialog
    expect(
      AppVersionService.evaluateResponse({
        'latest_version': '1.0.6',
        'min_required_version': '1.0.0',
        'force_update': false,
      }, currentVersion: '1.0.6'),
      isNull,
    );

    // Higher latest_version with force_update=false -> optional update
    final optional = AppVersionService.evaluateResponse({
      'latest_version': '1.0.7',
      'min_required_version': '1.0.0',
      'force_update': false,
      'update_title': 'New Update',
      'update_message': 'Improvements included',
    }, currentVersion: '1.0.6');
    expect(optional, isNotNull);
    expect(optional!.isForceUpdate, isFalse);
    expect(optional.latestVersion, '1.0.7');

    // Below min_required_version forces update even if force_update flag is false
    final minForced = AppVersionService.evaluateResponse({
      'latest_version': '1.0.8',
      'min_required_version': '1.0.7',
      'force_update': false,
      'update_title': 'Required Update',
      'update_message': 'Please upgrade',
    }, currentVersion: '1.0.6');
    expect(minForced, isNotNull);
    expect(minForced!.isForceUpdate, isTrue);
  });

  testWidgets('AppVersionService.showUpdateDialog displays version badge and honors force vs optional dismiss',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: Builder(
            builder: (ctx) => Column(
              children: [
                ElevatedButton(
                  onPressed: () => AppVersionService.showUpdateDialog(
                    ctx,
                    const AppVersionDecision(
                      currentVersion: '1.0.6',
                      latestVersion: '1.0.8',
                      minRequiredVersion: '1.0.7',
                      isForceUpdate: true,
                      title: 'وەشانی نوێ بەردەستە',
                      message: 'ئەپدەیت بکەرەوە',
                      androidUrl: 'https://play.google.com/store/apps/details?id=com.drroom.app',
                      iosUrl: 'https://apps.apple.com/app/id6740123456',
                    ),
                  ),
                  child: const Text('open_forced'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('open_forced'));
    await tester.pumpAndSettle();

    expect(find.text('وەشانی نوێ بەردەستە'), findsOneWidget);
    expect(find.text('v1.0.6  →  v1.0.8'), findsOneWidget);
    expect(find.text('app_update_force_notice'), findsOneWidget);
    expect(find.text('dd_later'), findsNothing);
  });

  testWidgets('AdminAppVersionScreen renders store versions, inputs, and zero BoxShadow',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const AdminAppVersionScreen(
          initialData: {
            'latest_version': '1.0.8',
            'min_required_version': '1.0.6',
            'force_update': true,
            'auto_store_check': true,
            'android_package_name': 'com.drroom.app',
            'ios_app_id': '6740123456',
            'store_detected_android_version': '1.0.8',
            'store_detected_ios_version': '1.0.8',
            'update_title_ckb': 'وەشانی نوێ بەردەستە',
            'update_message_ckb': 'تکایە ئەپەکە نوێبکەرەوە',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('v${AppVersionService.currentAppVersion}'), findsOneWidget);
    expect(find.text('Google Play: v1.0.8'), findsOneWidget);
    expect(find.text('App Store: v1.0.8'), findsOneWidget);
    expect(find.text('admin_version_sync_btn'), findsOneWidget);
    expect(find.text('admin_version_save_btn'), findsOneWidget);

    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final deco = c.decoration;
      if (deco is BoxDecoration) {
        expect(deco.boxShadow == null || deco.boxShadow!.isEmpty, isTrue);
      }
    }
  });
}
