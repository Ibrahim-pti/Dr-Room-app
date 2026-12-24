import 'dart:convert';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/dr_room_fonts.dart';
import '../utils/api_client.dart';

class AppVersionDecision {
  final String currentVersion;
  final String latestVersion;
  final String minRequiredVersion;
  final bool isForceUpdate;
  final String title;
  final String message;
  final String androidUrl;
  final String iosUrl;

  const AppVersionDecision({
    required this.currentVersion,
    required this.latestVersion,
    required this.minRequiredVersion,
    required this.isForceUpdate,
    required this.title,
    required this.message,
    required this.androidUrl,
    required this.iosUrl,
  });
}

class AppVersionService {
  static const String currentAppVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.7',
  );
  static const String fallbackAndroidPackage = 'com.drroom.app';
  static const String fallbackWebsiteUrl = 'https://sys.shaqamonline.org';

  static const String _prefAndroidUrl = 'cached_android_store_url_v1';
  static const String _prefIosUrl = 'cached_ios_store_url_v1';

  static bool _isDialogOpen = false;
  static String? _dismissedVersionInSession;

  static bool isVersionLower(String current, String target) {
    try {
      final curParts = current
          .trim()
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();
      final tgtParts = target
          .trim()
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();

      for (int i = 0; i < 3; i++) {
        final c = i < curParts.length ? curParts[i] : 0;
        final t = i < tgtParts.length ? tgtParts[i] : 0;
        if (t > c) return true;
        if (t < c) return false;
      }
    } catch (_) {}
    return false;
  }

  /// Pure evaluation helper used both at runtime and in unit/widget tests.
  static AppVersionDecision? evaluateResponse(
    Map<String, dynamic> data, {
    String currentVersion = currentAppVersion,
  }) {
    final latestVersion =
        (data['latest_version'] ?? currentVersion).toString().trim();
    final minRequired =
        (data['min_required_version'] ?? '1.0.0').toString().trim();
    final flagForce = data['force_update'] == true;

    final belowLatest = isVersionLower(currentVersion, latestVersion);
    final belowMin =
        minRequired.isNotEmpty && isVersionLower(currentVersion, minRequired);

    if (!belowLatest && !belowMin) {
      return null;
    }

    final effectiveLatest = belowLatest ? latestVersion : minRequired;
    final effectiveForce = flagForce || belowMin;

    final rawTitle = (data['update_title'] ?? '').toString().trim();
    final rawMsg = (data['update_message'] ?? '').toString().trim();

    return AppVersionDecision(
      currentVersion: currentVersion,
      latestVersion: effectiveLatest,
      minRequiredVersion: minRequired,
      isForceUpdate: effectiveForce,
      title: rawTitle.isNotEmpty
          ? rawTitle
          : 'app_update_default_title'.tr(),
      message: rawMsg.isNotEmpty ? rawMsg : 'app_update_default_msg'.tr(),
      androidUrl: (data['android_store_url'] ?? '').toString().trim(),
      iosUrl: (data['ios_store_url'] ?? '').toString().trim(),
    );
  }

  static Future<({String androidUrl, String iosUrl})>
      getCachedStoreUrls() async {
    final prefs = await SharedPreferences.getInstance();
    var androidUrl = prefs.getString(_prefAndroidUrl) ?? '';
    var iosUrl = prefs.getString(_prefIosUrl) ?? '';

    if (androidUrl.isEmpty && iosUrl.isEmpty) {
      try {
        final response = await ApiClient.get('/app-version');
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            await _cacheStoreUrls(decoded);
            androidUrl = (decoded['android_store_url'] ?? '').toString().trim();
            iosUrl = (decoded['ios_store_url'] ?? '').toString().trim();
          }
        }
      } catch (_) {}
    }

    return (
      androidUrl: androidUrl.isNotEmpty
          ? androidUrl
          : 'https://play.google.com/store/apps/details?id=$fallbackAndroidPackage',
      iosUrl: iosUrl,
    );
  }

  static Future<void> _cacheStoreUrls(Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final androidUrl = (data['android_store_url'] ?? '').toString().trim();
      final iosUrl = (data['ios_store_url'] ?? '').toString().trim();
      if (androidUrl.isNotEmpty) {
        await prefs.setString(_prefAndroidUrl, androidUrl);
      }
      await prefs.setString(_prefIosUrl, iosUrl);
    } catch (_) {}
  }

  static Future<void> checkAppVersion(BuildContext context) async {
    if (_isDialogOpen) return;

    try {
      final response = await ApiClient.get('/app-version');
      if (response.statusCode != 200) return;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return;
      final data = Map<String, dynamic>.from(decoded);
      await _cacheStoreUrls(data);

      final decision = evaluateResponse(data);
      if (decision == null || !context.mounted) return;

      if (!decision.isForceUpdate &&
          _dismissedVersionInSession == decision.latestVersion) {
        return;
      }

      _isDialogOpen = true;
      try {
        await showUpdateDialog(context, decision);
      } finally {
        _isDialogOpen = false;
      }
    } catch (_) {
      // Ignore network/version check failure gracefully so startup is never blocked
    }
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    AppVersionDecision decision,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: !decision.isForceUpdate,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final isIOS = Theme.of(ctx).platform == TargetPlatform.iOS;

        return PopScope(
          canPop: !decision.isForceUpdate,
          child: AlertDialog(
            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            contentPadding: const EdgeInsets.all(24),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: Color(0xFF0D9488),
                    size: 34,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  decision.title,
                  textAlign: TextAlign.center,
                  style: DrRoomFonts.primary(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D9488).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      'v${decision.currentVersion}  →  v${decision.latestVersion}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  decision.message,
                  textAlign: TextAlign.center,
                  style: DrRoomFonts.primary(
                    fontSize: 13,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                    height: 1.5,
                  ),
                ),
                if (decision.isForceUpdate) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      'app_update_force_notice'.tr(),
                      textAlign: TextAlign.center,
                      style: DrRoomFonts.primary(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () async {
                      final storeUrl = isIOS
                          ? (decision.iosUrl.isNotEmpty
                                ? decision.iosUrl
                                : fallbackWebsiteUrl)
                          : (decision.androidUrl.isNotEmpty
                                ? decision.androidUrl
                                : 'https://play.google.com/store/apps/details?id=$fallbackAndroidPackage');
                      final uri = Uri.parse(storeUrl);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      'app_update_now'.tr(),
                      style: DrRoomFonts.primary(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                if (!decision.isForceUpdate) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      _dismissedVersionInSession = decision.latestVersion;
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      'dd_later'.tr(),
                      style: DrRoomFonts.primary(
                        fontSize: 12.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
