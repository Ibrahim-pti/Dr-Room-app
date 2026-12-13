import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/providers/cart_provider.dart';
import '../../../core/utils/api_client.dart';
import '../../../core/utils/localization_extensions.dart';
import '../../nursing/nursing_service_types.dart';

/// Represents a nurse-delivered procedure or lab test extracted from a prescription.
class NurseServiceItem {
  final String id;
  final String title;
  final String titleAr;
  final String titleEn;
  final String titleKmr;
  final String subtitle;
  final double cost;
  final IconData icon;
  bool isSelected;

  NurseServiceItem({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.titleEn,
    required this.titleKmr,
    required this.subtitle,
    required this.cost,
    required this.icon,
    this.isSelected = true,
  });

  /// Returns the localized service/test title matching the active language code.
  String getLocalizedTitle(String lang) {
    final code = lang.toLowerCase();
    if (code == 'ar') return titleAr;
    if (code == 'en') return titleEn;
    if (code == 'kmr') return titleKmr;
    return title;
  }
}

/// Represents a self-administered medication extracted from a prescription (no nurse fee).
class SelfMedicationItem {
  final String title;
  final String titleAr;
  final String titleEn;
  final String titleKmr;
  final String subtitle;
  final IconData icon;

  SelfMedicationItem({
    required this.title,
    required this.titleAr,
    required this.titleEn,
    required this.titleKmr,
    required this.subtitle,
    required this.icon,
  });

  /// Returns the localized medication title matching the active language code.
  String getLocalizedTitle(String lang) {
    final code = lang.toLowerCase();
    if (code == 'ar') return titleAr;
    if (code == 'en') return titleEn;
    if (code == 'kmr') return titleKmr;
    return title;
  }
}

/// Shared data normalization, API fetching, filtering, upload, and cart helpers
/// used across the prescription upload, AI analysis, and staff-selection screens.
class PrescriptionProviderHelper {
  const PrescriptionProviderHelper._();

  /// Normalizes a raw provider (nurse or laboratory) map while preserving all
  /// portal fields (`service_type`, `place`, `user`, localized keys, etc.).
  static Map<String, dynamic> normalizeProvider(
    Map<String, dynamic> raw, {
    required bool isLab,
  }) {
    final userMap = raw['user'] is Map
        ? Map<String, dynamic>.from(raw['user'] as Map)
        : const <String, dynamic>{};

    final idStr = (raw['id'] ?? '').toString();
    final userIdStr = (raw['user_id'] ?? userMap['id'] ?? idStr).toString();
    final nurseIdStr = (raw['nurse_id'] ?? idStr).toString();

    final baseName = (raw['name'] ?? userMap['name'] ?? '').toString();
    final fee =
        (raw['visit_fee'] as num?)?.toDouble() ??
        (raw['fee'] as num?)?.toDouble() ??
        15000.0;

    return <String, dynamic>{
      ...raw,
      'id': idStr,
      'user_id': userIdStr,
      if (!isLab) 'nurse_id': nurseIdStr,
      'name': baseName,
      'name_ku': raw['name_ku'] ?? raw['name_ckb'] ?? userMap['name_ku'] ?? baseName,
      'name_ckb': raw['name_ckb'] ?? raw['name_ku'] ?? userMap['name_ckb'] ?? baseName,
      'name_kmr': raw['name_kmr'] ?? userMap['name_kmr'] ?? baseName,
      'name_ar': raw['name_ar'] ?? userMap['name_ar'] ?? baseName,
      'name_en': raw['name_en'] ?? userMap['name_en'] ?? baseName,
      'city': raw['city'] ?? raw['location'] ?? '',
      'rating': (raw['rating'] as num?)?.toDouble() ?? 5.0,
      'fee': fee,
      'visit_fee': fee,
      'image': raw['image'] ?? raw['profile_image'] ?? raw['image_path'],
      if (!isLab)
        'service_type': NursingServiceTypes.normalizeServiceType(
          raw['service_type'],
        ),
    };
  }

