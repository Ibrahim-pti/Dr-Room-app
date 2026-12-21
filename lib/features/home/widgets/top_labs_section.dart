import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/localization_extensions.dart';
import '../../../core/utils/api_client.dart';
import '../../lab/all_labs_screen.dart';
import '../../lab/lab_details_screen.dart';

class TopLabsSection extends StatelessWidget {
  final List<dynamic>? topLabs;

  const TopLabsSection({super.key, this.topLabs});

  @override
  Widget build(BuildContext context) {
    if (topLabs == null || topLabs!.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final labs = topLabs!;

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
                'top_labs'.tr(),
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
                      builder: (context) => const AllLabsScreen(),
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
        ).animate().fadeIn(delay: 550.ms),

        const SizedBox(height: 12),

        // ── Top Labs Horizontal List ──
        SizedBox(
          height: 204,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            itemCount: labs.length,
            itemBuilder: (context, index) {
              final lab = labs[index];
              final name = context.localizedField(
                lab,
                'name',
                fallback: 'cat_lab'.tr(),
              );
              final city = context.localizedField(
                lab,
                'city',
                fallback: context.localizedField(lab, 'address', fallback: ''),
              );
              final location = context.localizedField(
                lab,
                'location',
                fallback: '',
              );
              final locationDisplay =
                  city.isNotEmpty
                      ? (location.isNotEmpty && location != city
                          ? '$city · $location'
                          : city)
                      : location;

              final testsCount =
                  int.tryParse('${lab['tests_count'] ?? 0}') ?? 0;
              final openingHours =
                  (lab['opening_hours'] ?? '').toString().trim();
              final homeCollection = lab['home_sample_collection'] != false;
              final isOpen = lab['is_open'] != false;

              final IconData metaIcon;
              final String metaText;
              if (testsCount > 0) {
                metaIcon = Iconsax.microscope;
                metaText = '$testsCount ${'tests_count'.tr()}';
              } else if (openingHours.isNotEmpty) {
                metaIcon = Iconsax.clock;
                metaText = openingHours;
              } else {
                metaIcon =
                    homeCollection ? Iconsax.home_2 : Iconsax.microscope;
                metaText =
                    homeCollection ? 'home_visit'.tr() : 'cat_lab'.tr();
              }

              final rawRating =
                  double.tryParse(lab['rating']?.toString() ?? '0') ?? 0.0;
              final rating = rawRating.toStringAsFixed(1);
              final rawImage = lab['image'] ?? lab['profile_image'] ?? '';
              final imagePath = ApiClient.getImageUrl(rawImage?.toString());

              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => LabDetailsScreen(lab: lab),
                    ),
                  );
                },
                child: Container(
                  width: 176,
                  margin: const EdgeInsetsDirectional.only(
                    end: 14,
                    bottom: 6,
                    top: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Top Image Section ──
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(17),
                            ),
                            child: Container(
                              height: 96,
                              width: double.infinity,
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF1F5F9),
                              child: imagePath.startsWith('http')
                                  ? Image.network(
                                      imagePath,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Image.asset(
                                        'assets/images/lab1.jpg',
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Image.asset(
                                      imagePath.isNotEmpty
                                          ? imagePath
                                          : 'assets/images/lab1.jpg',
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Image.asset(
                                        'assets/images/lab1.jpg',
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                            ),
                          ),

                          // Top Category Badge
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
                                    ? const Color(0xFF312E81)
                                        .withValues(alpha: 0.92)
                                    : Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF4338CA)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.biotech_rounded,
                                    color: isDark
                                        ? const Color(0xFF818CF8)
                                        : const Color(0xFF6366F1),
                                    size: 11,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'cat_lab'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      color: isDark
                                          ? const Color(0xFF818CF8)
                                          : const Color(0xFF6366F1),
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Rating Badge
                          PositionedDirectional(
                            bottom: 6,
                            end: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                        .withValues(alpha: 0.92)
                                    : Colors.white.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    color: Color(0xFFF59E0B),
                                    size: 12,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    rating,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      // ── Details Section ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Iconsax.location,
                                  color: Color(0xFF3B82F6),
                                  size: 12,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    locationDisplay.isNotEmpty
                                        ? locationDisplay
                                        : 'cat_lab'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF64748B),
                                      fontSize: 11,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  metaIcon,
                                  color: const Color(0xFF3B82F6),
                                  size: 11.5,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    metaText,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (isOpen
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFEF4444))
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isOpen
                                            ? Iconsax.shield_tick
                                            : Iconsax.close_circle,
                                        color: isOpen
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFEF4444),
                                        size: 10,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        (isOpen
                                                ? 'open_status'
                                                : 'closed_status')
                                            .tr(),
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          color: isOpen
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFFEF4444),
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
                  .animate()
                  .fadeIn(delay: (550 + (index * 60)).ms)
                  .slideX(begin: 0.1, end: 0);
            },
          ),
        ),
      ],
    );
  }
}
