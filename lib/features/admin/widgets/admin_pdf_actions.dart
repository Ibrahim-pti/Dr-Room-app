import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:pdf/pdf.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/api_client.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../admin_ui.dart';
import '../services/admin_report_pdf_service.dart';

/// Shared AppBar / header PDF export action buttons for all Admin sections.
///
/// Renders either two compact buttons ([compact] = `false`: Share PDF and
/// Save/Print PDF) matching Analytics & Activity Log, or one compact button
/// ([compact] = `true`) opening a clean 2-action bottom sheet on toolbars that
/// also host an Add button.
class AdminPdfActions extends StatefulWidget {
  final FutureOr<AdminReportPayload> Function() buildPayload;
  final bool enabled;
  final Color accentColor;
  final bool compact;

  const AdminPdfActions({
    super.key,
    required this.buildPayload,
    this.enabled = true,
    this.accentColor = const Color(0xFFEF4444),
    this.compact = false,
  });

  @override
  State<AdminPdfActions> createState() => _AdminPdfActionsState();
}

class _AdminPdfActionsState extends State<AdminPdfActions> {
  static Map<String, dynamic>? _cachedBranding;
  static String? _cachedBrandingLocale;
  bool _isExporting = false;

  Future<Map<String, dynamic>> _loadBranding() async {
    final lang = ApiClient.activeLocale;
    if (_cachedBranding != null && _cachedBrandingLocale == lang) return _cachedBranding!;
    try {
      final res = await ApiClient.get(
        '/admin/report-settings',
      ).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final data = decoded is Map ? decoded['data'] : null;
        if (data is Map) {
          _cachedBranding = Map<String, dynamic>.from(data);
          _cachedBrandingLocale = lang;
          return _cachedBranding!;
        }
      }
    } catch (_) {}
    return const {};
  }

  Future<void> _runExport({required bool share}) async {
    if (_isExporting || !widget.enabled) return;
    setState(() => _isExporting = true);
    try {
      final basePayload = await widget.buildPayload();
      final branding = basePayload.branding.isNotEmpty
          ? basePayload.branding
          : await _loadBranding();
      final payload = basePayload.copyWith(branding: branding);
      if (share) {
        await AdminReportPdfService.share(payload);
      } else {
        await AdminReportPdfService.preview(payload);
      }
    } catch (e) {
      if (mounted) {
        AdminUi.toast(
          context,
          '${'activity_log_pdf_err'.tr()}: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _openExportSheet() {
    if (!widget.enabled || _isExporting) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final surface = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => AppBottomSheetContainer(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        topRadius: 24,
        horizontalPadding: 20,
        topPadding: 14,
        extraBottomPadding: 20,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'admin_pdf_choose_action'.tr(),
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.getTextTitle(ctx),
              ),
            ),
            const SizedBox(height: 14),
            _sheetActionTile(
              ctx,
              icon: Iconsax.document_download,
              title: 'activity_log_pdf_save'.tr(),
              color: const Color(0xFFEF4444),
              bg: surface,
              borderColor: borderColor,
              onTap: () {
                Navigator.pop(ctx);
                _runExport(share: false);
              },
            ),
            const SizedBox(height: 10),
            _sheetActionTile(
              ctx,
              icon: Iconsax.export_1,
              title: 'activity_log_pdf_send'.tr(),
              color: const Color(0xFF2563EB),
              bg: surface,
              borderColor: borderColor,
              onTap: () {
                Navigator.pop(ctx);
                _runExport(share: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetActionTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color color,
    required Color bg,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextTitle(context),
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: AppColors.getTextSubtitle(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBox({
    required IconData icon,
    required Color color,
    required Color bg,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Icon(icon, color: color, size: 17),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isExporting) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (widget.compact) {
      return IconButton(
        tooltip: 'admin_pdf_report'.tr(),
        onPressed: widget.enabled ? _openExportSheet : null,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        icon: _iconBox(
          icon: Iconsax.document_download,
          color: const Color(0xFFEF4444),
          bg: const Color(0xFFEF4444).withValues(alpha: 0.1),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'activity_log_pdf_send'.tr(),
          onPressed: widget.enabled ? () => _runExport(share: true) : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          icon: _iconBox(
            icon: Iconsax.export_1,
            color: const Color(0xFF2563EB),
            bg: AppColors.getSurface(context),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'activity_log_pdf_save'.tr(),
          onPressed: widget.enabled ? () => _runExport(share: false) : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          icon: _iconBox(
            icon: Iconsax.document_download,
            color: const Color(0xFFEF4444),
            bg: const Color(0xFFEF4444).withValues(alpha: 0.1),
          ),
        ),
      ],
    );
  }
}

/// Converts a Flutter [Color] into a [PdfColor].
PdfColor adminPdfColor(Color color) => PdfColor.fromInt(color.toARGB32());
