import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/api_client.dart';

class VisitReportSummaryCard extends StatelessWidget {
  final Map<String, dynamic> report;
  final bool showStaffHeader;
  final bool showPatientName;

  const VisitReportSummaryCard({
    super.key,
    required this.report,
    this.showStaffHeader = true,
    this.showPatientName = false,
  });

  (String, Color) _statusStyle(String? status) {
    return switch (status) {
      'success' => (
        'visit_report_status_success'.tr(),
        const Color(0xFF059669),
      ),
      'partial' => (
        'visit_report_status_partial'.tr(),
        const Color(0xFFD97706),
      ),
      _ => (
        'visit_report_status_not_completed'.tr(),
        const Color(0xFFEF4444),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final status = (report['execution_status'] ?? 'success').toString();
    final (statusLabel, statusColor) = _statusStyle(status);
    final servicePerformed = (report['service_performed'] ?? '').toString().trim();
    final failureReason = (report['failure_reason'] ?? '').toString().trim();
    final nurseNotes = (report['nurse_notes'] ?? '').toString().trim();
    final staffName = (report['staff_name'] ?? '').toString().trim();
    final patientName = (report['patient_name'] ?? '').toString().trim();
    final orderNumber = (report['order_number'] ?? '#${report['order_id'] ?? ''}').toString();
    final recordedAt = (report['recorded_at_display'] ?? '').toString().trim();

    final bp = (report['blood_pressure'] ?? '').toString().trim();
    final hr = report['heart_rate']?.toString().trim() ?? '';
    final temp = report['temperature']?.toString().trim() ?? '';
    final spo2 = report['oxygen_saturation']?.toString().trim() ?? '';
    final glucose = report['blood_glucose']?.toString().trim() ?? '';

    final vitals = <(String, String, IconData, Color)>[
      if (bp.isNotEmpty)
        ('visit_report_bp_short'.tr(), bp, Iconsax.heart_tick, const Color(0xFFEF4444)),
      if (hr.isNotEmpty)
        ('visit_report_hr_short'.tr(), '$hr bpm', Iconsax.activity, const Color(0xFFEC4899)),
      if (temp.isNotEmpty)
        ('visit_report_temp_short'.tr(), '$temp °C', Iconsax.sun_1, const Color(0xFFF59E0B)),
      if (spo2.isNotEmpty)
        ('visit_report_spo2_short'.tr(), '$spo2%', Iconsax.wind, const Color(0xFF0EA5E9)),
      if (glucose.isNotEmpty)
        ('visit_report_glucose_short'.tr(), '$glucose mg/dL', Iconsax.drop, const Color(0xFF8B5CF6)),
    ];

    final urls = (report['attachment_urls'] as List? ?? [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .map(ApiClient.getImageUrl)
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Iconsax.clipboard_text,
                  size: 18,
                  color: Color(0xFF0EA5E9),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'visit_report_title'.tr(),
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.getTextTitle(context),
                      ),
                    ),
                    if (showStaffHeader && staffName.isNotEmpty)
                      Text(
                        showPatientName && patientName.isNotEmpty
                            ? '$orderNumber • $staffName ← $patientName'
                            : '$orderNumber • $staffName',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11,
                          color: AppColors.getTextSubtitle(context),
                        ),
                      ),
                  ],
                ),
              ),
              if (recordedAt.isNotEmpty)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    recordedAt,
                    style: GoogleFonts.poppins(
                      fontSize: 10.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor.withValues(alpha: 0.28)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
              if (servicePerformed.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.22),
                    ),
                  ),
                  child: Text(
                    servicePerformed,
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF2563EB),
                    ),
                  ),
                ),
            ],
          ),
          if (failureReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.22),
                ),
              ),
              child: Text(
                '${'visit_report_failure_reason'.tr()}: $failureReason',
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  color: Color(0xFFB91C1C),
                ),
              ),
            ),
          ],
          if (vitals.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'visit_report_vitals_title'.tr(),
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: AppColors.getTextTitle(context),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: vitals.map((v) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: v.$4.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: v.$4.withValues(alpha: 0.22)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(v.$3, size: 13, color: v.$4),
                      const SizedBox(width: 5),
                      Text(
                        '${v.$1}: ',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 10.5,
                          color: AppColors.getTextSubtitle(context),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          v.$2,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: v.$4,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          if (nurseNotes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.getBackground(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'visit_report_notes_label'.tr(),
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    nurseNotes,
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.getTextTitle(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (urls.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: urls.map((url) {
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (dCtx) => Dialog(
                        backgroundColor: Colors.black,
                        child: Stack(
                          children: [
                            InteractiveViewer(
                              child: Image.network(url, fit: BoxFit.contain),
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: IconButton(
                                onPressed: () => Navigator.pop(dCtx),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        url,
                        width: 78,
                        height: 78,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 78,
                          height: 78,
                          color: AppColors.getBackground(context),
                          child: const Icon(Iconsax.image, size: 22),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
