import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/commission_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CommissionHelper fixed IQD per-order math', () {
    test('charges fixed IQD per completed order instead of percentage', () {
      final comm1 = CommissionHelper.calculateOrderCommission(
        totalPrice: 90000,
        rateOrFee: 5000,
        commissionType: 'fixed',
      );
      final net1 = CommissionHelper.calculateProviderNet(
        totalPrice: 90000,
        commissionAmount: comm1,
      );
      expect(comm1, 5000);
      expect(net1, 85000);

      // 3 orders at 2,000 IQD fixed fee = 6,000 IQD total regardless of order prices.
      final prices = [40000.0, 75000.0, 120000.0];
      final totalComm = prices.fold<double>(
        0.0,
        (sum, p) =>
            sum +
            CommissionHelper.calculateOrderCommission(
              totalPrice: p,
              fallbackCategoryFee: 2000,
              commissionType: 'fixed',
            ),
      );
      expect(totalComm, 6000);
    });

    test('caps fixed commission at order total so provider net never goes negative', () {
      final comm = CommissionHelper.calculateOrderCommission(
        totalPrice: 3000,
        rateOrFee: 5000,
        commissionType: 'fixed',
      );
      final net = CommissionHelper.calculateProviderNet(
        totalPrice: 3000,
        commissionAmount: comm,
      );
      expect(comm, 3000);
      expect(net, 0);

      final zeroComm = CommissionHelper.calculateOrderCommission(
        totalPrice: 0,
        rateOrFee: 5000,
        commissionType: 'fixed',
      );
      expect(zeroComm, 0);
    });

    test('preserves stored amount and legacy percent orders', () {
      expect(
        CommissionHelper.calculateOrderCommission(
          totalPrice: 50000,
          storedAmount: 4500,
          rateOrFee: 5000,
        ),
        4500,
      );
      expect(
        CommissionHelper.calculateOrderCommission(
          totalPrice: 50000,
          rateOrFee: 10,
          commissionType: 'percent',
        ),
        5000,
      );
    });

    test('formats IQD numbers and editable input strings cleanly', () {
      expect(CommissionHelper.formatIqd(5000), '5,000 د.ع');
      expect(CommissionHelper.formatInputNumber(5000.0), '5000');
      expect(CommissionHelper.formatInputNumber('2500.5'), '2500.5');
    });
  });

  group('Commission screen UI & localization invariants', () {
    test('all 4 translation files contain aligned commission keys and placeholders', () {
      const keys = [
        'commission_system_title',
        'commission_system_subtitle',
        'commission_fixed_settings_title',
        'commission_fixed_custom_month',
        'commission_fixed_default_month',
        'commission_fixed_info',
        'commission_save_amounts',
        'commission_invalid_amount',
        'commission_saved_recalc',
        'commission_custom_providers_title',
        'commission_custom_providers_sub',
        'commission_custom_providers_empty',
        'commission_per_order_short',
        'commission_custom_badge',
        'commission_default_badge',
        'commission_work_count',
        'commission_completed_orders',
        'commission_avg_per_order',
        'commission_work_formula',
        'commission_sheet_add_title',
        'commission_sheet_edit_title',
        'commission_sheet_input_label',
        'commission_sheet_preview_orders',
        'commission_sheet_save_btn',
        'commission_sheet_remove_btn',
        'commission_sheet_invalid_single',
        'commission_provider_saved',
        'commission_provider_removed',
        'commission_remove_dialog_title',
        'commission_remove_dialog_body',
        'commission_filter_custom',
        'commission_orders_header_meta',
        'commission_edit_custom_btn',
        'commission_set_custom_btn',
        'commission_order_fee_label',
        'commission_edit_tooltip',
      ];

      final locales = ['ckb', 'kmr', 'ar', 'en'];
      final maps = <String, Map<String, dynamic>>{};
      for (final loc in locales) {
        maps[loc] = jsonDecode(File('assets/translations/$loc.json').readAsStringSync())
            as Map<String, dynamic>;
      }

      final placeholderRegex = RegExp(r'\{\}');
      for (final key in keys) {
        final baseVal = maps['ckb']![key] as String?;
        expect(baseVal, isNotNull, reason: 'Missing $key in ckb');
        expect(baseVal!.trim(), isNotEmpty);
        final expectedPlaceholders = placeholderRegex.allMatches(baseVal).length;
        for (final loc in locales) {
          final v = maps[loc]![key] as String?;
          expect(v, isNotNull, reason: 'Missing $key in $loc');
          expect(v!.trim(), isNotEmpty, reason: 'Empty $key in $loc');
          expect(
            placeholderRegex.allMatches(v).length,
            expectedPlaceholders,
            reason: 'Placeholder count mismatch for $key in $loc',
          );
        }
      }
    });

    test('AdminCommissionScreen uses Android bottom clearance and zero BoxShadow', () {
      final src = File('lib/features/admin/admin_commission_screen.dart').readAsStringSync();
      expect(src.contains('AppInsets.scrollableBottomClearance(context, extra: 24)'), isTrue);
      expect(src.contains('BoxShadow'), isFalse);
      expect(src.contains('suffixText: \'%\''), isFalse);
    });
  });
}
