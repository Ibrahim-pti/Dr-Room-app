import 'package:flutter/material.dart';
import 'package:dr_room/core/utils/api_client.dart';
import 'dart:convert';
import 'package:easy_localization/easy_localization.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

/// The statuses the API actually stores on an order, in the order a patient
/// moves through them. Anything the server sends that is not in this list is
/// treated as [OrderStatus.pending] so an unexpected value can never make an
/// order disappear from the list.
enum OrderStatus {
  pending,
  processing,
  completed,
  cancelled;

  static OrderStatus fromApi(String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value == 'processing' ||
        value == 'in_progress' ||
        value == 'on_the_way' ||
        value == 'approved' ||
        value == 'confirmed' ||
        value == 'accepted') {
      return OrderStatus.processing;
    }
    if (value == 'completed' || value == 'done' || value == 'delivered') {
      return OrderStatus.completed;
    }
    if (value == 'cancelled' || value == 'rejected' || value == 'canceled') {
      return OrderStatus.cancelled;
    }
    return OrderStatus.pending;
  }

  /// Translation key — every status already exists in the translation files.
  String get label => name.tr();

  Color get color {
    switch (this) {
      case OrderStatus.pending:
        return const Color(0xFFF59E0B);
      case OrderStatus.processing:
        return const Color(0xFF3B82F6);
      case OrderStatus.completed:
        return const Color(0xFF10B981);
      case OrderStatus.cancelled:
        return const Color(0xFFEF4444);
    }
  }

  /// Whether the patient is still waiting on something. Drives the badge on
  /// the Orders tab and the polling in the details screen.
  bool get isActive =>
      this == OrderStatus.pending || this == OrderStatus.processing;
}

class OrderModel {
  final String id;

  /// Raw `service_type` from the API — 'Lab Tests', 'Nursing Services',
  /// 'pharmacy' … Kept as sent so it survives a round trip unchanged.
  final String serviceType;
  final String? titleCkb;
  final String? titleKmr;
  final String? titleAr;
  final String? titleEn;

  final OrderStatus status;
  final String? statusLabelCkb;
  final String? statusLabelKmr;
  final String? statusLabelAr;
  final String? statusLabelEn;

  final int? estimatedDurationMinutes;
  final DateTime? estimatedReadyAt;
  final String? estimatedDurationLabelCkb;
  final String? estimatedDurationLabelKmr;
  final String? estimatedDurationLabelAr;
  final String? estimatedDurationLabelEn;

  final String? staffReply;
  final DateTime? staffReplyAt;
  final String? staffReplyAtDisplay;
  final String? staffReplyByName;
  final String? staffReplyByNameCkb;
  final String? staffReplyByNameKmr;
  final String? staffReplyByNameAr;
  final String? staffReplyByNameEn;
  final Map<String, dynamic>? visitReport;

  final double price;
  final DateTime date;
  final String? assignedNurseId;
  final String? assignedNurseName;
  final String? assignedNurseNameEn;
  final String? assignedNurseNameAr;
  final String? assignedNurseNameKmr;
  final String? assignedNurseNameCkb;
  final String? assignedNurseAvatar;
  final String? assignedNurseSpecialty;
  final String? assignedNurseSpecialtyEn;
  final String? assignedNurseSpecialtyAr;
  final String? assignedNurseSpecialtyKmr;
  final String? assignedNurseSpecialtyCkb;
  final String? assignedNursePhone;

  final String? assignedPharmacyName;
  final String? assignedPharmacyNameEn;
  final String? assignedPharmacyNameAr;
  final String? assignedPharmacyNameKmr;
  final String? assignedPharmacyAvatar;

  final String? deliveryStatus;
  final String? assignedDriverId;
  final String? driverName;
  final String? driverPhone;
  final String? driverVehicleType;
  final String? driverPlateNumber;
  final double? driverLat;
  final double? driverLng;
  final String? driverLastLocationAt;
  final double? patientLat;
  final double? patientLng;
  final double? pickupLat;
  final double? pickupLng;
  final String? pickupName;

  final String? paymentMethod;
  final List<dynamic>? items;
  final String? prescriptionImage;
  final double? serviceFee;
  final DateTime? scheduledAt;

  /// Set only for orders built locally right after checkout, where the item
  /// names are known and more useful than the generic service name.
  final String? customTitle;

