import 'package:dr_room/core/utils/api_client.dart';
import 'package:flutter/material.dart';

import '../utils/currency.dart';
import '../utils/date_format_utils.dart';
import '../utils/time_format_utils.dart';

/// Mirrors the `doctors` table as returned by `GET /api/doctors`.
///
/// The endpoint returns a bare array of Doctor rows with the owning `user`
/// eager-loaded, so the display name lives at `user.name`, not on the row
/// itself. Field names here match the migration exactly — `specialty`,
/// `experience_years`, `total_reviews`, `image_path` — because an earlier
/// version guessed at them and every value came back empty.
class Doctor {
  final int id;
  final int userId;
  final String name;
  final String? nameKmr;
  final String? nameEn;
  final String? nameAr;
  final String specialty;
  final String? specialtyKmr;
  final String? specialtyEn;
  final String? specialtyAr;
  final String bio;
  final String? bioKmr;
  final String? bioEn;
  final String? bioAr;
  final double rating;
  final int totalReviews;
  final double consultationFee;
  final int experienceYears;
  final String phone;
  final List<String> availableDays;

  /// Storage-relative path, e.g. `doctors/abc.jpg`. Use [imageUrl].
  final String? imagePath;

  const Doctor({
    required this.id,
    required this.userId,
    required this.name,
    this.nameKmr,
    this.nameEn,
    this.nameAr,
    required this.specialty,
    this.specialtyKmr,
    this.specialtyEn,
    this.specialtyAr,
    required this.bio,
    this.bioKmr,
    this.bioEn,
    this.bioAr,
    required this.rating,
    required this.totalReviews,
    required this.consultationFee,
    required this.experienceYears,
    required this.phone,
    required this.availableDays,
    this.imagePath,
  });

  factory Doctor.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map ? json['user'] : null;
    return Doctor(
      id: _asInt(json['id']),
      userId: _asInt(json['user_id']),
      name: (user?['name'] ?? json['name'] ?? '') as String,
      nameKmr: (user?['name_kmr'] ?? json['name_kmr']) as String?,
      nameEn: (user?['name_en'] ?? json['name_en']) as String?,
      nameAr: (user?['name_ar'] ?? json['name_ar']) as String?,
      specialty: (json['specialty'] ?? '') as String,
      specialtyKmr: json['specialty_kmr'] as String?,
      specialtyEn: json['specialty_en'] as String?,
      specialtyAr: json['specialty_ar'] as String?,
      bio: (json['bio'] ?? '') as String,
      bioKmr: json['bio_kmr'] as String?,
      bioEn: json['bio_en'] as String?,
      bioAr: json['bio_ar'] as String?,
      rating: _asDouble(json['rating']),
      totalReviews: _asInt(json['total_reviews']),
      consultationFee: _asDouble(json['consultation_fee']),
      experienceYears: _asInt(json['experience_years']),
      phone: (json['phone'] ?? '') as String,
      availableDays: _asStringList(json['available_days']),
      imagePath: json['image_path'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'name_kmr': nameKmr,
    'name_en': nameEn,
    'name_ar': nameAr,
    'specialty': specialty,
    'specialty_kmr': specialtyKmr,
    'specialty_en': specialtyEn,
    'specialty_ar': specialtyAr,
    'bio': bio,
    'bio_kmr': bioKmr,
    'bio_en': bioEn,
    'bio_ar': bioAr,
    'rating': rating,
    'total_reviews': totalReviews,
    'consultation_fee': consultationFee,
    'experience_years': experienceYears,
    'phone': phone,
    'available_days': availableDays,
    'image_path': imagePath,
  };

  /// Localized name based on active locale
  String localizedName(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    if (lang == 'kmr' && nameKmr != null && nameKmr!.trim().isNotEmpty) return nameKmr!.trim();
    if (lang == 'en' && nameEn != null && nameEn!.trim().isNotEmpty) return nameEn!.trim();
    if (lang == 'ar' && nameAr != null && nameAr!.trim().isNotEmpty) return nameAr!.trim();
    return name;
  }

  /// Localized specialty based on active locale
  String localizedSpecialty(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    if (lang == 'kmr' && specialtyKmr != null && specialtyKmr!.trim().isNotEmpty) return specialtyKmr!.trim();
    if (lang == 'en' && specialtyEn != null && specialtyEn!.trim().isNotEmpty) return specialtyEn!.trim();
    if (lang == 'ar' && specialtyAr != null && specialtyAr!.trim().isNotEmpty) return specialtyAr!.trim();
    return specialty;
  }

  /// Localized bio based on active locale
  String localizedBio(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    if (lang == 'kmr' && bioKmr != null && bioKmr!.trim().isNotEmpty) return bioKmr!.trim();
    if (lang == 'en' && bioEn != null && bioEn!.trim().isNotEmpty) return bioEn!.trim();
    if (lang == 'ar' && bioAr != null && bioAr!.trim().isNotEmpty) return bioAr!.trim();
    return bio;
  }

  /// Absolute URL for the profile photo, or null when none is set.
  String? get imageUrl => (imagePath == null || imagePath!.isEmpty)
      ? null
      : ApiClient.getImageUrl(imagePath!);

  String get formattedFee => Currency.format(consultationFee);

}

/// Mirrors the `appointments` table.
///
/// The schema stores a single `appointment_date` datetime — there is no
/// separate slot date and time, and no slot table — plus `fee`, `type`,
/// `notes` and `status`.
class Appointment {
  final int id;
  final int doctorId;
  final int patientId;
  final DateTime appointmentDate;
  final double fee;
  final AppointmentType type;
  final String? notes;
  final AppointmentStatus status;

