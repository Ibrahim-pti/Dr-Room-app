import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/api_client.dart';
import '../../../core/utils/localization_extensions.dart';
import '../../nursing/nurse_list_screen.dart';
import '../../nursing/nurse_details_screen.dart';

class TopNursesSection extends StatelessWidget {
  final List<dynamic> topNurses;

  const TopNursesSection({super.key, required this.topNurses});

  String _serviceTypeLabel(dynamic serviceType) {
    final normalized = (serviceType ?? 'home_nursing').toString().trim();
    switch (normalized) {
      case 'clinic':
        return 'nursing_type_clinic'.tr();
      case 'hospital':
        return 'nursing_type_hospital'.tr();
      case 'home_nursing':
      default:
        return 'nursing_type_home'.tr();
    }
  }

  IconData _serviceTypeIcon(dynamic serviceType) {
    final normalized = (serviceType ?? 'home_nursing').toString().trim();
    switch (normalized) {
      case 'clinic':
        return Iconsax.building;
      case 'hospital':
        return Iconsax.hospital;
      case 'home_nursing':
      default:
        return Iconsax.user;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (topNurses.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final nursesList = topNurses;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Header ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'top_nurses'.tr(),
                style: TextStyle(
                  fontFamily: 'Rabar',
                  color: AppColors.getTextTitle(context),
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const NurseListScreen(),
                    ),
                  );
                },
                child: Text(
                  'see_all'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    color: Color(0xFF3B82F6),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ).animate().fadeIn(delay: 450.ms),

        const SizedBox(height: 12),

        // ── Health Center & Nurse Cards (Real API Data, Zero Shadow) ──
        SizedBox(
          height: 214,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            itemCount: nursesList.length,
            itemBuilder: (context, index) {
              final nurse = nursesList[index];
              final userObj = nurse['user'] is Map ? nurse['user'] : nurse;
              final name = context.localizedField(
                userObj,
                'name',
                fallback: 'nurse'.tr(),
              );
              final specialty = context.localizedField(
                nurse,
                'specialty',
                fallback: context.localizedField(
                  nurse,
                  'bio',
                  fallback: _serviceTypeLabel(nurse['service_type']),
                ),
              );
              final city = context.localizedField(
                nurse,
                'city',
                fallback: context.localizedField(nurse, 'address', fallback: ''),
              );
              final serviceTypeLabel = _serviceTypeLabel(nurse['service_type']);
              final serviceIcon = _serviceTypeIcon(nurse['service_type']);

              final rawRating =
                  double.tryParse(nurse['rating']?.toString() ?? '0') ?? 0.0;
              final rating = rawRating.toStringAsFixed(1);
              final totalReviews =
                  int.tryParse(nurse['total_reviews']?.toString() ?? '0') ?? 0;
              final reviews = '($totalReviews)';

              final rawPath =
                  nurse['image']?.toString() ??
                  nurse['image_path']?.toString() ??
                  nurse['profile_image']?.toString();
              final hasCustomImg =
                  rawPath != null &&
                  rawPath.isNotEmpty &&
                  !rawPath.contains('default');
              final image = hasCustomImg
                  ? (rawPath.startsWith('http') || rawPath.startsWith('assets/')
                        ? rawPath
                        : ApiClient.getImageUrl(rawPath))
                  : '';
              final isNetworkImg = image.startsWith('http');

              final nurseMap = Map<String, dynamic>.from(nurse);

              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => NurseDetailsScreen(nurse: nurseMap),
                    ),
                  );
                },
                child: Container(
                  width: 158,
                  margin: const EdgeInsetsDirectional.only(
                    end: 12,
                    bottom: 5,
                    top: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Top Image Container ──
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(17),
                            ),
                            child: Container(
                              height: 86,
                              width: double.infinity,
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFEFF6FF),
                              child: image.isEmpty
                                  ? Center(
                                      child: Icon(
                                        serviceIcon,
                                        size: 34,
                                        color: const Color(0xFF3B82F6),
                                      ),
                                    )
                                  : (isNetworkImg
                                        ? CachedNetworkImage(
                                            imageUrl: image,
                                            fit: BoxFit.cover,
                                            alignment:
                                                const Alignment(0, -0.4),
                                            errorWidget: (_, _, _) => Center(
                                              child: Icon(
                                                serviceIcon,
                                                size: 34,
                                                color:
                                                    const Color(0xFF3B82F6),
                                              ),
                                            ),
                                          )
                                        : Image.asset(
                                            image,
                                            fit: BoxFit.cover,
                                            alignment:
                                                const Alignment(0, -0.4),
                                          )),
                            ),
                          ),
                          // Facility / Service Type Pill
                          PositionedDirectional(
                            top: 6,
                            start: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                        .withValues(alpha: 0.9)
                                    : Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: Text(
                                serviceTypeLabel,
                                style: const TextStyle(
                                  fontFamily: 'Rabar',
                                  color: Color(0xFF2563EB),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          // Favorite Icon
                          PositionedDirectional(
                            top: 6,
                            end: 6,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.28),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.favorite_border_rounded,
                                color: Colors.white,
                                size: 12,
                              ),
                            ),
                          ),
                        ],
                      ),

                      // ── Content ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              specialty,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                                fontSize: 10,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                if (city.isNotEmpty) ...[
                                  const Icon(
                                    Iconsax.location,
                                    color: Color(0xFF3B82F6),
                                    size: 11,
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      city,
                                      style: TextStyle(
                                        fontFamily: 'Rabar',
                                        color: isDark
                                            ? Colors.white70
                                            : const Color(0xFF475569),
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ] else
                                  const Spacer(),
                                const Icon(
                                  Icons.star_rounded,
                                  color: Color(0xFFF59E0B),
                                  size: 11,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '$rating $reviews',
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    color: Color(0xFFD97706),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            // Action Button (Zero shadow)
                            Container(
                              width: double.infinity,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF3B82F6),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Iconsax.calendar_1,
                                    color: Colors.white,
                                    size: 11,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'request_service'.tr(),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Rabar',
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
                  .animate()
                  .fadeIn(delay: (500 + (index * 60)).ms)
                  .slideX(begin: 0.1, end: 0);
            },
          ),
        ),
      ],
    );
  }
}
