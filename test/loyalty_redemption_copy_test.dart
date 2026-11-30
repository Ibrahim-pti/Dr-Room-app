import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dr_room/features/settings/patient_loyalty_screen.dart';

void main() {
  group('PatientLoyaltyScreen.extractRedemptionCouponCode', () {
    test('returns coupon code for redeemed_coupon and negative-point redemptions', () {
      expect(
        PatientLoyaltyScreen.extractRedemptionCouponCode({
          'type': 'redeemed_coupon',
          'points': -300,
          'description': 'گۆڕینەوەی 300 خاڵ بۆ کۆدی LOYAL-JVHIMI',
          'coupon_code': 'LOYAL-JVHIMI',
        }),
        'LOYAL-JVHIMI',
      );

      expect(
        PatientLoyaltyScreen.extractRedemptionCouponCode({
          'type': 'redeemed_coupon',
          'points': -200,
          'description': 'گۆڕینەوەی 200 خاڵ بۆ کۆدی loyal-abc123',
        }),
        'LOYAL-ABC123',
      );
    });

    test('returns null for earned points rows even if text looks similar', () {
      expect(
        PatientLoyaltyScreen.extractRedemptionCouponCode({
          'type': 'earned_order',
          'points': 28,
          'description': 'پاداشتی خاڵەکان بۆ داواکاری #27',
        }),
        isNull,
      );

      expect(
        PatientLoyaltyScreen.extractRedemptionCouponCode({
          'type': 'earned_order',
          'points': 150,
          'description': 'Bonus reference LOYAL-FAKE99',
          'coupon_code': 'LOYAL-FAKE99',
        }),
        isNull,
      );
    });
  });

  testWidgets('redemption copy badge triggers callback with coupon code', (tester) async {
    String? copied;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PatientLoyaltyScreen.buildRedemptionCopyBadge(
            couponCode: 'LOYAL-JVHIMI',
            isDark: false,
            onCopy: () => copied = 'LOYAL-JVHIMI',
          ),
        ),
      ),
    );

    expect(find.text('LOYAL-JVHIMI'), findsOneWidget);
    await tester.tap(find.text('LOYAL-JVHIMI'));
    expect(copied, 'LOYAL-JVHIMI');
  });
}
