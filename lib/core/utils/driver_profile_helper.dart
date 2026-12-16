import 'package:easy_localization/easy_localization.dart';
import 'api_client.dart';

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
    String resolveTr(String trKey, String ckb, String kmr, String ar, String en) {
      final val = trKey.tr();
      if (val != trKey) return val;
      return switch (ApiClient.activeLocale) {
        'kmr' => kmr,
        'ar' => ar,
        'en' => en,
        _ => ckb,
      };
    }

    return switch (key) {
      'diploma_lab' => resolveTr('edu_diploma_lab', 'دبلۆم شیکاری نەخۆشی', 'دبلۆما شیکاریا نەخۆشیان', 'دبلوم تحليلات مرضية', 'Diploma in Medical Analysis'),
      'bsc_lab' => resolveTr('edu_bsc_lab', 'بەکالۆریۆس شیکاری', 'بەکالۆریۆسا شیکاریان', 'بكالوريوس تحليلات', 'B.Sc. in Medical Analysis'),
      'diploma_nursing' => resolveTr('edu_diploma_nursing', 'دبلۆم پەرستاری', 'دبلۆما پەرستاریێ', 'دبلوم تمريض', 'Diploma in Nursing'),
      'bsc_nursing' => resolveTr('edu_bsc_nursing', 'بەکالۆریۆس پەرستاری', 'بەکالۆریۆسا پەرستاریێ', 'بكالوريوس تمريض', 'B.Sc. in Nursing'),
      'high_school_course' => resolveTr('edu_high_school_course', 'خولی پەرستاری', 'خولا پەرستاریێ', 'دورة تمريض', 'Nursing Training Course'),
      'other' => resolveTr('edu_other', 'بڕوانامەی گشتی', 'باوەرناما گشتی', 'شهادة عامة', 'General Certificate'),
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
    String resolveTr(String trKey, String ckb, String kmr, String ar, String en) {
      final val = trKey.tr();
      if (val != trKey) return val;
      return switch (ApiClient.activeLocale) {
        'kmr' => kmr,
        'ar' => ar,
        'en' => en,
        _ => ckb,
      };
    }

    return switch (key) {
      'venipuncture' => resolveTr('skill_venipuncture', 'کێشانی خوێن', 'کێشانا خوینێ', 'سحب الدم', 'Blood Draw (Venipuncture)'),
      'pediatric_draw' => resolveTr('skill_pediatric_draw', 'وەرگرتنی خوێن بۆ منداڵان', 'وەرگرتنا خوینێ بۆ زارۆکان', 'سحب الدم للأطفال', 'Pediatric Blood Draw'),
      'deep_vein_draw' => resolveTr('skill_deep_vein_draw', 'دۆزینەوەی دەماری دیپ (سەخت)', 'دیتنا دەمارا کوویر (زەحمەت)', 'سحب من الأوردة العميقة', 'Deep Vein Access'),
      'cannula_iv' => resolveTr('skill_cannula_iv', 'کانۆلا و سروم', 'کانیۆلا و سیرۆم', 'تركيب كانيولا وسيروم', 'IV & Cannula Insertion'),
      'injections' => resolveTr('skill_injections', 'دەرزیدان', 'لێدانا دەرزیان', 'إعطاء الحقن', 'Injections'),
      'wound_care' => resolveTr('skill_wound_care', 'پانسمان', 'پانسمان', 'تضميد الجروح', 'Wound Dressing'),
      'vital_signs' => resolveTr('skill_vital_signs', 'نیشانە زیندووەکان', 'نیشانێن زیندی', 'العلامات الحيوية', 'Vital Signs Monitoring'),
      'cold_chain' => resolveTr('skill_cold_chain', 'تیوب و ساردکەر (CBC/ESR)', 'تیوب و سارکەر (CBC/ESR)', 'الأنابيب والتبريد (CBC/ESR)', 'Cold-Chain Tubes (CBC/ESR)'),
      'pharma_handling' => resolveTr('skill_pharma_handling', 'گەیاندنی دەرمانی هەستیار', 'گەهاندنا دەرمانێن هەستیار', 'توصيل الأدوية الحساسة', 'Sensitive Medication Delivery'),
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
