import 'package:dr_room/core/services/wayl_payment_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WaylPaymentService helpers', () {
    test('identifies cash vs online payment methods accurately', () {
      expect(WaylPaymentService.isOnlineMethod('Cash on Delivery'), isFalse);
      expect(WaylPaymentService.isOnlineMethod('cash'), isFalse);
      expect(WaylPaymentService.isOnlineMethod('کاش'), isFalse);
      expect(WaylPaymentService.isOnlineMethod('نقداً'), isFalse);
      expect(WaylPaymentService.isOnlineMethod(''), isFalse);

      expect(WaylPaymentService.isOnlineMethod('FIB'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('fib'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('FastPay'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('ZainCash'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('Qi Card'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('Wayl Online'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('wayl'), isTrue);
      expect(WaylPaymentService.isOnlineMethod('Visa Card'), isTrue);
    });

    test('formats IQD integer amounts with minimum 1', () {
      expect(WaylPaymentService.formatAmountIqd(25000.0), 25000);
      expect(WaylPaymentService.formatAmountIqd(14999.6), 15000);
      expect(WaylPaymentService.formatAmountIqd(0), 1);
    });

    test('extracts Wayl reference from callback URL query parameters', () {
      expect(
        WaylPaymentService.extractReferenceFromUrl(
          'https://sys.shaqamonline.org/payment/wayl/callback?reference=drroom_1_abc',
        ),
        'drroom_1_abc',
      );
      expect(
        WaylPaymentService.extractReferenceFromUrl(
          'https://sys.shaqamonline.org/payment/wayl/callback?referenceId=ref_999',
        ),
        'ref_999',
      );
      expect(
        WaylPaymentService.extractReferenceFromUrl(
          'https://sys.shaqamonline.org/payment/wayl/callback/?referenceId=drroom_1_xyz&orderid=cmx2a',
        ),
        'drroom_1_xyz',
      );
      expect(
        WaylPaymentService.extractReferenceFromUrl(
          'https://sys.shaqamonline.org/payment/wayl/callback?reference=ref_slash/?referenceId=ref_slash',
        ),
        'ref_slash',
      );
      expect(
        WaylPaymentService.extractReferenceFromUrl('https://checkout.thewayl.com/pay/XYZ'),
        isNull,
      );
    });

    test('maps friendly display titles per method', () {
      expect(WaylPaymentService.displayTitleForMethod('fib'), 'First Iraqi Bank (FIB)');
      expect(WaylPaymentService.displayTitleForMethod('FastPay'), 'FastPay');
      expect(WaylPaymentService.displayTitleForMethod('ZainCash'), 'ZainCash');
      expect(WaylPaymentService.displayTitleForMethod('Qi Card'), 'Qi Card / Bank Card');
      expect(WaylPaymentService.displayTitleForMethod('Wayl Online'), 'Wayl Online Payment');
    });
  });
}
