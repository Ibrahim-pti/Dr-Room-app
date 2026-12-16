class PharmacyOffer {
  final int id;
  final String title;
  final String? titleKmr;
  final String? titleAr;
  final String? titleEn;
  final String? promoCode;
  final String? description;
  final String? descriptionKmr;
  final String? descriptionAr;
  final String? descriptionEn;
  final double discountPercentage;
  final String? imageUrl;

  PharmacyOffer({
    required this.id,
    required this.title,
    this.titleKmr,
    this.titleAr,
    this.titleEn,
    this.promoCode,
    this.description,
    this.descriptionKmr,
    this.descriptionAr,
    this.descriptionEn,
    required this.discountPercentage,
    this.imageUrl,
  });

  String localizedTitle(String lang) => switch (lang.toLowerCase()) {
        'kmr' when (titleKmr ?? '').trim().isNotEmpty => titleKmr!.trim(),
        'ar' when (titleAr ?? '').trim().isNotEmpty => titleAr!.trim(),
        'en' when (titleEn ?? '').trim().isNotEmpty => titleEn!.trim(),
        _ => title,
      };

  String? localizedDescription(String lang) => switch (lang.toLowerCase()) {
        'kmr' when (descriptionKmr ?? '').trim().isNotEmpty => descriptionKmr!.trim(),
        'ar' when (descriptionAr ?? '').trim().isNotEmpty => descriptionAr!.trim(),
        'en' when (descriptionEn ?? '').trim().isNotEmpty => descriptionEn!.trim(),
        _ => description,
      };

  factory PharmacyOffer.fromJson(Map<String, dynamic> json) {
    return PharmacyOffer(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      title: json['title'] ?? '',
      titleKmr: json['title_kmr'],
      titleAr: json['title_ar'],
      titleEn: json['title_en'],
      promoCode: json['promo_code'],
      description: json['description'],
      descriptionKmr: json['description_kmr'],
      descriptionAr: json['description_ar'],
      descriptionEn: json['description_en'],
      discountPercentage: json['discount_percentage'] != null
          ? double.tryParse(json['discount_percentage'].toString()) ?? 0.0
          : 0.0,
      imageUrl: json['image_url'] ?? json['image_path'],
    );
  }
}