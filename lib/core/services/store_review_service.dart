import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/dr_room_fonts.dart';
import '../widgets/app_bottom_sheet.dart';
import 'app_version_service.dart';

class StoreReviewService {
  static Future<void> openStoreReview([BuildContext? context]) async {
    final isIOS =
        context != null && Theme.of(context).platform == TargetPlatform.iOS;
    final urls = await AppVersionService.getCachedStoreUrls();

    String targetUrl;
    if (isIOS) {
      if (urls.iosUrl.isNotEmpty) {
        final sep = urls.iosUrl.contains('?') ? '&' : '?';
        targetUrl = '${urls.iosUrl}${sep}action=write-review';
      } else {
        targetUrl = AppVersionService.fallbackWebsiteUrl;
      }
    } else {
      targetUrl = urls.androidUrl;
    }

    final uri = Uri.parse(targetUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static void showInAppReviewPrompt(BuildContext context) {
    showAppModalBottomSheet(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AppBottomSheetContainer(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          horizontalPadding: 24,
          topPadding: 14,
          extraBottomPadding: 22,
          showDragHandle: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF3C7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 36),
              ),
              const SizedBox(height: 16),
              Text(
                'rate_app_title'.tr(),
                style: DrRoomFonts.primary(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'rate_app_subtitle'.tr(),
                style: DrRoomFonts.primary(
                  fontSize: 12.5,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 32),
                  );
                }),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    openStoreReview();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: Text(
                    'rate_on_store_btn'.tr(),
                    style: DrRoomFonts.primary(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'دواتر',
                  style: DrRoomFonts.primary(
                    fontSize: 12.5,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
