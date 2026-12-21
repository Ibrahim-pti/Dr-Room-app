import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:provider/provider.dart';

import '../../core/providers/favorite_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/localization_extensions.dart';
import '../lab/lab_details_screen.dart';
import '../nursing/nurse_details_screen.dart';
import '../nursing/nursing_service_types.dart';

class FavoriteDoctorsScreen extends StatefulWidget {
  const FavoriteDoctorsScreen({super.key});

  @override
  State<FavoriteDoctorsScreen> createState() => _FavoriteDoctorsScreenState();
}

class _FavoriteDoctorsScreenState extends State<FavoriteDoctorsScreen> {
  String _selectedFilter = 'all'; // 'all', 'nurse', 'lab'

  String _resolveDisplayName(
    BuildContext context,
    Map<String, dynamic> item,
    String type,
  ) {
    final localized = context.localizedField(item, 'name');
    if (localized.isNotEmpty) return localized;

    final user = item['user'];
    if (user is Map) {
      final uMap = Map<String, dynamic>.from(user);
      final uName = context.localizedField(uMap, 'name');
      if (uName.isNotEmpty) return uName;
    }

    final raw = (item['name'] ?? '').toString().trim();
    if (raw.isNotEmpty) return raw;
    return type == 'lab' ? 'favorites_badge_lab'.tr() : 'favorites_badge_nurse'.tr();
  }

  String _resolveSubtitle(
    BuildContext context,
    Map<String, dynamic> item,
    String type,
  ) {
    final lang = context.locale.languageCode;
    if (type == 'nurse') {
      final spec = context.localizedField(item, 'specialty');
      if (spec.isNotEmpty) return spec;
      final svc = NursingServiceTypes.label(
        item['service_type']?.toString(),
        localeCode: lang,
      );
      if (svc.isNotEmpty) return svc;
    } else {
      final city = (item['city'] ?? item['location'] ?? '').toString().trim();
      if (city.isNotEmpty) {
        return NursingServiceTypes.cityDisplayName(city, localeCode: lang);
      }
    }
    final fallbackCity = (item['city'] ?? '').toString().trim();
    return fallbackCity.isNotEmpty
        ? NursingServiceTypes.cityDisplayName(fallbackCity, localeCode: lang)
        : '';
  }

  String _resolveImageUrl(Map<String, dynamic> item) {
    final raw = (item['image_path'] ??
            item['profile_image'] ??
            item['image'] ??
            item['avatar'] ??
            '')
        .toString()
        .trim();
    if (raw.isEmpty) return '';
    return ApiClient.getImageUrl(raw);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.getBackground(context);
    final surface = AppColors.getSurface(context);
    final border = AppColors.getBorder(context);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: Text(
          'favorite_doctors'.tr(),
          style: TextStyle(
            fontFamily: 'Rabar',
            color: AppColors.getTextTitle(context),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: Center(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: AppColors.getTextTitle(context),
                  size: 16,
                ),
              ),
            ),
          ),
        ),
      ),
      body: Consumer<FavoriteProvider>(
        builder: (context, favoriteProvider, child) {
          final allFavorites = favoriteProvider.favoriteNursesAndLabs;
          final nursesCount = favoriteProvider.favoriteNurses.length;
          final labsCount = favoriteProvider.favoriteLabs.length;

          final visibleFavorites = switch (_selectedFilter) {
            'nurse' => favoriteProvider.favoriteNurses,
            'lab' => favoriteProvider.favoriteLabs,
            _ => allFavorites,
          };

          if (allFavorites.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Iconsax.heart_slash,
                        size: 48,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'no_favorites_yet'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        color: AppColors.getTextTitle(context),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'favorite_doctors_desc'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        color: AppColors.getTextSubtitle(context),
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ).animate().fadeIn().slideY(begin: 0.12, end: 0),
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip(
                          keyName: 'all',
                          label:
                              '${'favorites_filter_all'.tr()} (${allFavorites.length})',
                          isDark: isDark,
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          keyName: 'nurse',
                          label:
                              '${'favorites_filter_nurses'.tr()} ($nursesCount)',
                          isDark: isDark,
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          keyName: 'lab',
                          label: '${'favorites_filter_labs'.tr()} ($labsCount)',
                          isDark: isDark,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: visibleFavorites.isEmpty
                    ? Center(
                        child: Text(
                          'no_favorites'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            color: AppColors.getTextSubtitle(context),
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        itemCount: visibleFavorites.length,
                        itemBuilder: (context, index) {
                          final item = visibleFavorites[index];
                          final type = FavoriteProvider.resolvedType(item);
                          final isNurse = type == 'nurse';
                          final accentColor = isNurse
                              ? const Color(0xFF0D9488)
                              : const Color(0xFF2563EB);
                          final name = _resolveDisplayName(context, item, type);
                          final subtitle = _resolveSubtitle(context, item, type);
                          final imageUrl = _resolveImageUrl(item);

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => isNurse
                                          ? NurseDetailsScreen(
                                              nurse: Map<String, dynamic>.from(
                                                item,
                                              ),
                                            )
                                          : LabDetailsScreen(
                                              lab: Map<String, dynamic>.from(
                                                item,
                                              ),
                                            ),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: surface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: border),
                                  ),
                                  child: Row(
                                    children: [
                                      _buildAvatar(
                                        imageUrl: imageUrl,
                                        isNurse: isNurse,
                                        accentColor: accentColor,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: accentColor.withValues(
                                                  alpha: 0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                isNurse
                                                    ? 'favorites_badge_nurse'
                                                        .tr()
                                                    : 'favorites_badge_lab'
                                                        .tr(),
                                                style: TextStyle(
                                                  fontFamily: 'Rabar',
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: accentColor,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 5),
                                            Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Rabar',
                                                color: AppColors.getTextTitle(
                                                  context,
                                                ),
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            if (subtitle.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                subtitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'Rabar',
                                                  color: AppColors
                                                      .getTextSubtitle(context),
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.favorite_rounded,
                                          color: Color(0xFFEF4444),
                                        ),
                                        onPressed: () {
                                          favoriteProvider.toggleFavorite(
                                            item,
                                            type: type,
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ).animate(delay: (50 * index).ms).fadeIn(),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFilterChip({
    required String keyName,
    required String label,
    required bool isDark,
  }) {
    final selected = _selectedFilter == keyName;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = keyName),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF2563EB)
              : AppColors.getSurface(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : AppColors.getBorder(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: selected
                ? Colors.white
                : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar({
    required String imageUrl,
    required bool isNurse,
    required Color accentColor,
  }) {
    final fallback = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        isNurse ? Iconsax.health : Iconsax.hospital,
        color: accentColor,
        size: 26,
      ),
    );

    if (imageUrl.isEmpty) return fallback;
    if (imageUrl.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.network(
          imageUrl,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    if (imageUrl.startsWith('assets/')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.asset(
          imageUrl,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    return fallback;
  }
}
