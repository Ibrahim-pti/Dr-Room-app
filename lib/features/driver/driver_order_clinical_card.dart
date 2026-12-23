import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../orders/widgets/visit_report_summary_card.dart';
import '../records/patient_emr_screen.dart';
import 'visit_report_form_sheet.dart';

/// Displays the Patient Health File (EMR) preview + button and Post-Visit
/// Report summary + write/view/edit actions directly inside each order card
/// on the mobile nurse / staff orders screen. Zero BoxShadow.
class DriverOrderClinicalActionsCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final bool isPool;
  final bool isBusy;
  final VoidCallback onReportSaved;

  const DriverOrderClinicalActionsCard({
    super.key,
    required this.order,
    required this.onReportSaved,
    this.isPool = false,
    this.isBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    final patientId = int.tryParse((order['patient_id'] ?? '').toString());
    final rawEmr = order['patient_emr'];
    final Map<String, dynamic>? patientEmr = rawEmr is Map
        ? Map<String, dynamic>.from(rawEmr)
        : null;
    final rawReport = order['visit_report'];
    final Map<String, dynamic>? visitReport = rawReport is Map
        ? Map<String, dynamic>.from(rawReport)
        : null;

    final orderStatus = (order['status'] ?? '').toString().toLowerCase();
    final stage = (order['delivery_status'] ?? 'unassigned')
        .toString()
        .toLowerCase();
    final isCompleted =
        orderStatus == 'completed' || stage == 'delivered';
    final isCancelled =
        orderStatus == 'cancelled' || stage == 'rejected';
    final isNursing = order['is_nursing'] == true;

    final canShowEmrBtn = patientId != null && patientId > 0;
    final canWriteReportNow =
        !isPool &&
        !isCancelled &&
        visitReport == null &&
        (isCompleted || isNursing);
    final hasReport = visitReport != null;

    if (!canShowEmrBtn && !canWriteReportNow && !hasReport) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (patientEmr != null && _hasEmrHighlights(patientEmr)) ...[
          const SizedBox(height: 10),
          _EmrHighlightStrip(emr: patientEmr),
        ],
        if (visitReport != null) ...[
          const SizedBox(height: 10),
          _VisitReportInlinePreview(report: visitReport),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canShowEmrBtn)
              OutlinedButton.icon(
                onPressed: isBusy
                    ? null
                    : () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PatientEmrScreen(
                              patientId: patientId,
                              isReadOnly: true,
                              initialEmr: patientEmr,
                            ),
                          ),
                        );
                      },
                icon: const Icon(Iconsax.health, size: 16),
                label: Text(
                  'driver_patient_emr_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0F766E),
                  backgroundColor: const Color(0xFFF0FDFA),
                  side: BorderSide(
                    color: const Color(0xFF0D9488).withValues(alpha: 0.45),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            if (visitReport != null) ...[
              OutlinedButton.icon(
                onPressed: () {
                  showAppModalBottomSheet<void>(
                    context: context,
                    builder: (_) => AppBottomSheetContainer(
                      backgroundColor: AppColors.getSurface(context),
                      horizontalPadding: 16,
                      topPadding: 12,
                      extraBottomPadding: 20,
                      topRadius: 24,
                      showDragHandle: true,
                      child: SingleChildScrollView(
                        child: VisitReportSummaryCard(
                          report: visitReport,
                          showStaffHeader: true,
                          showPatientName: true,
                        ),
                      ),
                    ),
                  );
                },
                icon: const Icon(Iconsax.clipboard_text, size: 16),
                label: Text(
                  'visit_report_view_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0284C7),
                  backgroundColor: const Color(0xFFF0F9FF),
                  side: BorderSide(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.45),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: isBusy
                    ? null
                    : () => VisitReportFormSheet.show(
                        context,
                        order: order,
                        completeOrder: !isCompleted,
                        initialReport: visitReport,
                        onSubmitted: onReportSaved,
                      ),
                icon: const Icon(Iconsax.edit, size: 15),
                label: Text(
                  'driver_edit_visit_report_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF475569),
                  side: BorderSide(
                    color: AppColors.getBorder(context),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ] else if (canWriteReportNow)
              OutlinedButton.icon(
                onPressed: isBusy
                    ? null
                    : () => VisitReportFormSheet.show(
                        context,
                        order: order,
                        completeOrder: !isCompleted,
                        onSubmitted: onReportSaved,
                      ),
                icon: const Icon(Iconsax.document_text, size: 16),
                label: Text(
                  'driver_write_visit_report_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0284C7),
                  backgroundColor: const Color(0xFFF0F9FF),
                  side: BorderSide(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.45),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  static bool _hasEmrHighlights(Map<String, dynamic> emr) {
    final blood = (emr['blood_type'] ?? '').toString().trim();
    final allergies = (emr['allergies'] as List?) ?? const [];
    final chronic = (emr['chronic_diseases'] as List?) ?? const [];
    final emergency = (emr['emergency_notes'] ?? '').toString().trim();
    return blood.isNotEmpty ||
        allergies.isNotEmpty ||
        chronic.isNotEmpty ||
        emergency.isNotEmpty;
  }
}

class _EmrHighlightStrip extends StatelessWidget {
  final Map<String, dynamic> emr;
  const _EmrHighlightStrip({required this.emr});

  @override
  Widget build(BuildContext context) {
    final blood = (emr['blood_type'] ?? '').toString().trim();
    final allergies = (emr['allergies'] as List? ?? const [])
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final chronic = (emr['chronic_diseases'] as List? ?? const [])
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF0D9488).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Iconsax.health,
                size: 14,
                color: Color(0xFF0F766E),
              ),
              const SizedBox(width: 6),
              Text(
                'driver_patient_emr_summary_title'.tr(),
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F766E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              if (blood.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${'driver_patient_emr_blood_prefix'.tr()}: ',
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFB91C1C),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          blood,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (allergies.isNotEmpty)
                _chip(
                  '${'driver_patient_emr_allergies_prefix'.tr()}: ${allergies.take(2).join('، ')}',
                  const Color(0xFFFEF3C7),
                  const Color(0xFFB45309),
                ),
              if (chronic.isNotEmpty)
                _chip(
                  '${'driver_patient_emr_chronic_prefix'.tr()}: ${chronic.take(2).join('، ')}',
                  const Color(0xFFE0F2FE),
                  const Color(0xFF0369A1),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _VisitReportInlinePreview extends StatelessWidget {
  final Map<String, dynamic> report;
  const _VisitReportInlinePreview({required this.report});

  @override
  Widget build(BuildContext context) {
    final status = (report['execution_status'] ?? 'success').toString();
    final Color statusColor = switch (status) {
      'not_completed' => const Color(0xFFEF4444),
      'partial' => const Color(0xFFF59E0B),
      _ => const Color(0xFF10B981),
    };
    final statusLabel = (report['status_label'] ?? '').toString().trim();
    final bp = (report['blood_pressure'] ?? '').toString().trim();
    final hr = report['heart_rate'];
    final temp = report['temperature'];
    final spo2 = report['oxygen_saturation'];
    final notes = (report['nurse_notes'] ?? '').toString().trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF0EA5E9).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Iconsax.clipboard_tick,
                size: 14,
                color: Color(0xFF0284C7),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'driver_visit_report_inline_title'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0369A1),
                  ),
                ),
              ),
              if (statusLabel.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
            ],
          ),
          if (bp.isNotEmpty || hr != null || temp != null || spo2 != null) ...[
            const SizedBox(height: 6),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (bp.isNotEmpty) _vitalPill('BP $bp'),
                  if (hr != null) _vitalPill('HR $hr'),
                  if (temp != null) _vitalPill('$temp°C'),
                  if (spo2 != null) _vitalPill('SpO2 $spo2%'),
                ],
              ),
            ),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              notes,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11.5,
                color: AppColors.getTextSubtitle(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _vitalPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: const Color(0xFF0EA5E9).withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A),
        ),
      ),
    );
  }
}
