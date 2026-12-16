import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/models/appointment_model.dart';
import 'package:dr_room/core/models/payment_model.dart';
import 'package:dr_room/core/utils/api_client.dart';
import 'package:dr_room/core/utils/date_format_utils.dart';
import 'package:dr_room/features/ai_assistant/services/ai_clinical_service.dart';
import 'package:dr_room/features/lab/models/prescription_ai_models.dart';
import 'package:dr_room/features/pharmacy/models/medication_model.dart';
import 'package:dr_room/features/pharmacy/models/offer_model.dart';
import 'package:dr_room/features/pharmacy/models/pharmacy_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('all 4 translation files have identical keys, proper codes, and no script leaks', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    final maps = <String, Map<String, dynamic>>{};

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      maps[code] = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    }

    final baseKeys = maps['ckb']!.keys.toSet();
    for (final code in locales) {
      expect(maps[code]!.keys.toSet(), baseKeys, reason: 'Key mismatch for $code.json');
    }

    // Specific fixes verified across locales
    expect(maps['ckb']!['current_lang_code'], 'ckb');
    expect(maps['kmr']!['current_lang_code'], 'kmr');
    expect(maps['ar']!['current_lang_code'], 'ar');
    expect(maps['en']!['current_lang_code'], 'en');
    expect(maps['en']!['lang_title'], 'Language');
    expect(maps['ckb']!['admin_staff_schedule_day_short_sun'], 'ی');
    expect(
      maps['ckb']!['nursing_health_centers_desc'],
      'لیستی ناوی پەرستاران و کلینک و نەخۆشخانەکان ببینە و هەڵیانبژێرە',
    );

    // kmr.json previously had 10 Latin-script Kurmanji strings and Arabic kaf/yeh leaks
    final asciiWords = RegExp(r'[A-Za-z]{4,}');
    const allowedAsciiKeysInKmr = {
      'lang_title',
      'lang_en',
      'lang_en_sub',
      'lang_kmr_sub',
      'service_fee_free_sub',
      'nursing_item_4',
      'nursing_item_5',
      'analytics_delivery_fees_label',
      'analytics_cash_income',
      'analytics_online_card_income',
      'analytics_cash_tag',
    };

    for (final key in [
      'search_lab_or_test_hint',
      'search_nurse_hint',
      'no_active_lab_orders',
      'no_lab_orders',
      'no_active_lab_orders_hint',
      'no_active_nursing_orders',
      'no_nursing_orders',
      'no_active_nursing_orders_hint',
      'no_lab_history',
      'no_lab_history_desc',
    ]) {
      final val = maps['kmr']![key].toString();
      expect(
        asciiWords.hasMatch(val),
        isFalse,
        reason: 'Unexpected Latin-script text in kmr[$key]: $val',
      );
    }

    for (final entry in maps['kmr']!.entries) {
      if (entry.key == 'lang_arabic_full' || allowedAsciiKeysInKmr.contains(entry.key)) {
        continue;
      }
      final v = entry.value.toString();
      expect(v.contains('\u0643'), isFalse, reason: 'Arabic kaf leak in kmr[${entry.key}]');
      expect(v.contains('\u064a'), isFalse, reason: 'Arabic yeh leak in kmr[${entry.key}]');
    }
  });

  test('AiClinicalVisionService.getMedicineLibrary aligns all 10 entries in ckb, kmr, ar, en without RangeError', () {
    final service = AiClinicalVisionService.instance;
    for (final lang in ['ckb', 'kmr', 'ar', 'en']) {
      final lib = service.getMedicineLibrary(language: lang);
      expect(lib.length, 10, reason: 'Medicine library for $lang must have 10 items');

      for (final fileName in [
        'assets/images/report.png',
        'panadol_500.jpg',
        'augmentin_1g.jpg',
        'omeprazole.jpg',
        'brufen.jpg',
        'cipro.jpg',
        'metformin.jpg',
        'lipitor.jpg',
        'flagyl.jpg',
        'ventolin.jpg',
      ]) {
        final result = service.getIntelligentMedicineResult(
          imageFile: File(fileName),
          mode: 'medicine',
          language: lang,
        );
        expect(result['title'], isA<String>());
        expect((result['title'] as String).isNotEmpty, isTrue);
      }
    }
  });

  test('ApiClient normalizes locales and DateFormatUtils maps ku to ckb', () async {
    SharedPreferences.setMockInitialValues({});
    expect(ApiClient.normalizeLocale('ku'), 'ckb');
    expect(ApiClient.normalizeLocale('ckb-IQ'), 'ckb');
    expect(ApiClient.normalizeLocale('kmr'), 'kmr');
    expect(ApiClient.normalizeLocale('bdn'), 'kmr');
    expect(ApiClient.normalizeLocale('ar-IQ'), 'ar');
    expect(ApiClient.normalizeLocale('en-US'), 'en');

    await ApiClient.setActiveLocale('kmr');
    expect(ApiClient.activeLocale, 'kmr');

    await ApiClient.setActiveLocale('en');
    expect(ApiClient.activeLocale, 'en');

    expect(DateFormatUtils.monthName(12, localeCode: 'ku'), 'کانوونی یەکەم');
    expect(DateFormatUtils.monthName(12, localeCode: 'kmr'), 'کانوونا ئێکەم');
    expect(DateFormatUtils.monthName(12, localeCode: 'ar'), 'كانون الأول');
    expect(DateFormatUtils.monthName(12, localeCode: 'en'), 'December');
  });

  test('Pharmacy, AI & Core models preserve 4-language localized getters', () {
    final med = Medication.fromJson({
      'id': 1,
      'name': 'پانادۆڵ',
      'name_kmr': 'پانادۆڵ بادینی',
      'name_ar': 'بنادول',
      'name_en': 'Panadol',
      'category': 'ئازارشکێن',
      'category_kmr': 'ئێش شکێن',
      'category_ar': 'مسكن ألم',
      'category_en': 'Painkiller',
      'price': 5000,
      'stock': 10,
    });
    expect(med.localizedName('ckb'), 'پانادۆڵ');
    expect(med.localizedName('kmr'), 'پانادۆڵ بادینی');
    expect(med.localizedName('ar'), 'بنادول');
    expect(med.localizedName('en'), 'Panadol');
    expect(med.localizedCategory('kmr'), 'ئێش شکێن');

    final pharm = Pharmacy.fromJson({
      'id': 2,
      'name': 'دەرمانخانە',
      'name_kmr': 'دەرمانخانە بادینی',
      'name_ar': 'صيدلية',
      'name_en': 'City Pharmacy',
      'location': 'هەولێر',
      'location_kmr': 'دهۆک',
      'location_ar': 'أربيل',
      'location_en': 'Erbil',
    });
    expect(pharm.localizedName('kmr'), 'دەرمانخانە بادینی');
    expect(pharm.localizedLocation('kmr'), 'دهۆک');
    expect(pharm.localizedLocation('en'), 'Erbil');

    final offer = PharmacyOffer.fromJson({
      'id': 3,
      'title': 'داشکاندن',
      'title_kmr': 'داشکاندن بادینی',
      'title_ar': 'خصم',
      'title_en': 'Discount',
      'discount_percentage': 15,
    });
    expect(offer.localizedTitle('kmr'), 'داشکاندن بادینی');
    expect(offer.localizedTitle('ar'), 'خصم');

    final doc = Doctor.fromJson({
      'id': 4,
      'user_id': 9,
      'name': 'د. ئاسۆ',
      'name_kmr': 'د. ئاسۆ بادینی',
      'name_ar': 'د. آسو',
      'name_en': 'Dr. Aso',
      'specialty': 'دڵ',
      'specialty_kmr': 'دڵ بادینی',
      'specialty_ar': 'القلب',
      'specialty_en': 'Cardiology',
      'bio': 'وەسف',
      'rating': 4.9,
      'total_reviews': 12,
      'consultation_fee': 25000,
      'experience_years': 8,
      'phone': '0750',
      'available_days': ['Sat'],
    });
    expect(doc.nameKmr, 'د. ئاسۆ بادینی');
    expect(doc.specialtyKmr, 'دڵ بادینی');

    final svcItem = NurseServiceItem(
      id: 's1',
      title: 'لێدانی دەرزی',
      titleKmr: 'لێدانا دەرزیێ',
      titleAr: 'حقنة',
      titleEn: 'Injection',
      subtitle: '',
      cost: 10000,
      icon: Icons.medical_services_outlined,
    );
    expect(svcItem.getLocalizedTitle('kmr'), 'لێدانا دەرزیێ');
    expect(TransactionStatus.succeeded.displayName, 'Completed');
  });
}
