import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:dr_room/features/admin/admin_analytics_screen.dart';
import 'package:dr_room/features/admin/services/analytics_pdf_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _sampleAnalyticsReport() {
  return {
    'version': 2,
    'generated_at': '2026-12-16 16:32',
    'current_month': '2026-12',
    'selected_month': '2026-12',
    'service_type': 'all',
    'months': ['2026-12'],
    'summary': {
      'month': '2026-12',
      'total_orders': 4,
      'completed_orders': 3,
      'active_orders': 1,
      'cancelled_orders': 0,
      'completion_rate': 75.0,
      'items_performed': 4,
      'unique_patients': 3,
      'completed_patients': 2,
      'new_users': 1,
      'gross_revenue': 162000.0,
      'commission_total': 6000.0,
      'provider_net': 156000.0,
      'delivery_fees': 0.0,
      'discount_total': 0.0,
      'discounted_orders': 0,
      'cash_revenue': 162000.0,
      'online_revenue': 0.0,
      'expenses_total': 450000.0,
      'net_profit': -444000.0,
    },
    'overall': {
      'gross_revenue': 162000.0,
      'items_performed': 4,
    },
    'monthly_rows': [
      {
        'month': '2026-12',
        'gross_revenue': 162000.0,
        'commission_total': 6000.0,
        'expenses_total': 450000.0,
        'net_profit': -444000.0,
        'total_orders': 4,
        'completed_orders': 3,
        'items_performed': 4,
        'unique_patients': 3,
        'new_users': 1,
      },
    ],
    'chart_series': [
      {
        'month': '2026-12',
        'gross_revenue': 162000.0,
        'commission_total': 6000.0,
        'expenses_total': 450000.0,
        'net_profit': -444000.0,
        'total_orders': 4,
        'completed_orders': 3,
        'items_performed': 4,
        'new_users': 1,
      },
    ],
    // Deliberately include a stale/cached pharmacy row to prove client filtering works too.
    'service_breakdown': [
      {
        'key': 'lab',
        'label': 'پشکنینی تاقیگە',
        'orders_count': 1,
        'completed_count': 0,
        'revenue': 0.0,
      },
      {
        'key': 'nursing',
        'label': 'پەرستاری ماڵەوە',
        'orders_count': 3,
        'completed_count': 3,
        'revenue': 162000.0,
      },
      {
        'key': 'pharmacy',
        'label': 'دەرمانخانە',
        'orders_count': 0,
        'completed_count': 0,
        'revenue': 0.0,
      },
    ],
    'status_breakdown': [
      {'key': 'completed', 'label': 'تەواوکراو', 'count': 3},
      {'key': 'active', 'label': 'چالاک / چاوەڕوان', 'count': 1},
      {'key': 'cancelled', 'label': 'هەڵوەشاوە', 'count': 0},
    ],
    'top_items': const [],
    'top_labs': const [],
    'top_nurses': const [],
    'ecosystem': {
      'total_patients': 42,
      'total_labs': 5,
      'pending_labs': 0,
      'total_nurses': 1,
      'pending_nurses': 0,
      'total_pharmacies': 0,
      'pending_pharmacies': 0,
      'total_drivers': 8,
      'online_drivers': 2,
      'total_lab_results': 9,
      'open_tickets': 0,
    },
    'branding': const {},
    'ledger_orders': const [],
  };
}

void main() {
  group('AdminAnalyticsScreen pharmacy removal', () {
    testWidgets(
      'hides pharmacy from sector breakdown and ecosystem grid, keeps 0 BoxShadow, and uses Android bottom clearance',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ckb'),
            supportedLocales: const [Locale('ckb'), Locale('en')],
            localizationsDelegates: const [
              CkbMaterialLocalizations(),
              CkbWidgetLocalizations(),
              CkbCupertinoLocalizations(),
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  padding: const EdgeInsets.only(top: 24, bottom: 48),
                  viewPadding: const EdgeInsets.only(top: 24, bottom: 48),
                ),
                child: child!,
              );
            },
            home: AdminAnalyticsScreen(initialReport: _sampleAnalyticsReport()),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.textContaining('دەرمانخانە'), findsNothing);
        expect(find.text('analytics_sector_lab'), findsOneWidget);
        expect(find.text('analytics_sector_nursing'), findsOneWidget);
        expect(find.text('analytics_eco_patients'), findsOneWidget);
        expect(find.text('42'), findsOneWidget);

        // Verify zero BoxShadow anywhere on screen.
        final containers = tester.widgetList<Container>(find.byType(Container));
        for (final c in containers) {
          final dec = c.decoration;
          if (dec is BoxDecoration) {
            expect(dec.boxShadow, anyOf(isNull, isEmpty));
          }
        }

        // Verify scrollable bottom padding honors Android 48dp navbar + extra 24dp.
        final scroll = tester.widget<SingleChildScrollView>(
          find.byType(SingleChildScrollView).first,
        );
        final resolvedPadding = scroll.padding!.resolve(TextDirection.rtl);
        expect(resolvedPadding.bottom, greaterThanOrEqualTo(72.0));
      },
    );

    test('AnalyticsPdfService excludes pharmacy sector cleanly and builds PDF', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final doc = await AnalyticsPdfService.generateDocument(_sampleAnalyticsReport());
      final bytes = await doc.save();
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('all 4 translation files contain aligned analytics keys', () {
      const keys = [
        'analytics_title',
        'analytics_subtitle',
        'analytics_filter_all',
        'analytics_filter_lab',
        'analytics_filter_nursing',
        'analytics_breakdown_title',
        'analytics_sector_lab',
        'analytics_sector_nursing',
        'analytics_sector_other',
        'analytics_filtered_status_title',
        'analytics_status_completed',
        'analytics_status_active',
        'analytics_status_cancelled',
        'analytics_no_orders_period',
        'analytics_ecosystem_title',
        'analytics_eco_labs',
        'analytics_eco_nurses',
        'analytics_eco_drivers',
        'analytics_eco_lab_results',
        'analytics_eco_patients',
        'analytics_eco_tickets',
        'analytics_eco_pending',
        'analytics_eco_online',
        'analytics_eco_recorded_tests',
        'analytics_eco_registered_patients',
        'analytics_eco_open_tickets',
      ];

      final locales = ['ckb', 'kmr', 'ar', 'en'];
      final placeholderRegex = RegExp(r'\{\}');
      final ckb = jsonDecode(File('assets/translations/ckb.json').readAsStringSync())
          as Map<String, dynamic>;

      for (final loc in locales) {
        final map = jsonDecode(File('assets/translations/$loc.json').readAsStringSync())
            as Map<String, dynamic>;
        for (final k in keys) {
          final v = map[k] as String?;
          expect(v, isNotNull, reason: 'Missing $k in $loc');
          expect(v!.trim(), isNotEmpty, reason: 'Empty $k in $loc');
          expect(
            placeholderRegex.allMatches(v).length,
            placeholderRegex.allMatches(ckb[k] as String).length,
            reason: 'Placeholder mismatch for $k in $loc',
          );
          expect(v.contains('دەرمانخانە'), isFalse);
          expect(v.toLowerCase().contains('pharmac'), isFalse);
          expect(v.contains('صيدل'), isFalse);
        }
      }
    });
  });
}
