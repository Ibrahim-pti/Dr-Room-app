import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_notifications_screen.dart';
import 'package:dr_room/features/admin/widgets/admin_pdf_actions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MapAssetLoader extends AssetLoader {
  const _MapAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => {};
}

Widget _wrapNotifications(Widget child) {
  return EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ar'), Locale('ckb'), Locale('kmr')],
    path: 'assets/translations',
    fallbackLocale: const Locale('ckb'),
    startLocale: const Locale('ckb'),
    assetLoader: const _MapAssetLoader(),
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
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  test('All 4 translation files have identical keys including admin_notifications_*', () {
    const requiredKeys = [
      'admin_notifications_title',
      'admin_notifications_hero_title',
      'admin_notifications_hero_sub',
      'admin_notifications_tab_send',
      'admin_notifications_tab_active',
      'admin_notifications_tab_archive',
      'admin_notifications_type_label',
      'admin_notifications_date_label',
      'admin_notifications_end_date_label',
      'admin_notifications_send_btn',
      'admin_notifications_pdf_title',
      'admin_notifications_pdf_sub',
    ];

    final maps = <String, Map<String, dynamic>>{};
    for (final lang in ['ckb', 'kmr', 'ar', 'en']) {
      maps[lang] = jsonDecode(
        File('assets/translations/$lang.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final k in requiredKeys) {
        expect(maps[lang]![k]?.toString().trim(), isNotEmpty, reason: '$lang missing $k');
      }
    }

    final baseKeys = maps['ckb']!.keys.toSet();
    for (final lang in ['kmr', 'ar', 'en']) {
      expect(maps[lang]!.keys.toSet(), baseKeys, reason: '$lang keys out of sync');
    }
  });

  testWidgets('AdminNotificationsScreen shows date/day picker, active & old archive tabs, weekday filter, PDF export, and zero BoxShadow', (tester) async {
    final sampleNotifications = [
      {
        'id': 10,
        'title': 'Active Monday Alert',
        'title_ckb': 'ئاگادارکردنەوەی دووشەممە',
        'message': 'چالاکە بۆ هەموو بەکارهێنەران',
        'type': 'general',
        'notification_date': '2026-12-21', // Monday
        'created_at': '2026-12-21T10:30:00Z',
        'is_archived': false,
        'is_effectively_archived': false,
      },
      {
        'id': 9,
        'title': 'Wednesday Promo',
        'title_ckb': 'داشکاندنی چوارشەممە',
        'message': 'داشکاندنی تایبەت',
        'type': 'promo',
        'notification_date': '2026-12-02', // Wednesday
        'created_at': '2026-12-02T15:00:00Z',
        'is_archived': false,
        'is_effectively_archived': false,
      },
      {
        'id': 8,
        'title': 'Old Archived Notice',
        'title_ckb': 'ئاگادارکردنەوەی ئەرشیفکراوی کۆن',
        'message': 'پەیامی کۆن',
        'type': 'alert',
        'notification_date': '2025-05-10',
        'end_date': '2025-05-15',
        'created_at': '2025-05-10T09:00:00Z',
        'is_archived': true,
        'is_effectively_archived': true,
      },
    ];

    await tester.pumpWidget(
      _wrapNotifications(
        AdminNotificationsScreen(
          initialNotificationsOverride: sampleNotifications,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // PDF button present
    expect(find.byType(AdminPdfActions), findsOneWidget);

    // Date & Day selector label visible on Send tab
    expect(find.text('admin_notifications_date_label'), findsOneWidget);
    expect(find.text('admin_notifications_end_date_label'), findsOneWidget);

    // Zero BoxShadow on compose tab
    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final dec = c.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
      }
    }

    // Switch to Active tab (2 active notifications)
    await tester.tap(find.text('admin_notifications_tab_active (2)'));
    await tester.pumpAndSettle();

    expect(find.text('ئاگادارکردنەوەی دووشەممە'), findsOneWidget);
    expect(find.text('داشکاندنی چوارشەممە'), findsOneWidget);
    expect(find.text('ئاگادارکردنەوەی ئەرشیفکراوی کۆن'), findsNothing);

    // Switch to Old Archive tab (1 archived notification)
    await tester.tap(find.text('admin_notifications_tab_archive (1)'));
    await tester.pumpAndSettle();

    expect(find.text('ئاگادارکردنەوەی ئەرشیفکراوی کۆن'), findsOneWidget);
    expect(find.text('ئاگادارکردنەوەی دووشەممە'), findsNothing);

    // Filter by Wednesday in archive -> empty state; clear filter -> shows archived again
    final wednesdayChip = find.text('چوارشەممە');
    await tester.ensureVisible(wednesdayChip);
    await tester.tap(wednesdayChip);
    await tester.pumpAndSettle();

    expect(find.text('ئاگادارکردنەوەی ئەرشیفکراوی کۆن'), findsNothing);
    expect(find.text('admin_notifications_empty_archive'), findsOneWidget);

    // Verify zero BoxShadow on archive tab too
    for (final c in tester.widgetList<Container>(find.byType(Container))) {
      final dec = c.decoration;
      if (dec is BoxDecoration) {
        expect(dec.boxShadow ?? const [], isEmpty);
      }
    }
  });
}
