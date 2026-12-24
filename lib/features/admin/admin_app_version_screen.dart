import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/services/app_version_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';

/// Admin panel screen to manage App Store / Google Play version checks,
/// forced upgrades, store URLs, and automatic live store sync. Zero BoxShadow.
class AdminAppVersionScreen extends StatefulWidget {
  final Map<String, dynamic>? initialData;

  const AdminAppVersionScreen({super.key, this.initialData});

  @override
  State<AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<AdminAppVersionScreen> {
  static const _accent = Color(0xFF0D9488);

  final _latestCtrl = TextEditingController();
  final _minCtrl = TextEditingController();
  final _androidPkgCtrl = TextEditingController();
  final _iosAppIdCtrl = TextEditingController();
  final _androidUrlCtrl = TextEditingController();
  final _iosUrlCtrl = TextEditingController();
  final _titleCkbCtrl = TextEditingController();
  final _msgCkbCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSyncing = false;
  String? _error;

  bool _forceUpdate = false;
  bool _autoStoreCheck = true;
  String? _detectedAndroid;
  String? _detectedIos;
  String? _lastSyncedAt;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _applyData(widget.initialData!);
      _isLoading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _latestCtrl.dispose();
    _minCtrl.dispose();
    _androidPkgCtrl.dispose();
    _iosAppIdCtrl.dispose();
    _androidUrlCtrl.dispose();
    _iosUrlCtrl.dispose();
    _titleCkbCtrl.dispose();
    _msgCkbCtrl.dispose();
    super.dispose();
  }