  const OrderModel({
    required this.id,
    required this.serviceType,
    this.titleCkb,
    this.titleKmr,
    this.titleAr,
    this.titleEn,
    required this.status,
    this.statusLabelCkb,
    this.statusLabelKmr,
    this.statusLabelAr,
    this.statusLabelEn,
    this.estimatedDurationMinutes,
    this.estimatedReadyAt,
    this.estimatedDurationLabelCkb,
    this.estimatedDurationLabelKmr,
    this.estimatedDurationLabelAr,
    this.estimatedDurationLabelEn,
    this.staffReply,
    this.staffReplyAt,
    this.staffReplyAtDisplay,
    this.staffReplyByName,
    this.staffReplyByNameCkb,
    this.staffReplyByNameKmr,
    this.staffReplyByNameAr,
    this.staffReplyByNameEn,
    required this.price,
    required this.date,
    this.assignedNurseId,
    this.assignedNurseName,
    this.assignedNurseNameEn,
    this.assignedNurseNameAr,
    this.assignedNurseNameKmr,
    this.assignedNurseNameCkb,
    this.assignedNurseAvatar,
    this.assignedNurseSpecialty,
    this.assignedNurseSpecialtyEn,
    this.assignedNurseSpecialtyAr,
    this.assignedNurseSpecialtyKmr,
    this.assignedNurseSpecialtyCkb,
    this.assignedNursePhone,
    this.assignedPharmacyName,
    this.assignedPharmacyNameEn,
    this.assignedPharmacyNameAr,
    this.assignedPharmacyNameKmr,
    this.assignedPharmacyAvatar,
    this.deliveryStatus,
    this.assignedDriverId,
    this.driverName,
    this.driverPhone,
    this.driverVehicleType,
    this.driverPlateNumber,
    this.driverLat,
    this.driverLng,
    this.driverLastLocationAt,
    this.patientLat,
    this.patientLng,
    this.pickupLat,
    this.pickupLng,
    this.pickupName,
    this.paymentMethod,
    this.items,
    this.prescriptionImage,
    this.serviceFee,
    this.scheduledAt,
    this.customTitle,
    this.visitReport,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final nurse = json['assigned_nurse'] is Map<String, dynamic>
        ? json['assigned_nurse'] as Map<String, dynamic>
        : (json['assigned_nurse'] is Map ? Map<String, dynamic>.from(json['assigned_nurse'] as Map) : null);
    final pharmacy = json['assigned_pharmacy'] is Map<String, dynamic>
        ? json['assigned_pharmacy'] as Map<String, dynamic>
        : (json['assigned_pharmacy'] is Map ? Map<String, dynamic>.from(json['assigned_pharmacy'] as Map) : null);
    final lab = json['assigned_lab'] is Map<String, dynamic>
        ? json['assigned_lab'] as Map<String, dynamic>
        : (json['assigned_lab'] is Map ? Map<String, dynamic>.from(json['assigned_lab'] as Map) : null);
    final driver = json['assigned_driver'] is Map<String, dynamic>
        ? json['assigned_driver'] as Map<String, dynamic>
        : (json['assigned_driver'] is Map ? Map<String, dynamic>.from(json['assigned_driver'] as Map) : null);
    final locDetails = json['location_details'] is Map ? json['location_details'] as Map : null;

    final rawNurseAvatar = nurse?['avatar']?.toString() ??
        nurse?['image_url']?.toString() ??
        nurse?['profile_image']?.toString() ??
        nurse?['avatar_url']?.toString();
    final resolvedNurseAvatar = (rawNurseAvatar != null && rawNurseAvatar.trim().isNotEmpty)
        ? ApiClient.getImageUrl(rawNurseAvatar.trim())
        : null;

    final rawPharmacyAvatar = pharmacy?['avatar']?.toString() ??
        pharmacy?['image_url']?.toString() ??
        pharmacy?['profile_image']?.toString();
    final resolvedPharmacyAvatar = (rawPharmacyAvatar != null && rawPharmacyAvatar.trim().isNotEmpty)
        ? ApiClient.getImageUrl(rawPharmacyAvatar.trim())
        : null;

    final statusLabels = json['status_labels'] is Map ? json['status_labels'] as Map : null;
    final estLabels = json['estimated_duration_labels'] is Map
        ? json['estimated_duration_labels'] as Map
        : null;
    final parsedReadyAt = DateTime.tryParse(json['estimated_ready_at']?.toString() ?? '');
    final remSeconds = int.tryParse(json['estimated_remaining_seconds']?.toString() ?? '');
    final effectiveReadyAt = (remSeconds != null && remSeconds >= 0)
        ? DateTime.now().add(Duration(seconds: remSeconds))
        : parsedReadyAt?.toLocal();

    final patientDetails = json['patient_details'] is Map ? json['patient_details'] as Map : null;
    String? rawPrescription = json['prescription_image']?.toString() ??
        json['prescription_url']?.toString() ??
        patientDetails?['prescription_image']?.toString() ??
        patientDetails?['prescription_url']?.toString();

    if (rawPrescription == null || rawPrescription.isEmpty) {
      final rawItems = json['items'];
      if (rawItems is List) {
        for (final it in rawItems) {
          if (it is Map && it['extra_data'] is Map) {
            final ex = it['extra_data'] as Map;
            final p = ex['prescription_image'] ?? ex['prescription_url'] ?? ex['prescription_path'];
            if (p != null && p.toString().isNotEmpty) {
              rawPrescription = p.toString();
              break;
            }
          }
        }
      }
    }

    final resolvedPrescription = (rawPrescription != null && rawPrescription.trim().isNotEmpty)
        ? ApiClient.getImageUrl(rawPrescription.trim())
        : null;
    final isLabOrder = (json['service_type']?.toString().toLowerCase() ?? '').contains('lab');
    final pickupSource = isLabOrder ? lab : pharmacy;

    return OrderModel(
      id: json['id']?.toString() ?? '',
      serviceType: json['service_type']?.toString() ?? '',
      titleCkb: json['title_ckb']?.toString(),
      titleKmr: json['title_kmr']?.toString(),
      titleAr: json['title_ar']?.toString(),
      titleEn: json['title_en']?.toString(),
      status: OrderStatus.fromApi(json['status']?.toString()),
      statusLabelCkb: statusLabels?['ckb']?.toString() ?? json['status_label']?.toString(),
      statusLabelKmr: statusLabels?['kmr']?.toString(),
      statusLabelAr: statusLabels?['ar']?.toString(),
      statusLabelEn: statusLabels?['en']?.toString(),
      estimatedDurationMinutes: int.tryParse(json['estimated_duration_minutes']?.toString() ?? ''),
      estimatedReadyAt: effectiveReadyAt,
      estimatedDurationLabelCkb: estLabels?['ckb']?.toString() ?? json['estimated_duration_label']?.toString(),
      estimatedDurationLabelKmr: estLabels?['kmr']?.toString(),
      estimatedDurationLabelAr: estLabels?['ar']?.toString(),
      estimatedDurationLabelEn: estLabels?['en']?.toString(),
      staffReply: json['staff_reply']?.toString().trim().isNotEmpty == true
          ? json['staff_reply']?.toString().trim()
          : null,
      staffReplyAt: DateTime.tryParse(json['staff_reply_at']?.toString() ?? '')?.toLocal(),
      staffReplyAtDisplay: json['staff_reply_at_display']?.toString(),
      staffReplyByName: json['staff_reply_by_name']?.toString(),
      staffReplyByNameCkb: json['staff_reply_by_name_ckb']?.toString(),
      staffReplyByNameKmr: json['staff_reply_by_name_kmr']?.toString(),
      staffReplyByNameAr: json['staff_reply_by_name_ar']?.toString(),
      staffReplyByNameEn: json['staff_reply_by_name_en']?.toString(),
      price: double.tryParse(json['total_price']?.toString() ?? '') ?? 0.0,
      date: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      assignedNurseId: nurse?['id']?.toString(),
      assignedNurseName: nurse?['name']?.toString(),
      assignedNurseNameEn: nurse?['name_en']?.toString(),
      assignedNurseNameAr: nurse?['name_ar']?.toString(),
      assignedNurseNameKmr: nurse?['name_kmr']?.toString(),
      assignedNurseNameCkb: nurse?['name_ckb']?.toString(),
      assignedNurseAvatar: resolvedNurseAvatar,
      assignedNurseSpecialty: nurse?['specialty']?.toString(),
      assignedNurseSpecialtyEn: nurse?['specialty_en']?.toString(),
      assignedNurseSpecialtyAr: nurse?['specialty_ar']?.toString(),
      assignedNurseSpecialtyKmr: nurse?['specialty_kmr']?.toString(),
      assignedNurseSpecialtyCkb: nurse?['specialty_ckb']?.toString(),
      assignedNursePhone: nurse?['phone']?.toString(),
      assignedPharmacyName: pharmacy?['name']?.toString(),
      assignedPharmacyNameEn: pharmacy?['name_en']?.toString(),
      assignedPharmacyNameAr: pharmacy?['name_ar']?.toString(),
      assignedPharmacyNameKmr: pharmacy?['name_kmr']?.toString(),
      assignedPharmacyAvatar: resolvedPharmacyAvatar,
      deliveryStatus: json['delivery_status']?.toString(),
      assignedDriverId: driver?['id']?.toString() ?? json['assigned_driver_id']?.toString(),
      driverName: driver?['name']?.toString(),
      driverPhone: driver?['phone']?.toString(),
      driverVehicleType: driver?['vehicle_type']?.toString(),
      driverPlateNumber: driver?['plate_number']?.toString(),
      driverLat: double.tryParse('${driver?['current_lat'] ?? ''}'),
      driverLng: double.tryParse('${driver?['current_lng'] ?? ''}'),
      driverLastLocationAt: driver?['last_location_at']?.toString(),
      patientLat: double.tryParse('${locDetails?['latitude'] ?? locDetails?['lat'] ?? patientDetails?['latitude'] ?? patientDetails?['lat'] ?? ''}'),
      patientLng: double.tryParse('${locDetails?['longitude'] ?? locDetails?['lng'] ?? patientDetails?['longitude'] ?? patientDetails?['lng'] ?? ''}'),
      pickupLat: double.tryParse('${pickupSource?['latitude'] ?? ''}'),
      pickupLng: double.tryParse('${pickupSource?['longitude'] ?? ''}'),
      pickupName: pickupSource?['name']?.toString(),
      paymentMethod: json['payment_method']?.toString(),
      items: json['items'] is List ? json['items'] : null,
      prescriptionImage: resolvedPrescription,
      serviceFee: double.tryParse(json['service_fee']?.toString() ?? ''),
      scheduledAt: DateTime.tryParse(
        (json['scheduled_at_iso'] ?? json['scheduled_at'] ?? '').toString().replaceFirst(' ', 'T'),
      )?.toLocal(),
      visitReport: json['visit_report'] is Map
          ? Map<String, dynamic>.from(json['visit_report'] as Map)
          : null,
    );
  }

  OrderModel copyWith({
    OrderStatus? status,
    String? assignedNurseId,
    String? assignedNurseName,
    String? assignedNurseAvatar,
    String? assignedPharmacyName,
    String? paymentMethod,
    List<dynamic>? items,
    String? prescriptionImage,
    double? serviceFee,
    String? staffReply,
    Map<String, dynamic>? visitReport,
  }) {
    return OrderModel(
      id: id,
      serviceType: serviceType,
      titleCkb: titleCkb,
      titleKmr: titleKmr,
      titleAr: titleAr,
      titleEn: titleEn,
      status: status ?? this.status,
      statusLabelCkb: statusLabelCkb,
      statusLabelKmr: statusLabelKmr,
      statusLabelAr: statusLabelAr,
      statusLabelEn: statusLabelEn,
      estimatedDurationMinutes: estimatedDurationMinutes,
      estimatedReadyAt: estimatedReadyAt,
      estimatedDurationLabelCkb: estimatedDurationLabelCkb,
      estimatedDurationLabelKmr: estimatedDurationLabelKmr,
      estimatedDurationLabelAr: estimatedDurationLabelAr,
      estimatedDurationLabelEn: estimatedDurationLabelEn,
      staffReply: staffReply ?? this.staffReply,
      staffReplyAt: staffReplyAt,
      staffReplyAtDisplay: staffReplyAtDisplay,
      staffReplyByName: staffReplyByName,
      staffReplyByNameCkb: staffReplyByNameCkb,
      staffReplyByNameKmr: staffReplyByNameKmr,
      staffReplyByNameAr: staffReplyByNameAr,
      staffReplyByNameEn: staffReplyByNameEn,
      price: price,
      date: date,
      assignedNurseId: assignedNurseId ?? this.assignedNurseId,
      assignedNurseName: assignedNurseName ?? this.assignedNurseName,
      assignedNurseNameEn: assignedNurseNameEn,
      assignedNurseNameAr: assignedNurseNameAr,
      assignedNurseNameKmr: assignedNurseNameKmr,
      assignedNurseNameCkb: assignedNurseNameCkb,
      assignedNurseAvatar: assignedNurseAvatar ?? this.assignedNurseAvatar,
      assignedNurseSpecialty: assignedNurseSpecialty,
      assignedNurseSpecialtyEn: assignedNurseSpecialtyEn,
      assignedNurseSpecialtyAr: assignedNurseSpecialtyAr,
      assignedNurseSpecialtyKmr: assignedNurseSpecialtyKmr,
      assignedNurseSpecialtyCkb: assignedNurseSpecialtyCkb,
      assignedNursePhone: assignedNursePhone,
      assignedPharmacyName: assignedPharmacyName ?? this.assignedPharmacyName,
      assignedPharmacyNameEn: assignedPharmacyNameEn,
      assignedPharmacyNameAr: assignedPharmacyNameAr,
      assignedPharmacyNameKmr: assignedPharmacyNameKmr,
      assignedPharmacyAvatar: assignedPharmacyAvatar,
      deliveryStatus: deliveryStatus,
      assignedDriverId: assignedDriverId,
      driverName: driverName,
      driverPhone: driverPhone,
      driverVehicleType: driverVehicleType,
      driverPlateNumber: driverPlateNumber,
      driverLat: driverLat,
      driverLng: driverLng,
      driverLastLocationAt: driverLastLocationAt,
      patientLat: patientLat,
      patientLng: patientLng,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      pickupName: pickupName,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      items: items ?? this.items,
      prescriptionImage: prescriptionImage ?? this.prescriptionImage,
      serviceFee: serviceFee ?? this.serviceFee,
      scheduledAt: scheduledAt,
      customTitle: customTitle,
      visitReport: visitReport ?? this.visitReport,
    );
  }

  String get _rawService => serviceType.toLowerCase().trim();
  String get _serviceKey => '$serviceType $customTitle $titleEn $titleCkb $titleAr $titleKmr'.toLowerCase();

  String get _resolvedCategory {
    if (_rawService.contains('lab') ||
        _rawService.contains('تاقیگە') ||
        _rawService.contains('مختبر')) {
      return 'lab';
    }
    if (_rawService.contains('nurs') ||
        _rawService.contains('پەرستار') ||
        _rawService.contains('تمريض')) {
      return 'nursing';
    }
    if (_rawService.contains('pharmac') ||
        _rawService.contains('medic') ||
        _rawService.contains('دەرمان') ||
        _rawService.contains('صيدل')) {
      return 'pharmacy';
    }
    if (_serviceKey.contains('lab') ||
        _serviceKey.contains('تاقیگە') ||
        _serviceKey.contains('مختبر')) {
      return 'lab';
    }
    if (_serviceKey.contains('nurs') ||
        _serviceKey.contains('پەرستار') ||
        _serviceKey.contains('تمريض')) {
      return 'nursing';
    }
    if (assignedPharmacyName != null ||
        _serviceKey.contains('pharmac') ||
        _serviceKey.contains('دەرمان') ||
        _serviceKey.contains('صيدل')) {
      return 'pharmacy';
    }
    if (assignedNurseId != null || assignedNurseName != null) {
      return 'nursing';
    }
    return 'other';
  }

  bool get isLab => _resolvedCategory == 'lab';

  bool get isNursing => _resolvedCategory == 'nursing';

  bool get isPharmacy => _resolvedCategory == 'pharmacy';

  bool get _isLab => isLab;
  bool get _isNursing => isNursing;
  bool get _isPharmacy => isPharmacy;

  /// Context-aware localized title. Prioritizes the active language from BuildContext.
  String localizedTitle(BuildContext context) {
    if (customTitle != null && customTitle!.isNotEmpty) return customTitle!;
    final lang = context.locale.languageCode.toLowerCase();

    if (lang == 'kmr' && titleKmr != null && titleKmr!.isNotEmpty) return titleKmr!;
    if (lang == 'ar' && titleAr != null && titleAr!.isNotEmpty) return titleAr!;
    if (lang == 'en' && titleEn != null && titleEn!.isNotEmpty) return titleEn!;
    if ((lang == 'ckb' || lang == 'ku') && titleCkb != null && titleCkb!.isNotEmpty) return titleCkb!;

    if (_isLab) return 'lab_tests'.tr();
    if (_isNursing) return 'nursing_services'.tr();
    if (_isPharmacy) return 'pharmacy'.tr();

    return serviceType.isNotEmpty ? serviceType : 'general_service'.tr();
  }

  /// Context-aware localized nurse name.
  String? localizedNurseName(BuildContext context) {
    if (assignedNurseName == null || assignedNurseName!.isEmpty) return null;
    final lang = context.locale.languageCode.toLowerCase();

    if (lang == 'kmr' && assignedNurseNameKmr != null && assignedNurseNameKmr!.isNotEmpty) {
      return assignedNurseNameKmr;
    }
    if (lang == 'ar' && assignedNurseNameAr != null && assignedNurseNameAr!.isNotEmpty) {
      return assignedNurseNameAr;
    }
    if (lang == 'en' && assignedNurseNameEn != null && assignedNurseNameEn!.isNotEmpty) {
      return assignedNurseNameEn;
    }
    if ((lang == 'ckb' || lang == 'ku') && assignedNurseNameCkb != null && assignedNurseNameCkb!.isNotEmpty) {
      return assignedNurseNameCkb;
    }
    return assignedNurseName;
  }

  /// Context-aware localized nurse specialty.
  String? localizedNurseSpecialty(BuildContext context) {
    if (assignedNurseSpecialty == null || assignedNurseSpecialty!.isEmpty) return null;
    final lang = context.locale.languageCode.toLowerCase();

    if (lang == 'kmr' && assignedNurseSpecialtyKmr != null && assignedNurseSpecialtyKmr!.isNotEmpty) {
      return assignedNurseSpecialtyKmr;
    }
    if (lang == 'ar' && assignedNurseSpecialtyAr != null && assignedNurseSpecialtyAr!.isNotEmpty) {
      return assignedNurseSpecialtyAr;
    }
    if (lang == 'en' && assignedNurseSpecialtyEn != null && assignedNurseSpecialtyEn!.isNotEmpty) {
      return assignedNurseSpecialtyEn;
    }
    if ((lang == 'ckb' || lang == 'ku') && assignedNurseSpecialtyCkb != null && assignedNurseSpecialtyCkb!.isNotEmpty) {
      return assignedNurseSpecialtyCkb;
    }
    return assignedNurseSpecialty;
  }

  /// Context-aware localized pharmacy name.
  String? localizedPharmacyName(BuildContext context) {
    if (assignedPharmacyName == null || assignedPharmacyName!.isEmpty) return null;
    final lang = context.locale.languageCode.toLowerCase();

    if (lang == 'kmr' && assignedPharmacyNameKmr != null && assignedPharmacyNameKmr!.isNotEmpty) {
      return assignedPharmacyNameKmr;
    }
    if (lang == 'ar' && assignedPharmacyNameAr != null && assignedPharmacyNameAr!.isNotEmpty) {
      return assignedPharmacyNameAr;
    }
    if (lang == 'en' && assignedPharmacyNameEn != null && assignedPharmacyNameEn!.isNotEmpty) {
      return assignedPharmacyNameEn;
    }
    return assignedPharmacyName;
  }

  /// Fallback title when no BuildContext is available.
  String get title {
    if (customTitle != null && customTitle!.isNotEmpty) return customTitle!;

    if (_isLab) return 'lab_tests'.tr();
    if (_isNursing) return 'nursing_services'.tr();
    if (_isPharmacy) return 'pharmacy'.tr();

    final activeLang = Intl.getCurrentLocale().toLowerCase();
    if (activeLang.startsWith('kmr') && titleKmr != null && titleKmr!.isNotEmpty) return titleKmr!;
    if (activeLang.startsWith('ar') && titleAr != null && titleAr!.isNotEmpty) return titleAr!;
    if (activeLang.startsWith('en') && titleEn != null && titleEn!.isNotEmpty) return titleEn!;
    if (titleCkb != null && titleCkb!.isNotEmpty) return titleCkb!;

    return serviceType.isNotEmpty ? serviceType : 'general_service'.tr();
  }

  IconData get icon {
    if (_isLab) return Iconsax.d_cube_scan;
    if (_isNursing) return Iconsax.health;
    if (_isPharmacy) return Iconsax.shop;
    return Iconsax.box;
  }

  Color get iconColor {
    if (_isLab) return const Color(0xFF8B5CF6);
    if (_isNursing) return const Color(0xFF10B981);
    if (_isPharmacy) return const Color(0xFF3B82F6);
    return const Color(0xFF64748B);
  }

  Color get statusColor => status.color;
  String get statusLabel => status.label;

  String localizedStatusLabel(BuildContext context) {
    final lang = context.locale.languageCode.toLowerCase();
    if (lang == 'kmr' &&
        statusLabelKmr != null &&
        statusLabelKmr!.trim().isNotEmpty) {
      return statusLabelKmr!.trim();
    }
    if (lang == 'ar' &&
        statusLabelAr != null &&
        statusLabelAr!.trim().isNotEmpty) {
      return statusLabelAr!.trim();
    }
    if (lang == 'en' &&
        statusLabelEn != null &&
        statusLabelEn!.trim().isNotEmpty) {
      return statusLabelEn!.trim();
    }
    if ((lang == 'ckb' || lang == 'ku') &&
        statusLabelCkb != null &&
        statusLabelCkb!.trim().isNotEmpty) {
      return statusLabelCkb!.trim();
    }
    return status.label;
  }

  /// Context-aware localized staff reply author name.
  String localizedStaffReplyAuthor(BuildContext context) {
    final lang = context.locale.languageCode.toLowerCase();
    final picked = switch (lang) {
      'kmr' => staffReplyByNameKmr ?? staffReplyByName ?? staffReplyByNameCkb,
      'ar' => staffReplyByNameAr ?? staffReplyByName ?? staffReplyByNameEn,
      'en' => staffReplyByNameEn ?? staffReplyByName,
      _ => staffReplyByNameCkb ?? staffReplyByName,
    };
    if (picked != null && picked.trim().isNotEmpty) {
      return picked.trim();
    }
    return localizedNurseName(context) ?? 'nursing_team_reply_note_title'.tr();
  }

  /// Context-aware localized estimated processing duration from the lab/provider.
  String? localizedEstimatedDuration(BuildContext context) {
    final lang = context.locale.languageCode.toLowerCase();
    if (lang == 'kmr' &&
        estimatedDurationLabelKmr != null &&
        estimatedDurationLabelKmr!.trim().isNotEmpty) {
      return estimatedDurationLabelKmr!.trim();
    }
    if (lang == 'ar' &&
        estimatedDurationLabelAr != null &&
        estimatedDurationLabelAr!.trim().isNotEmpty) {
      return estimatedDurationLabelAr!.trim();
    }
    if (lang == 'en' &&
        estimatedDurationLabelEn != null &&
        estimatedDurationLabelEn!.trim().isNotEmpty) {
      return estimatedDurationLabelEn!.trim();
    }
    if ((lang == 'ckb' || lang == 'ku') &&
        estimatedDurationLabelCkb != null &&
        estimatedDurationLabelCkb!.trim().isNotEmpty) {
      return estimatedDurationLabelCkb!.trim();
    }

    final fallback = estimatedDurationLabelCkb ??
        estimatedDurationLabelEn ??
        estimatedDurationLabelAr ??
        estimatedDurationLabelKmr;
    if (fallback != null && fallback.trim().isNotEmpty) {
      return fallback.trim();
    }

    final mins = estimatedDurationMinutes;
    if (mins == null || mins <= 0) return null;

    if (mins < 60) {
      if (lang == 'ar') return '$mins دقيقة';
      if (lang == 'en') return '$mins min';
      if (lang == 'kmr') return '$mins خوولەک';
      return '$mins خولەک';
    }
    if (mins >= 1440 && mins % 1440 == 0) {
      final days = mins ~/ 1440;
      if (lang == 'ar') return days == 1 ? 'يوم واحد' : '$days أيام';
      if (lang == 'en') return days == 1 ? '1 day' : '$days days';
      return lang == 'kmr' ? '$days رۆژ' : '$days ڕۆژ';
    }
    final hours = mins ~/ 60;
    final rem = mins % 60;
    if (rem == 0) {
      if (lang == 'ar') return hours == 1 ? 'ساعة واحدة' : '$hours ساعة';
      if (lang == 'en') return hours == 1 ? '1 hr' : '$hours hrs';
      return lang == 'kmr' ? '$hours دەمژمێر' : '$hours کاتژمێر';
    }
    if (lang == 'ar') return '$hours ساعة و $rem دقيقة';
    if (lang == 'en') return '$hours hr $rem min';
    return lang == 'kmr'
        ? '$hours دەمژمێر و $rem خولەک'
        : '$hours کاتژمێر و $rem خولەک';
  }

  /// Real-time remaining countdown text for active orders with an ETA.
  String? localizedRemainingDuration(BuildContext context, {DateTime? now}) {
    if (!status.isActive) return null;
    final target = estimatedReadyAt;
    if (target == null) return null;

    final diff = target.difference(now ?? DateTime.now());
    if (diff.inSeconds <= 0) {
      return 'almost_ready'.tr();
    }

    final lang = context.locale.languageCode.toLowerCase();
    final totalSecs = diff.inSeconds;
    final days = totalSecs ~/ 86400;
    final hours = (totalSecs % 86400) ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;

    if (days > 0) {
      if (lang == 'ar') {
        return hours > 0 ? '$days يوم و $hours ساعة' : '$days يوم';
      }
      if (lang == 'en') {
        return hours > 0 ? '${days}d ${hours}h' : '${days}d';
      }
      final dayLabel = lang == 'kmr' ? '$days رۆژ' : '$days ڕۆژ';
      final hrLabel = lang == 'kmr' ? '$hours دەمژمێر' : '$hours کاتژمێر';
      return hours > 0 ? '$dayLabel و $hrLabel' : dayLabel;
    }

    if (hours > 0) {
      if (lang == 'ar') return '$hours س $mins د $secs ث';
      if (lang == 'en') return '${hours}h ${mins}m ${secs}s';
      final hrLabel = lang == 'kmr' ? '$hours دەمژمێر' : '$hours کاتژمێر';
      return '$hrLabel و $mins خولەک و $secs چرکە';
    }

    if (mins > 0) {
      if (lang == 'ar') return '$mins دقيقة و $secs ثانية';
      if (lang == 'en') return '${mins}m ${secs}s';
      return '$mins خولەک و $secs چرکە';
    }

    if (lang == 'ar') return '$secs ثانية';
    if (lang == 'en') return '${secs}s';
    return '$secs چرکە';
  }
}

class OrderProvider extends ChangeNotifier {
  List<OrderModel> _orders = [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  String? _error;

  List<OrderModel> get orders => _orders;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// True until the first fetch completes, so the screen can tell "still
  /// starting up" apart from "loaded and genuinely empty".
  bool get hasLoadedOnce => _hasLoadedOnce;

  /// Orders the patient is still waiting on — drives the Orders tab badge.
  int get activeOrderCount =>
      _orders.where((order) => order.status.isActive).length;

  Future<void> fetchOrders({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    try {
      final response = await ApiClient.get('/orders');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body)['data'] as List? ?? [];
        _orders = data
            .whereType<Map<String, dynamic>>()
            .map(OrderModel.fromJson)
            .toList();
        _error = null;
      } else if (!silent) {
        _error = 'orders_load_failed'.tr();
      }
    } catch (e) {
      debugPrint('Error fetching orders: $e');
      if (!silent) {
        _error = 'orders_load_failed'.tr();
      }
    }

    if (!silent) {
      _isLoading = false;
    }
    _hasLoadedOnce = true;
    notifyListeners();
  }

