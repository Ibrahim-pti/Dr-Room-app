class Medication {
  final int id;
  final String name;
  final String? nameKmr;
  final String? nameAr;
  final String? nameEn;
  final String? category;
  final String? categoryKmr;
  final String? categoryAr;
  final String? categoryEn;
  final String? description;
  final String? descriptionKmr;
  final String? descriptionAr;
  final String? descriptionEn;
  final double price;
  final double? originalPrice;
  final int? discountPercent;
  final String? badge;
  final String dosageForm;
  final int stock;
  final bool requiresPrescription;
  final String? imageUrl;

  Medication({
    required this.id,
    required this.name,
    this.nameKmr,
    this.nameAr,
    this.nameEn,
    this.category,
    this.categoryKmr,
    this.categoryAr,
    this.categoryEn,
    this.description,
    this.descriptionKmr,
    this.descriptionAr,
    this.descriptionEn,
    required this.price,
    this.originalPrice,
    this.discountPercent,
    this.badge,
    this.dosageForm = 'پاکەت',
    required this.stock,
    this.requiresPrescription = false,
    this.imageUrl,
  });

  String localizedName(String lang) => switch (lang.toLowerCase()) {
        'kmr' when (nameKmr ?? '').trim().isNotEmpty => nameKmr!.trim(),
        'ar' when (nameAr ?? '').trim().isNotEmpty => nameAr!.trim(),
        'en' when (nameEn ?? '').trim().isNotEmpty => nameEn!.trim(),
        _ => name,
      };

  String? localizedCategory(String lang) => switch (lang.toLowerCase()) {
        'kmr' when (categoryKmr ?? '').trim().isNotEmpty => categoryKmr!.trim(),
        'ar' when (categoryAr ?? '').trim().isNotEmpty => categoryAr!.trim(),
        'en' when (categoryEn ?? '').trim().isNotEmpty => categoryEn!.trim(),
        _ => category,
      };

  String? localizedDescription(String lang) => switch (lang.toLowerCase()) {
        'kmr' when (descriptionKmr ?? '').trim().isNotEmpty => descriptionKmr!.trim(),
        'ar' when (descriptionAr ?? '').trim().isNotEmpty => descriptionAr!.trim(),
        'en' when (descriptionEn ?? '').trim().isNotEmpty => descriptionEn!.trim(),
        _ => description,
      };

  bool get isOutOfStock => stock <= 0;
  bool get hasDiscount =>
      (originalPrice != null && originalPrice! > price) ||
      (discountPercent != null && discountPercent! > 0);

  int get calculatedDiscountPercent {
    if (discountPercent != null && discountPercent! > 0) {
      return discountPercent!;
    }
    if (originalPrice != null && originalPrice! > price) {
      return (((originalPrice! - price) / originalPrice!) * 100).round();
    }
    return 0;
  }

  double get effectiveOriginalPrice {
    if (originalPrice != null && originalPrice! > price) {
      return originalPrice!;
    }
    if (discountPercent != null && discountPercent! > 0) {
      return (price / (1 - (discountPercent! / 100.0)));
    }
    return price;
  }

  factory Medication.fromJson(Map<String, dynamic> json) {
    return Medication(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id'].toString()) ?? 0,
      name: json['name'] ?? '',
      nameKmr: json['name_kmr'],
      nameAr: json['name_ar'],
      nameEn: json['name_en'],
      category: json['category'],
      categoryKmr: json['category_kmr'],
      categoryAr: json['category_ar'],
      categoryEn: json['category_en'],
      description: json['description'],
      descriptionKmr: json['description_kmr'],
      descriptionAr: json['description_ar'],
      descriptionEn: json['description_en'],
      price: double.parse(json['price'].toString()),
      originalPrice: json['original_price'] != null
          ? double.tryParse(json['original_price'].toString())
          : null,
      discountPercent: json['discount_percent'] != null
          ? int.tryParse(json['discount_percent'].toString())
          : null,
      badge: json['badge'],
      dosageForm: json['dosage_form'] ?? 'پاکەت',
      stock: json['stock'] is int ? json['stock'] : int.tryParse(json['stock'].toString()) ?? 0,
      requiresPrescription: json['requires_prescription'] == true || json['requires_prescription'] == 1,
      imageUrl: json['image_url'] ?? json['image_path'],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'name_kmr': nameKmr,
        'name_ar': nameAr,
        'name_en': nameEn,
        'category': category,
        'category_kmr': categoryKmr,
        'category_ar': categoryAr,
        'category_en': categoryEn,
        'description': description,
        'description_kmr': descriptionKmr,
        'description_ar': descriptionAr,
        'description_en': descriptionEn,
        'price': price,
        'original_price': originalPrice,
        'discount_percent': discountPercent,
        'badge': badge,
        'dosage_form': dosageForm,
        'stock': stock,
        'requires_prescription': requiresPrescription,
        'image_url': imageUrl,
      };
}