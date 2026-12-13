import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/utils/driver_profile_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all 4 translation files contain driver role and scope keys', () {
    const requiredKeys = [
      'driver_profile_field_scope',
      'driver_profile_education',
      'driver_profile_skills',
      'driver_role_phlebotomist',
      'driver_role_mobile_nurse',
      'driver_role_both',
      'driver_role_courier',
      'driver_scope_nursing',
      'driver_scope_phlebotomy',
      'driver_scope_nursing_lab',
      'driver_scope_courier_pharmacy',
      'driver_scope_courier_lab',
      'driver_scope_courier_both',
      'driver_scope_general',
    ];

    for (final code in ['ckb', 'kmr', 'ar', 'en']) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in requiredKeys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing "$key" in $code.json',
        );
      }
    }
  });

  test('DriverProfileHelper resolves scope from API applicant_role and never labels nurses as pharmacy delivery', () {
    // Legacy nurse payload where backend stored service_scope = "both"
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'mobile_nurse',
        'service_scope': 'both',
      }),
      'driver_scope_nursing',
    );

    // Updated backend payload for nurse
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'mobile_nurse',
        'service_scope': 'nursing',
      }),
      'driver_scope_nursing',
    );

    // Phlebotomist uses phlebotomy scope (never pharmacy)
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'phlebotomist',
        'service_scope': 'lab_sample',
      }),
      'driver_scope_phlebotomy',
    );

    // Dual nursing + lab staff
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'both',
        'service_scope': 'both',
      }),
      'driver_scope_nursing_lab',
    );

    // Dedicated delivery couriers preserve delivery scopes
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'courier',
        'service_scope': 'pharmacy',
      }),
      'driver_scope_courier_pharmacy',
    );
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'courier',
        'service_scope': 'lab_sample',
      }),
      'driver_scope_courier_lab',
    );
    expect(
      DriverProfileHelper.scopeLabel({
        'applicant_role': 'courier',
        'service_scope': 'both',
      }),
      'driver_scope_courier_both',
    );
  });

  test('DriverProfileHelper formats education and clinical skills from API payload', () {
    expect(DriverProfileHelper.educationLabel('bsc_nursing'), 'بەکالۆریۆس پەرستاری');
    expect(
      DriverProfileHelper.skillsSummary({
        'clinical_skills': ['cannula_iv', 'injections'],
      }),
      'کانۆلا و سروم، دەرزیدان',
    );
  });
}