  /// Present when the API eager-loads `doctor.user`.
  final String doctorName;
  final String? doctorNameKmr;
  final String? doctorNameAr;
  final String? doctorNameEn;
  final String doctorSpecialty;
  final String? doctorSpecialtyKmr;
  final String? doctorSpecialtyAr;
  final String? doctorSpecialtyEn;
  final String? doctorImagePath;

  const Appointment({
    required this.id,
    required this.doctorId,
    required this.patientId,
    required this.appointmentDate,
    required this.fee,
    required this.type,
    this.notes,
    required this.status,
    required this.doctorName,
    this.doctorNameKmr,
    this.doctorNameAr,
    this.doctorNameEn,
    required this.doctorSpecialty,
    this.doctorSpecialtyKmr,
    this.doctorSpecialtyAr,
    this.doctorSpecialtyEn,
    this.doctorImagePath,
  });

  factory Appointment.fromJson(Map<String, dynamic> json) {
    final doctor = json['doctor'] as Map<String, dynamic>?;
    final docUser = doctor?['user'] as Map<String, dynamic>?;

    return Appointment(
      id: _asInt(json['id']),
      doctorId: _asInt(json['doctor_id']),
      patientId: _asInt(json['patient_id']),
      appointmentDate: _asDate(json['appointment_date']),
      fee: _asDouble(json['fee']),
      type: AppointmentType.fromApi(json['type'] as String?),
      notes: json['notes'] as String?,
      status: AppointmentStatus.fromApi(json['status'] as String?),
      doctorName: (docUser?['name'] ?? doctor?['name'] ?? '') as String,
      doctorNameKmr: (docUser?['name_kmr'] ?? doctor?['name_kmr']) as String?,
      doctorNameAr: (docUser?['name_ar'] ?? doctor?['name_ar']) as String?,
      doctorNameEn: (docUser?['name_en'] ?? doctor?['name_en']) as String?,
      doctorSpecialty: (doctor?['specialty'] ?? '') as String,
      doctorSpecialtyKmr: doctor?['specialty_kmr'] as String?,
      doctorSpecialtyAr: doctor?['specialty_ar'] as String?,
      doctorSpecialtyEn: doctor?['specialty_en'] as String?,
      doctorImagePath: doctor?['image_path'] as String?,
    );
  }

  String localizedDoctorName(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    if (lang == 'kmr' && doctorNameKmr != null && doctorNameKmr!.trim().isNotEmpty) return doctorNameKmr!.trim();
    if (lang == 'ar' && doctorNameAr != null && doctorNameAr!.trim().isNotEmpty) return doctorNameAr!.trim();
    if (lang == 'en' && doctorNameEn != null && doctorNameEn!.trim().isNotEmpty) return doctorNameEn!.trim();
    return doctorName;
  }

  String localizedDoctorSpecialty(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    if (lang == 'kmr' && doctorSpecialtyKmr != null && doctorSpecialtyKmr!.trim().isNotEmpty) return doctorSpecialtyKmr!.trim();
    if (lang == 'ar' && doctorSpecialtyAr != null && doctorSpecialtyAr!.trim().isNotEmpty) return doctorSpecialtyAr!.trim();
    if (lang == 'en' && doctorSpecialtyEn != null && doctorSpecialtyEn!.trim().isNotEmpty) return doctorSpecialtyEn!.trim();
    return doctorSpecialty;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'doctor_id': doctorId,
    'patient_id': patientId,
    'appointment_date': appointmentDate.toIso8601String(),
    'fee': fee,
    'type': type.apiValue,
    'notes': notes,
    'status': status.apiValue,
    'doctor': {
      'specialty': doctorSpecialty,
      'image_path': doctorImagePath,
      'user': {'name': doctorName},
    },
  };

  String? get doctorImageUrl =>
      (doctorImagePath == null || doctorImagePath!.isEmpty)
      ? null
      : ApiClient.getImageUrl(doctorImagePath!);

  String formattedDateFor(String localeCode) =>
      DateFormatUtils.formatShortDate(appointmentDate, localeCode: localeCode);

  String formattedTimeFor(String localeCode) =>
      TimeFormatUtils.format12HourMinute(
        appointmentDate.hour,
        appointmentDate.minute,
        localeCode: localeCode,
      );

