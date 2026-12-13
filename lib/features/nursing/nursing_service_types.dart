import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

/// Canonical helpers for nurse/health-center service types (`home_nursing`,
/// `clinic`, `hospital`) matching the nurse web portal's `service_type` values,
/// plus multi-language city canonicalization and search/filter logic.
class NursingServiceTypes {
  const NursingServiceTypes._();

  static const String all = 'all';
  static const String homeNursing = 'home_nursing';
  static const String clinic = 'clinic';
  static const String hospital = 'hospital';

  static const List<String> filterValues = [
    all,
    homeNursing,
    clinic,
    hospital,
  ];

  static String _normLocale(String code) {
    final c = code.toLowerCase().trim();
    if (c == 'kmr') return 'kmr';
    if (c == 'ar') return 'ar';
    if (c == 'en') return 'en';
    return 'ckb';
  }

  /// Normalizes any backend/legacy `service_type` string to one of
  /// `home_nursing`, `clinic`, or `hospital`.
  static String normalizeServiceType(dynamic raw) {
    final val = (raw ?? '').toString().toLowerCase().trim();
    if (val.isEmpty ||
        val == 'home' ||
        val == homeNursing ||
        val.contains('home') ||
        val.contains('ماڵ') ||
        val.contains('مال') ||
        val.contains('منزل')) {
      return homeNursing;
    }
    if (val == clinic ||
        val.contains('clinic') ||
        val.contains('کلینیک') ||
        val.contains('سەنتەر') ||
        val.contains('عياد')) {
      return clinic;
    }
    if (val == hospital ||
        val.contains('hospital') ||
        val.contains('نەخۆشخانە') ||
        val.contains('خەستەخانە') ||
        val.contains('مستشف')) {
      return hospital;
    }
    return homeNursing;
  }

  static String translationKey(String value) => switch (value) {
        homeNursing => 'nursing_type_home',
        clinic => 'nursing_type_clinic',
        hospital => 'nursing_type_hospital',
        _ => 'nursing_type_all',
      };

  static String label(dynamic rawType, {String localeCode = 'ckb'}) {
    final lang = _normLocale(localeCode);
    final rawStr = (rawType ?? '').toString().toLowerCase().trim();
    final key = rawStr == all ? all : normalizeServiceType(rawType);

    return switch (key) {
      homeNursing => switch (lang) {
          'kmr' => 'پەرستاریا مالێ',
          'ar' => 'تمريض منزلي',
          'en' => 'Home Nursing',
          _ => 'پەرستاری ماڵەوە',
        },
      clinic => switch (lang) {
          'kmr' => 'کلینیک',
          'ar' => 'عيادة',
          'en' => 'Clinic',
          _ => 'کلینیک',
        },
      hospital => switch (lang) {
          'kmr' => 'نەخۆشخانە',
          'ar' => 'مستشفى',
          'en' => 'Hospital',
          _ => 'نەخۆشخانە',
        },
      _ => switch (lang) {
          'kmr' => 'هەمی',
          'ar' => 'الكل',
          'en' => 'All',
          _ => 'هەمووی',
        },
    };
  }

  static IconData icon(dynamic rawType) => switch (normalizeServiceType(rawType)) {
        clinic => Iconsax.building,
        hospital => Iconsax.hospital,
        _ => Iconsax.home_2,
      };

  static Color accentColor(dynamic rawType) =>
      switch (normalizeServiceType(rawType)) {
        clinic => const Color(0xFF2563EB),
        hospital => const Color(0xFF7C3AED),
        _ => const Color(0xFF0D9488),
      };

  static const Map<String, ({String ckb, String kmr, String ar, String en, List<String> aliases})>
      _cities = {
    'erbil': (
      ckb: 'هەولێر',
      kmr: 'هەولێر',
      ar: 'أربيل',
      en: 'Erbil',
      aliases: ['erbil', 'hewler', 'هەولێر', 'أربيل', 'اربيل'],
    ),
    'sulaymaniyah': (
      ckb: 'سلێمانی',
      kmr: 'سلێمانی',
      ar: 'السليمانية',
      en: 'Sulaymaniyah',
      aliases: ['sulaymaniyah', 'slemani', 'سلێمانی', 'السليمانية'],
    ),
    'duhok': (
      ckb: 'دهۆک',
      kmr: 'دهۆک',
      ar: 'دهوك',
      en: 'Duhok',
      aliases: ['duhok', 'dhok', 'دهۆک', 'دهوك'],
    ),
    'kirkuk': (
      ckb: 'کەرکووک',
      kmr: 'کەرکووک',
      ar: 'كركوك',
      en: 'Kirkuk',
      aliases: ['kirkuk', 'کەرکووک', 'كركوك'],
    ),
    'halabja': (
      ckb: 'هەڵەبجە',
      kmr: 'هەڵەبجە',
      ar: 'حلبجة',
      en: 'Halabja',
      aliases: ['halabja', 'هەڵەبجە', 'حلبجة'],
    ),
    'zakho': (
      ckb: 'زاخۆ',
      kmr: 'زاخۆ',
      ar: 'زاخو',
      en: 'Zakho',
      aliases: ['zakho', 'زاخۆ', 'زاخو'],
    ),
    'soran': (
      ckb: 'سۆران',
      kmr: 'سۆران',
      ar: 'سوران',
      en: 'Soran',
      aliases: ['soran', 'سۆران', 'سوران'],
    ),
    'koya': (
      ckb: 'کۆیە',
      kmr: 'کۆیە',
      ar: 'كويسنجق',
      en: 'Koya',
      aliases: ['koya', 'کۆیە', 'كويسنجق', 'كوية'],
    ),
    'ranya': (
      ckb: 'ڕانیە',
      kmr: 'ڕانیە',
      ar: 'رانية',
      en: 'Ranya',
      aliases: ['ranya', 'رانيا', 'ڕانیە', 'رانية'],
    ),
    'garmian': (
      ckb: 'گەرمیان',
      kmr: 'گەرمیان',
      ar: 'كرميان',
      en: 'Garmian',
      aliases: ['garmian', 'گەرمیان', 'كرميان'],
    ),
    'shaqlawa': (
      ckb: 'شەقڵاوە',
      kmr: 'شەقڵاوە',
      ar: 'شقلاوة',
      en: 'Shaqlawa',
      aliases: ['shaqlawa', 'شەقڵاوە', 'شقلاوة'],
    ),
    'akre': (
      ckb: 'ئاکرێ',
      kmr: 'ئاکرێ',
      ar: 'عقرة',
      en: 'Akre',
      aliases: ['akre', 'ئاکرێ', 'عقرة'],
    ),
  };