  /// Fetch a single order by ID (used when opening from a notification).
  /// Falls back to refreshing the full list if the single endpoint is unavailable.
  Future<OrderModel?> fetchOrderById(String orderId) async {
    final cleanId = orderId.trim();
    if (cleanId.isEmpty) return null;

    for (final existing in _orders) {
      if (existing.id == cleanId) {
        // Trigger a silent background sync on /orders/$cleanId? No, fetch fresh first
        break;
      }
    }

    try {
      final response = await ApiClient.get('/orders/$cleanId');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final raw = decoded is Map<String, dynamic>
            ? (decoded['data'] ?? decoded['order'] ?? decoded)
            : decoded;
        if (raw is Map<String, dynamic>) {
          final order = OrderModel.fromJson(raw);
          final idx = _orders.indexWhere((o) => o.id == order.id);
          if (idx >= 0) {
            final copy = List<OrderModel>.from(_orders);
            copy[idx] = order;
            _orders = copy;
          } else {
            _orders = [order, ..._orders];
          }
          notifyListeners();
          return order;
        }
      }
    } catch (e) {
      debugPrint('Error fetching order #$cleanId: $e');
    }

    for (final existing in _orders) {
      if (existing.id == cleanId) return existing;
    }

    await fetchOrders(silent: true);
    for (final existing in _orders) {
      if (existing.id == cleanId) return existing;
    }
    return null;
  }

  /// Shows the order immediately after checkout instead of waiting for the
  /// next fetch to bring it back from the server.
  Future<void> addOrder(OrderModel order) async {
    _orders = [order, ..._orders];
    notifyListeners();
  }

  void updateOrderStatus(String id, OrderStatus newStatus) {
    _orders = _orders
        .map((order) => order.id == id ? order.copyWith(status: newStatus) : order)
        .toList();
    notifyListeners();
  }

  /// Clears everything on logout so the next patient never sees the previous
  /// patient's orders.
  void clear() {
    _orders = [];
    _error = null;
    _hasLoadedOnce = false;
    notifyListeners();
  }
}