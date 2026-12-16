import 'package:easy_localization/easy_localization.dart';

/// Shared formatter for field-team & courier profile attributes returned by the
/// backend API (`applicant_role`, `service_scope`, `education_level`, `clinical_skills`).
///
/// Ensures nurses, phlebotomists, and dual-role staff never inherit medicine-courier
/// labels when legacy `service_scope == 'both'` is present on older payloads.
class DriverProfileHelper {
  const DriverProfileHelper._();

  static String applicantRoleLabel(dynamic rawRole) {
    final role = (rawRole ?? '').toString().trim().toLowerCase();
    return switch (role) {
      'phlebotomist' => 'driver_role_phlebotomist'.tr(),
      'mobile_nurse' => 'driver_role_mobile_nurse'.tr(),
      'both' => 'driver_role_both'.tr(),
      'courier' => 'driver_role_courier'.tr(),
      _ => 'driver_scope_general'.tr(),
    };
  }

  /// Resolves the localized "بوار" (field scope) directly from the API's
  /// `applicant_role` and `service_scope`.
  static String scopeLabel(Map<String, dynamic> driver) {
    final role = (driver['applicant_role'] ?? '').toString().trim().toLowerCase();
    final scope = (driver['service_scope'] ?? '').toString().trim().toLowerCase();

    if (role == 'mobile_nurse' || scope == 'nursing') {
      return 'driver_scope_nursing'.tr();
    }
    if (role == 'both' || scope == 'nursing_lab') {
      return 'driver_scope_nursing_lab'.tr();
    }
    if (role == 'phlebotomist' || (role != 'courier' && scope == 'lab_sample') || scope == 'lab') {
      return 'driver_scope_phlebotomy'.tr();
    }
    if (role == 'courier') {
      return switch (scope) {
        'pharmacy' => 'driver_scope_courier_pharmacy'.tr(),
        'lab_sample' => 'driver_scope_courier_lab'.tr(),
        _ => 'driver_scope_courier_both'.tr(),
      };
    }

    return switch (scope) {
      'pharmacy' => 'driver_scope_courier_pharmacy'.tr(),
      'lab_sample' => 'driver_scope_courier_lab'.tr(),
      'nursing' => 'driver_scope_nursing'.tr(),
      'nursing_lab' => 'driver_scope_nursing_lab'.tr(),
      _ => 'driver_scope_general'.tr(),
    };
  }

  static String? educationLabel(
    dynamic rawEducation, {
    Map<String, String> dynamicLabels = const {},
  }) {
    final key = (rawEducation ?? '').toString().trim();
    if (key.isEmpty) return null;
    if (dynamicLabels.containsKey(key)) {
      return dynamicLabels[key];
    }
    return switch (key) {
      'diploma_lab' => 'edu_diploma_lab'.tr(),
      'bsc_lab' => 'edu_bsc_lab'.tr(),
      'diploma_nursing' => 'edu_diploma_nursing'.tr(),
      'bsc_nursing' => 'edu_bsc_nursing'.tr(),
      'high_school_course' => 'edu_high_school_course'.tr(),
      'other' => 'edu_other'.tr(),
      _ => key,
    };
  }

  static String skillLabel(
    String rawKey, {
    Map<String, String> dynamicLabels = const {},
  }) {
    final key = rawKey.trim();
    if (dynamicLabels.containsKey(key)) {
      return dynamicLabels[key]!;
    }
    return switch (key) {
      'venipuncture' => 'skill_venipuncture'.tr(),
      'pediatric_draw' => 'skill_pediatric_draw'.tr(),
      'deep_vein_draw' => 'skill_deep_vein_draw'.tr(),
      'cannula_iv' => 'skill_cannula_iv'.tr(),
      'injections' => 'skill_injections'.tr(),
      'wound_care' => 'skill_wound_care'.tr(),
      'vital_signs' => 'skill_vital_signs'.tr(),
      'cold_chain' => 'skill_cold_chain'.tr(),
      'pharma_handling' => 'skill_pharma_handling'.tr(),
      _ => key,
    };
  }

  static String skillsSummary(
    Map<String, dynamic> driver, {
    Map<String, String> dynamicLabels = const {},
  }) {
    final raw = driver['clinical_skills'];
    if (raw is! List || raw.isEmpty) return '';
    return raw
        .map((e) => skillLabel(e.toString(), dynamicLabels: dynamicLabels))
        .where((s) => s.trim().isNotEmpty)
        .join('، ');
  }
}