  /// Maps any localized or English city string to a stable key (`erbil`, etc.).
  static String canonicalCityKey(dynamic raw) {
    final lower = (raw ?? '').toString().toLowerCase().trim();
    if (lower.isEmpty || lower == all || lower == 'هەمووی' || lower == 'هەمی' || lower == 'الكل') {
      return all;
    }
    for (final entry in _cities.entries) {
      for (final alias in entry.value.aliases) {
        if (lower == alias || lower.contains(alias)) {
          return entry.key;
        }
      }
    }
    return lower;
  }

  static String cityDisplayName(dynamic raw, {String localeCode = 'ckb'}) {
    final lang = _normLocale(localeCode);
    final key = canonicalCityKey(raw);
    if (key == all) return label(all, localeCode: lang);
    final found = _cities[key];
    if (found != null) {
      return switch (lang) {
        'kmr' => found.kmr,
        'ar' => found.ar,
        'en' => found.en,
        _ => found.ckb,
      };
    }
    return (raw ?? '').toString();
  }

  /// Extracts unique canonical city keys from a nurse list, preserving `all` first.
  static List<String> extractCityKeys(List<Map<String, dynamic>> nurses) {
    final seen = <String>{};
    final result = <String>[all];
    for (final n in nurses) {
      final raw = (n['city'] ?? n['city_en'] ?? n['city_ku'] ?? '').toString().trim();
      if (raw.isEmpty) continue;
      final key = canonicalCityKey(raw);
      if (key != all && seen.add(key)) {
        result.add(key);
      }
    }
    return result;
  }

  static List<Map<String, dynamic>> filterNurses(
    List<Map<String, dynamic>> nurses, {
    String query = '',
    String selectedServiceType = all,
    String selectedCity = all,
  }) {
    final q = query.toLowerCase().trim();
    final targetCity = canonicalCityKey(selectedCity);
    final targetType = selectedServiceType.toLowerCase().trim();

    return nurses.where((n) {
      final userObj = n['user'] is Map ? n['user'] as Map : const {};
      final normalizedType = normalizeServiceType(n['service_type']);

      final matchesType = targetType.isEmpty ||
          targetType == all ||
          normalizedType == normalizeServiceType(targetType);

      if (!matchesType) return false;

      if (targetCity.isNotEmpty && targetCity != all) {
        final cityCandidates = [
          n['city'],
          n['city_ku'],
          n['city_kmr'],
          n['city_ar'],
          n['city_en'],
        ];
        final matchedCity = cityCandidates.any(
          (c) => canonicalCityKey(c) == targetCity,
        );
        if (!matchedCity) return false;
      }

      if (q.isEmpty) return true;

      final searchableParts = <String>[
        ...[
          n['name'],
          n['name_ku'],
          n['name_ckb'],
          n['name_kmr'],
          n['name_ar'],
          n['name_en'],
          userObj['name'],
          userObj['name_ku'],
          userObj['name_kmr'],
          userObj['name_ar'],
          userObj['name_en'],
          n['specialty'],
          n['specialty_ku'],
          n['specialty_ckb'],
          n['specialty_kmr'],
          n['specialty_ar'],
          n['specialty_en'],
          n['city'],
          n['city_ku'],
          n['city_kmr'],
          n['city_ar'],
          n['city_en'],
          n['address'],
          n['address_ku'],
          n['address_kmr'],
          n['address_ar'],
          n['address_en'],
          label(normalizedType, localeCode: 'ckb'),
          label(normalizedType, localeCode: 'kmr'),
          label(normalizedType, localeCode: 'ar'),
          label(normalizedType, localeCode: 'en'),
        ].map((v) => (v ?? '').toString()),
      ];

      final custom = n['custom_services'];
      if (custom is List) {
        for (final cs in custom) {
          if (cs is Map) {
            searchableParts.addAll([
              (cs['name'] ?? '').toString(),
              (cs['name_ku'] ?? '').toString(),
              (cs['name_ckb'] ?? '').toString(),
              (cs['name_kmr'] ?? '').toString(),
              (cs['name_ar'] ?? '').toString(),
              (cs['name_en'] ?? '').toString(),
            ]);
          }
        }
      }

      final haystack = searchableParts.join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }
}
