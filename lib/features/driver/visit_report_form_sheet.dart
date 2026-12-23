import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/image_compress_helper.dart';
import '../../core/widgets/app_bottom_sheet.dart';

class VisitReportFormSheet extends StatefulWidget {
  final Map<String, dynamic> order;
  final VoidCallback onSubmitted;
  final bool completeOrder;
  final Map<String, dynamic>? initialReport;

  const VisitReportFormSheet({
    super.key,
    required this.order,
    required this.onSubmitted,
    this.completeOrder = true,
    this.initialReport,
  });

  static Future<bool> show(
    BuildContext context, {
    required Map<String, dynamic> order,
    required VoidCallback onSubmitted,
    bool completeOrder = true,
    Map<String, dynamic>? initialReport,
  }) async {
    final result = await showAppModalBottomSheet<bool>(
      context: context,
      builder: (_) => VisitReportFormSheet(
        order: order,
        onSubmitted: onSubmitted,
        completeOrder: completeOrder,
        initialReport: initialReport,
      ),
    );
    return result == true;
  }

  @override
  State<VisitReportFormSheet> createState() => _VisitReportFormSheetState();
}

class _VisitReportFormSheetState extends State<VisitReportFormSheet> {
  final _bpCtrl = TextEditingController();
  final _hrCtrl = TextEditingController();
  final _tempCtrl = TextEditingController();
  final _spo2Ctrl = TextEditingController();
  final _glucoseCtrl = TextEditingController();
  late final TextEditingController _serviceCtrl;
  final _failureReasonCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _executionStatus = 'success';
  final List<String> _imagePaths = [];
  bool _submitting = false;
  bool _compressing = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final items = (widget.order['items'] as List? ?? [])
        .whereType<Map>()
        .map((it) => (it['name'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final r = widget.initialReport;
    final initialService = (r?['service_performed'] ?? '').toString().trim();
    final autoService = initialService.isNotEmpty
        ? initialService
        : (items.isNotEmpty
              ? items.join('، ')
              : (widget.order['service_type_label'] ??
                      widget.order['service_type'] ??
                      '')
                  .toString());
    _serviceCtrl = TextEditingController(text: autoService);
    if (r != null) {
      _bpCtrl.text = (r['blood_pressure'] ?? '').toString();
      _hrCtrl.text = r['heart_rate'] != null ? r['heart_rate'].toString() : '';
      _tempCtrl.text =
          r['temperature'] != null ? r['temperature'].toString() : '';
      _spo2Ctrl.text = r['oxygen_saturation'] != null
          ? r['oxygen_saturation'].toString()
          : '';
      _glucoseCtrl.text =
          r['blood_glucose'] != null ? r['blood_glucose'].toString() : '';
      final status = (r['execution_status'] ?? '').toString();
      if (status == 'success' ||
          status == 'partial' ||
          status == 'not_completed') {
        _executionStatus = status;
      }
      _failureReasonCtrl.text = (r['failure_reason'] ?? '').toString();
      _notesCtrl.text = (r['nurse_notes'] ?? '').toString();
    }
  }

  @override
  void dispose() {
    _bpCtrl.dispose();
    _hrCtrl.dispose();
    _tempCtrl.dispose();
    _spo2Ctrl.dispose();
    _glucoseCtrl.dispose();
    _serviceCtrl.dispose();
    _failureReasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_imagePaths.length >= 2) return;
    setState(() => _compressing = true);
    try {
      final path = await ImageCompressHelper.pickAndCompress(source: source);
      if (path != null && mounted) {
        setState(() => _imagePaths.add(path));
      }
    } finally {
      if (mounted) setState(() => _compressing = false);
    }
  }

  Future<void> _submit() async {
    final service = _serviceCtrl.text.trim();
    if (service.isEmpty) {
      setState(() => _errorMsg = 'visit_report_service_required'.tr());
      return;
    }
    if (_executionStatus == 'not_completed' &&
        _failureReasonCtrl.text.trim().isEmpty) {
      setState(() => _errorMsg = 'visit_report_reason_required'.tr());
      return;
    }

    setState(() {
      _submitting = true;
      _errorMsg = null;
    });

    final orderId = widget.order['id'].toString();
    final fields = <String, String>{
      'service_performed': service,
      'execution_status': _executionStatus,
      'complete_order': widget.completeOrder ? '1' : '0',
      if (_bpCtrl.text.trim().isNotEmpty) 'blood_pressure': _bpCtrl.text.trim(),
      if (_hrCtrl.text.trim().isNotEmpty) 'heart_rate': _hrCtrl.text.trim(),
      if (_tempCtrl.text.trim().isNotEmpty) 'temperature': _tempCtrl.text.trim(),
      if (_spo2Ctrl.text.trim().isNotEmpty)
        'oxygen_saturation': _spo2Ctrl.text.trim(),
      if (_glucoseCtrl.text.trim().isNotEmpty)
        'blood_glucose': _glucoseCtrl.text.trim(),
      if (_executionStatus == 'not_completed' &&
          _failureReasonCtrl.text.trim().isNotEmpty)
        'failure_reason': _failureReasonCtrl.text.trim(),
      if (_notesCtrl.text.trim().isNotEmpty) 'nurse_notes': _notesCtrl.text.trim(),
    };

    final files = <String, String>{};
    for (var i = 0; i < _imagePaths.length; i++) {
      files['images[$i]'] = _imagePaths[i];
    }

    try {
      final res = await ApiClient.uploadMultipart(
        '/driver/orders/$orderId/visit-report',
        fields: fields,
        files: files,
      );
      if (!mounted) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        widget.onSubmitted();
        Navigator.pop(context, true);
      } else {
        String msg = 'visit_report_submit_failed'.tr();
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['message'] != null) {
            msg = decoded['message'].toString();
          }
        } catch (_) {}
        setState(() {
          _submitting = false;
          _errorMsg = msg;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMsg = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final patient = widget.order['patient'] as Map? ?? const {};
    final patientName = (patient['name'] ?? '').toString().trim();
    final orderId = widget.order['id'].toString();

    return AppBottomSheetContainer(
      backgroundColor: AppColors.getSurface(context),
      horizontalPadding: 18,
      topPadding: 12,
      extraBottomPadding: 20,
      topRadius: 24,
      showDragHandle: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Iconsax.clipboard_tick,
                      size: 20,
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
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.getTextTitle(context),
                          ),
                        ),
                        Text(
                          '#$orderId • $patientName',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            color: AppColors.getTextSubtitle(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Section 1: Vitals (Optional)
              Text(
                'visit_report_vitals_title'.tr(),
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getTextTitle(context),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bpCtrl,
                      decoration: InputDecoration(
                        labelText: 'visit_report_bp_label'.tr(),
                        hintText: '120/80 mmHg',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _hrCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'visit_report_hr_label'.tr(),
                        hintText: 'bpm',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _tempCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'visit_report_temp_label'.tr(),
                        hintText: '36.8 °C',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _spo2Ctrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'visit_report_spo2_label'.tr(),
                        hintText: '98%',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _glucoseCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'visit_report_glucose_label'.tr(),
                  hintText: 'mg/dL',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Section 2: Performed Service Summary (Required)
              Text(
                'visit_report_summary_title'.tr(),
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getTextTitle(context),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _serviceCtrl,
                decoration: InputDecoration(
                  labelText: 'visit_report_service_performed'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'visit_report_execution_status'.tr(),
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.getTextSubtitle(context),
                ),
              ),
              const SizedBox(height: 6),
              ...[
                ('success', 'visit_report_status_success'.tr(), const Color(0xFF059669)),
                ('partial', 'visit_report_status_partial'.tr(), const Color(0xFFD97706)),
                ('not_completed', 'visit_report_status_not_completed'.tr(), const Color(0xFFEF4444)),
              ].map((opt) {
                final selected = _executionStatus == opt.$1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: GestureDetector(
                    onTap: () => setState(() => _executionStatus = opt.$1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? opt.$3.withValues(alpha: 0.1)
                            : AppColors.getBackground(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? opt.$3
                              : AppColors.getBorder(context),
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 18,
                            color: selected
                                ? opt.$3
                                : AppColors.getTextSubtitle(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              opt.$2,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? opt.$3
                                    : AppColors.getTextTitle(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              if (_executionStatus == 'not_completed') ...[
                const SizedBox(height: 6),
                TextField(
                  controller: _failureReasonCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'visit_report_failure_reason'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Section 3: Nurse Notes
              TextField(
                controller: _notesCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'visit_report_notes_label'.tr(),
                  hintText: 'visit_report_notes_hint'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Section 4: Compressed Images (Optional, up to 2)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'visit_report_images_label'.tr(),
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.getTextTitle(context),
                      ),
                    ),
                  ),
                  if (_imagePaths.length < 2) ...[
                    OutlinedButton.icon(
                      onPressed:
                          _compressing ? null : () => _pickImage(ImageSource.camera),
                      icon: const Icon(Iconsax.camera, size: 15),
                      label: Text('visit_report_camera'.tr()),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      onPressed:
                          _compressing ? null : () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Iconsax.gallery, size: 15),
                      label: Text('visit_report_gallery'.tr()),
                    ),
                  ],
                ],
              ),
              if (_compressing)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                ),
              if (_imagePaths.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: List.generate(_imagePaths.length, (i) {
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(_imagePaths[i]),
                              width: 78,
                              height: 78,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 3,
                            right: 3,
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _imagePaths.removeAt(i)),
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ],
              if (_errorMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMsg!,
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12,
                    color: Color(0xFFEF4444),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(
                  (widget.completeOrder
                          ? 'visit_report_submit_complete_btn'
                          : 'visit_report_submit_save_btn')
                      .tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