  String formattedDateTimeFor(String localeCode) =>
      '${formattedDateFor(localeCode)} • ${formattedTimeFor(localeCode)}';

  String get formattedDate => formattedDateFor(ApiClient.activeLocale);
  String get formattedTime => formattedTimeFor(ApiClient.activeLocale);
  String get formattedDateTime => formattedDateTimeFor(ApiClient.activeLocale);
  String get formattedFee => Currency.format(fee);

  bool get isUpcoming => appointmentDate.isAfter(DateTime.now());

  /// The API refuses to cancel a completed appointment; mirror that here so
  /// the button is hidden rather than failing with a 422.
  bool get canCancel =>
      status != AppointmentStatus.completed &&
      status != AppointmentStatus.cancelled &&
      isUpcoming;
}

/// `appointments.type` — the API validates `in:in_person,online`.
enum AppointmentType {
  inPerson('in_person'),
  online('online');

  const AppointmentType(this.apiValue);
  final String apiValue;

  static AppointmentType fromApi(String? value) => AppointmentType.values
      .firstWhere((t) => t.apiValue == value, orElse: () => inPerson);

  String get displayName => switch (this) {
    AppointmentType.inPerson => 'In person',
    AppointmentType.online => 'Online',
  };

  String get kurdiName => switch (this) {
    AppointmentType.inPerson => 'سەردانی نۆرینگە',
    AppointmentType.online => 'ڕاوێژی ئۆنلاین',
  };

  String localizedName(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    return switch (lang) {
      'en' => displayName,
      'ar' => switch (this) {
        AppointmentType.inPerson => 'زيارة العيادة',
        AppointmentType.online => 'استشارة عبر الإنترنت',
      },
      'kmr' => switch (this) {
        AppointmentType.inPerson => 'سەرەدانا نۆڕینگەهێ',
        AppointmentType.online => 'ڕاوێژا ئۆنلاین',
      },
      _ => kurdiName,
    };
  }
}

/// `appointments.status` — the API validates
/// `in:pending,confirmed,cancelled,completed`. Note the British spelling of
/// "cancelled"; the backend is the source of truth for these strings.
enum AppointmentStatus {
  pending('pending'),
  confirmed('confirmed'),
  cancelled('cancelled'),
  completed('completed');

  const AppointmentStatus(this.apiValue);
  final String apiValue;

  static AppointmentStatus fromApi(String? value) => AppointmentStatus.values
      .firstWhere((s) => s.apiValue == value, orElse: () => pending);

  String get displayName => switch (this) {
    AppointmentStatus.pending => 'Pending',
    AppointmentStatus.confirmed => 'Confirmed',
    AppointmentStatus.cancelled => 'Cancelled',
    AppointmentStatus.completed => 'Completed',
  };

  String get kurdiName => switch (this) {
    AppointmentStatus.pending => 'چاوەڕوانکراو',
    AppointmentStatus.confirmed => 'پەسەندکراو',
    AppointmentStatus.cancelled => 'هەڵوەشاوە',
    AppointmentStatus.completed => 'تەواوکراو',
  };

  String localizedName(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    return switch (lang) {
      'en' => displayName,
      'ar' => switch (this) {
        AppointmentStatus.pending => 'قيد الانتظار',
        AppointmentStatus.confirmed => 'مؤكد',
        AppointmentStatus.cancelled => 'ملغي',
        AppointmentStatus.completed => 'مكتمل',
      },
      'kmr' => switch (this) {
        AppointmentStatus.pending => 'ل هێڤیێ',
        AppointmentStatus.confirmed => 'پەسەندکری',
        AppointmentStatus.cancelled => 'هەڵوەشاندی',
        AppointmentStatus.completed => 'تمام بوو',
      },
      _ => kurdiName,
    };
  }

  Color get color => switch (this) {
    AppointmentStatus.pending => const Color(0xFFF39C12),
    AppointmentStatus.confirmed => const Color(0xFF2E86DE),
    AppointmentStatus.cancelled => const Color(0xFFEF4444),
    AppointmentStatus.completed => const Color(0xFF27AE60),
  };
}

// ── Coercion helpers ────────────────────────────────────────────────────────
// Laravel serialises decimals as strings ("50.00") and ids can arrive as
// either int or string depending on the driver, so parse defensively.

int _asInt(dynamic value) => switch (value) {
  int v => v,
  num v => v.toInt(),
  String v => int.tryParse(v) ?? 0,
  _ => 0,
};

double _asDouble(dynamic value) => switch (value) {
  double v => v,
  num v => v.toDouble(),
  String v => double.tryParse(v) ?? 0,
  _ => 0,
};

DateTime _asDate(dynamic value) => value is String
    ? (DateTime.tryParse(value) ?? DateTime.now())
    : DateTime.now();

List<String> _asStringList(dynamic value) => switch (value) {
  List v => v.map((e) => e.toString()).toList(),
  String v when v.isNotEmpty => [v],
  _ => <String>[],
};