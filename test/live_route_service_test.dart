import 'package:flutter_test/flutter_test.dart';
import 'package:dr_room/core/utils/live_route_service.dart';

void main() {
  group('LiveRouteService.describeProximity', () {
    test('uses nursing-specific messaging for each stage', () {
      final pending = LiveRouteService.describeProximity(
        stage: 'unassigned',
        distanceMeters: null,
        etaMinutes: null,
        isLab: false,
        isNursing: true,
        lang: 'ckb',
      );
      expect(pending.headline, contains('تیمی پەرستاران'));

      final accepted = LiveRouteService.describeProximity(
        stage: 'accepted',
        distanceMeters: 2000,
        etaMinutes: 8,
        isLab: false,
        isNursing: true,
        lang: 'ckb',
      );
      expect(accepted.headline, contains('پەرستار'));
      expect(accepted.headline, isNot(contains('دەرمانخانە')));

      final onTheWay = LiveRouteService.describeProximity(
        stage: 'on_the_way',
        distanceMeters: 1200,
        etaMinutes: 4,
        isLab: false,
        isNursing: true,
        lang: 'ckb',
      );
      expect(onTheWay.headline, contains('پەرستار'));

      final arrived = LiveRouteService.describeProximity(
        stage: 'arrived',
        distanceMeters: 20,
        etaMinutes: 0,
        isLab: false,
        isNursing: true,
        lang: 'ckb',
      );
      expect(arrived.headline, contains('پەرستار'));
      expect(arrived.isUrgentClose, isTrue);

      final delivered = LiveRouteService.describeProximity(
        stage: 'delivered',
        distanceMeters: 0,
        etaMinutes: 0,
        isLab: false,
        isNursing: true,
        lang: 'ckb',
      );
      expect(delivered.headline, contains('پەرستاری'));
    });

    test('preserves delivery and lab messaging when isNursing is false', () {
      final pharmAccepted = LiveRouteService.describeProximity(
        stage: 'accepted',
        distanceMeters: 1200,
        etaMinutes: 5,
        isLab: false,
        lang: 'ckb',
      );
      expect(pharmAccepted.headline, contains('دەرمانخانە'));

      final labCollected = LiveRouteService.describeProximity(
        stage: 'picked_up',
        distanceMeters: 900,
        etaMinutes: 4,
        isLab: true,
        lang: 'ckb',
      );
      expect(labCollected.headline, contains('نموونە'));
    });
  });
}