  void _applyData(Map<String, dynamic> d) {
    _latestCtrl.text = (d['latest_version'] ?? '1.0.6').toString();
    _minCtrl.text = (d['min_required_version'] ?? '1.0.0').toString();
    _forceUpdate = d['force_update'] == true;
    _autoStoreCheck = d['auto_store_check'] != false;
    _androidPkgCtrl.text = (d['android_package_name'] ?? 'com.drroom.app').toString();
    _iosAppIdCtrl.text = (d['ios_app_id'] ?? '').toString();
    _androidUrlCtrl.text = (d['custom_android_store_url'] ?? '').toString();
    _iosUrlCtrl.text = (d['custom_ios_store_url'] ?? '').toString();
    _titleCkbCtrl.text = (d['update_title_ckb'] ?? '').toString();
    _msgCkbCtrl.text = (d['update_message_ckb'] ?? '').toString();
    _detectedAndroid = d['store_detected_android_version']?.toString();
    _detectedIos = d['store_detected_ios_version']?.toString();
    _lastSyncedAt = d['store_last_synced_at']?.toString();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.get('/admin/app-version');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          _applyData(Map<String, dynamic>.from(decoded['data'] as Map));
        }
        setState(() => _isLoading = false);
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final res = await ApiClient.post(
        '/admin/app-version',
        body: {
          'latest_version': _latestCtrl.text.trim(),
          'min_required_version': _minCtrl.text.trim(),
          'force_update': _forceUpdate,
          'auto_store_check': _autoStoreCheck,
          'android_package_name': _androidPkgCtrl.text.trim(),
          'ios_app_id': _iosAppIdCtrl.text.trim(),
          if (_androidUrlCtrl.text.trim().isNotEmpty)
            'android_store_url': _androidUrlCtrl.text.trim(),
          if (_iosUrlCtrl.text.trim().isNotEmpty)
            'ios_store_url': _iosUrlCtrl.text.trim(),
          'update_title_ckb': _titleCkbCtrl.text.trim(),
          'update_message_ckb': _msgCkbCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          setState(
            () => _applyData(Map<String, dynamic>.from(decoded['data'] as Map)),
          );
        }
        AdminUi.toast(context, 'admin_version_saved_toast'.tr());
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _syncFromStores() async {
    setState(() => _isSyncing = true);
    try {
      final res = await ApiClient.post('/admin/app-version/sync-stores');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['data'] is Map) {
          setState(
            () => _applyData(Map<String, dynamic>.from(decoded['data'] as Map)),
          );
        }
        AdminUi.toast(context, 'admin_version_synced_toast'.tr());
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.getSurface(context);
    final border = AppColors.getBorder(context);
    final titleColor = AppColors.getTextTitle(context);
    final subColor = AppColors.getTextSubtitle(context);

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'admin_version_title'.tr(),
        subtitle: 'admin_version_subtitle'.tr(),
        icon: Iconsax.refresh_circle,
        iconColor: _accent,
        iconBackgroundColor: _accent.withValues(alpha: 0.12),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: AdminUi.subtitle),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _load,
                      child: Text('retry'.tr()),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.of(context).padding.bottom + 24,
                ),
                children: [
                  // Current build + store status card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'admin_version_current_build'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 12,
                                      color: subColor,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      'v${AppVersionService.currentAppVersion}',
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: titleColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: (_isSyncing || _isSaving)
                                  ? null
                                  : _syncFromStores,
                              icon: _isSyncing
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Iconsax.refresh, size: 16),
                              label: Text(
                                'admin_version_sync_btn'.tr(),
                                style: const TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _accent,
                                side: BorderSide(
                                  color: _accent.withValues(alpha: 0.45),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _storeChip(
                              'Google Play',
                              _detectedAndroid,
                              isDark,
                              border,
                            ),
                            _storeChip(
                              'App Store',
                              _detectedIos,
                              isDark,
                              border,
                            ),
                          ],
                        ),
                        if (_lastSyncedAt != null &&
                            _lastSyncedAt!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${'admin_version_last_sync'.tr()}: $_lastSyncedAt',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              color: subColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Versions & Switches
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _field(
                                label: 'admin_version_latest_label'.tr(),
                                controller: _latestCtrl,
                                hint: '1.0.7',
                                ltr: true,
                                isDark: isDark,
                                border: border,
                                titleColor: titleColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _field(
                                label: 'admin_version_min_label'.tr(),
                                controller: _minCtrl,
                                hint: '1.0.0',
                                ltr: true,
                                isDark: isDark,
                                border: border,
                                titleColor: titleColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _switchRow(
                          title: 'admin_version_force_label'.tr(),
                          subtitle: 'admin_version_force_sub'.tr(),
                          value: _forceUpdate,
                          activeColor: const Color(0xFFEF4444),
                          onChanged: (v) => setState(() => _forceUpdate = v),
                          titleColor: titleColor,
                          subColor: subColor,
                        ),
                        const SizedBox(height: 8),
                        _switchRow(
                          title: 'admin_version_auto_sync_label'.tr(),
                          subtitle: 'admin_version_auto_sync_sub'.tr(),
                          value: _autoStoreCheck,
                          activeColor: _accent,
                          onChanged: (v) => setState(() => _autoStoreCheck = v),
                          titleColor: titleColor,
                          subColor: subColor,
                        ),
                        const SizedBox(height: 8),
                        _field(
                          label: 'admin_version_android_pkg_label'.tr(),
                          controller: _androidPkgCtrl,
                          hint: 'com.drroom.app',
                          ltr: true,
                          isDark: isDark,
                          border: border,
                          titleColor: titleColor,
                        ),
                        const SizedBox(height: 10),
                        _field(
                          label: 'admin_version_ios_id_label'.tr(),
                          controller: _iosAppIdCtrl,
                          hint: 'App Store Numeric ID',
                          ltr: true,
                          isDark: isDark,
                          border: border,
                          titleColor: titleColor,
                        ),
                        const SizedBox(height: 10),
                        _field(
                          label: 'admin_version_title_ckb_label'.tr(),
                          controller: _titleCkbCtrl,
                          hint: 'وەشانی نوێ بەردەستە',
                          ltr: false,
                          isDark: isDark,
                          border: border,
                          titleColor: titleColor,
                        ),
                        const SizedBox(height: 10),
                        _field(
                          label: 'admin_version_msg_ckb_label'.tr(),
                          controller: _msgCkbCtrl,
                          hint: 'تکایە ئەپەکە نوێبکەرەوە...',
                          ltr: false,
                          maxLines: 3,
                          isDark: isDark,
                          border: border,
                          titleColor: titleColor,
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  AppVersionService.showUpdateDialog(
                                    context,
                                    AppVersionDecision(
                                      currentVersion:
                                          AppVersionService.currentAppVersion,
                                      latestVersion:
                                          _latestCtrl.text.trim().isNotEmpty
                                              ? _latestCtrl.text.trim()
                                              : '1.0.7',
                                      minRequiredVersion: _minCtrl.text.trim(),
                                      isForceUpdate: _forceUpdate,
                                      title: _titleCkbCtrl.text
                                              .trim()
                                              .isNotEmpty
                                          ? _titleCkbCtrl.text.trim()
                                          : 'app_update_default_title'.tr(),
                                      message:
                                          _msgCkbCtrl.text.trim().isNotEmpty
                                              ? _msgCkbCtrl.text.trim()
                                              : 'app_update_default_msg'.tr(),
                                      androidUrl: _androidUrlCtrl.text.trim(),
                                      iosUrl: _iosUrlCtrl.text.trim(),
                                    ),
                                  );
                                },
                                icon: const Icon(Iconsax.eye, size: 17),
                                label: Text(
                                  'admin_version_preview_btn'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _accent,
                                  side: BorderSide(
                                    color: _accent.withValues(alpha: 0.45),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isSaving ? null : _save,
                                icon: _isSaving
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  'admin_version_save_btn'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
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
    );
  }

  Widget _storeChip(String store, String? version, bool isDark, Color border) {
    final hasVer = version != null && version.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: hasVer
            ? _accent.withValues(alpha: 0.1)
            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: hasVer ? _accent.withValues(alpha: 0.35) : border,
        ),
      ),
      child: Text(
        hasVer ? '$store: v$version' : '$store: —',
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: hasVer ? _accent : const Color(0xFF64748B),
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required String hint,
    required bool ltr,
    required bool isDark,
    required Color border,
    required Color titleColor,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 5),
        Directionality(
          textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
          child: TextField(
            controller: controller,
            maxLines: maxLines,
            style: TextStyle(fontSize: 13, color: titleColor),
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: isDark
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide(color: border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide(color: border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: const BorderSide(color: _accent, width: 1.4),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required Color activeColor,
    required ValueChanged<bool> onChanged,
    required Color titleColor,
    required Color subColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  color: subColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Switch.adaptive(
          value: value,
          activeTrackColor: activeColor,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
