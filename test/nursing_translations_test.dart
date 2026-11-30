import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all translation locales are valid JSON with nursing health centers and prescription keys', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    const requiredKeys = [
      'nursing_item_1',
      'nursing_item_4',
      'nursing_item_5',
      'nursing_health_centers_title',
      'nursing_health_centers_desc',
      'nursing_item_6',
      'nursing_prescription_order_name',
      'nursing_order_received_desc',
    ];

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue, reason: 'Missing $code.json');
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in requiredKeys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing or empty key "$key" in $code.json',
        );
      }
    }
  });
}