  /// Resolves a provider's localized display name for UI and cart metadata.
  static String displayName(BuildContext context, Map<String, dynamic> provider) {
    final userObj = provider['user'] is Map ? provider['user'] as Map : provider;
    final localized = context.localizedField(
      userObj,
      'name',
      fallback: (provider['name'] ?? '').toString(),
    );
    return localized.isNotEmpty
        ? localized
        : (provider['name'] ?? '').toString();
  }

  /// Resolves a provider's localized specialty/subtitle.
  static String displaySpecialty(
    BuildContext context,
    Map<String, dynamic> provider, {
    required bool isLab,
  }) {
    final fallback = isLab
        ? 'rx_medical_lab_default'.tr()
        : 'nursing_verified_nurse'.tr();
    final spec = context.localizedField(provider, 'specialty', fallback: '');
    if (spec.isNotEmpty) return spec;
    final title = context.localizedField(provider, 'title', fallback: '');
    return title.isNotEmpty ? title : fallback;
  }

  /// Fetches and normalizes providers from the backend (`/labs` or `/nurses`).
  static Future<List<Map<String, dynamic>>> fetchProviders({
    required bool isLab,
  }) async {
    final List<dynamic> rawList = [];

    if (isLab) {
      final res = await ApiClient.get('/labs');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map ? (decoded['labs'] ?? decoded['data'] ?? []) : []);
        if (list is List) {
          rawList.addAll(list);
        }
      }
    } else {
      final nursesRes = await ApiClient.get('/nurses');
      if (nursesRes.statusCode == 200) {
        final decoded = jsonDecode(nursesRes.body);
        if (decoded is Map &&
            decoded['nurses'] is List &&
            (decoded['nurses'] as List).isNotEmpty) {
          rawList.addAll(decoded['nurses'] as List);
        } else if (decoded is Map &&
            decoded['data'] is List &&
            (decoded['data'] as List).isNotEmpty) {
          rawList.addAll(decoded['data'] as List);
        }
      }

      if (rawList.isEmpty) {
        final staffRes = await ApiClient.get('/labs/staff');
        if (staffRes.statusCode == 200) {
          final decoded = jsonDecode(staffRes.body);
          if (decoded is Map &&
              decoded['data'] is List &&
              (decoded['data'] as List).isNotEmpty) {
            rawList.addAll(decoded['data'] as List);
          }
        }
      }
    }

    return rawList
        .whereType<Map>()
        .map(
          (e) => normalizeProvider(
            Map<String, dynamic>.from(e),
            isLab: isLab,
          ),
        )
        .toList();
  }

  /// Filters providers by search query and, for nursing, portal service type / city.
  static List<Map<String, dynamic>> filterProviders(
    List<Map<String, dynamic>> providers, {
    required bool isLab,
    String query = '',
    String serviceType = NursingServiceTypes.all,
    String city = NursingServiceTypes.all,
  }) {
    if (!isLab) {
      return NursingServiceTypes.filterNurses(
        providers,
        query: query,
        selectedServiceType: serviceType,
        selectedCity: city,
      );
    }

    final q = query.toLowerCase().trim();
    if (q.isEmpty) return providers;

    return providers.where((p) {
      final fields = [
        p['name'],
        p['name_en'],
        p['name_ar'],
        p['name_kmr'],
        p['name_ku'],
        p['name_ckb'],
        p['city'],
        p['city_en'],
        p['city_ar'],
        p['city_kmr'],
        p['address'],
        p['specialty'],
      ];
      return fields.any(
        (v) => (v ?? '').toString().toLowerCase().contains(q),
      );
    }).toList();
  }

  /// Uploads a prescription photo to `/upload/prescription` and returns `(url, path)`.
  static Future<({String url, String path})?> uploadPrescriptionImage(
    File imageFile,
  ) async {
    final res = await ApiClient.uploadMultipart(
      '/upload/prescription',
      fileField: 'image',
      filePath: imageFile.path,
    );
    if (res.statusCode == 200 || res.statusCode == 201) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        final rawUrl = decoded['url'] ?? decoded['path'];
        final rawPath = decoded['path'] ?? decoded['url'];
        if (rawUrl != null || rawPath != null) {
          final url = (rawUrl ?? rawPath).toString();
          final path = (rawPath ?? rawUrl).toString();
          return (url: url, path: path);
        }
      }
    }
    return null;
  }

  /// Adds selected AI services (or a direct nursing prescription booking) with
  /// the chosen staff/lab into [CartProvider].
  static void addSelectedToCart({
    required CartProvider cart,
    required bool isLab,
    required List<NurseServiceItem> services,
    required Map<String, dynamic> provider,
    required String uploadedUrl,
    required String uploadedPath,
    required String localeCode,
    required String resolvedStaffName,
    required String resolvedStaffTitle,
    double transportFee = 0.0,
  }) {
    cart.setServiceType(isLab ? 'lab' : 'nursing', extraFee: 0.0);

    // Clear stale staff/prescription entries so CheckoutDetailsScreen binds to
    // the newly chosen nurse or laboratory cleanly.
    cart.removeWhere(
      (item) =>
          item.extraData?['type'] == 'staff' ||
          item.id.startsWith('staff_') ||
          item.extraData?['type'] == 'nursing_prescription' ||
          item.extraData?['nurse_id'] != null,
    );

    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (isLab) {
      final labId = provider['id'];
      final labUserId = provider['user_id'] ?? labId;

      for (final s in services) {
        final tName = s.getLocalizedTitle(localeCode);
        cart.addItem(
          CartItem(
            id: 'rx_lab_${s.id}_$nowMs',
            name: tName,
            price: s.cost,
            quantity: 1,
            extraData: {
              'prescription_url': uploadedUrl,
              'prescription_image': uploadedUrl,
              'prescription_path': uploadedPath,
              'is_prescription': true,
              'service_type': 'lab',
              'lab_id': ?labId,
              if (resolvedStaffName.isNotEmpty) 'lab_name': resolvedStaffName,
              'lab_user_id': ?labUserId,
              'test_id': s.id,
              'test_name': tName,
            },
          ),
        );
      }
      return;
    }

    final staffId = provider['id'];
    final nurseId = provider['nurse_id'] ?? staffId;

    if (services.isEmpty) {
      final fee =
          (provider['visit_fee'] as num?)?.toDouble() ??
          (provider['fee'] as num?)?.toDouble() ??
          15000.0;
      cart.addItem(
        CartItem(
          id: 'prescription_$nowMs',
          name: resolvedStaffName.isNotEmpty
              ? '${'nursing_prescription_order_name'.tr()} ($resolvedStaffName)'
              : 'nursing_prescription_order_name'.tr(),
          price: fee,
          quantity: 1,
          extraData: {
            'type': 'nursing_prescription',
            'service_type': 'nursing',
            'is_prescription': true,
            'prescription_path': uploadedPath,
            'prescription_url': uploadedUrl,
            'prescription_image': uploadedUrl,
            'staff_id': ?staffId,
            'nurse_id': ?nurseId,
            if (resolvedStaffName.isNotEmpty) 'staff_name': resolvedStaffName,
            if (resolvedStaffName.isNotEmpty) 'nurse_name': resolvedStaffName,
            if (resolvedStaffTitle.isNotEmpty) 'staff_title': resolvedStaffTitle,
          },
        ),
      );
      return;
    }

    for (final s in services) {
      final serviceTitle = s.getLocalizedTitle(localeCode);
      cart.addItem(
        CartItem(
          id: 'rx_${s.id}_$nowMs',
          name: resolvedStaffName.isNotEmpty
              ? '$serviceTitle ($resolvedStaffName)'
              : serviceTitle,
          price: s.cost,
          quantity: 1,
          extraData: {
            'type': 'nursing_service',
            'prescription_url': uploadedUrl,
            'prescription_image': uploadedUrl,
            'prescription_path': uploadedPath,
            'is_prescription': true,
            'service_type': 'nursing',
            'transport_fee': transportFee,
            'staff_id': ?staffId,
            'nurse_id': ?nurseId,
            if (resolvedStaffName.isNotEmpty) 'staff_name': resolvedStaffName,
            if (resolvedStaffName.isNotEmpty) 'nurse_name': resolvedStaffName,
            if (resolvedStaffTitle.isNotEmpty) 'staff_title': resolvedStaffTitle,
          },
        ),
      );
    }
  }
}
