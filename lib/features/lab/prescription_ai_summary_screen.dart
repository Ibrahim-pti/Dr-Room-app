import 'dart:io';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/utils/currency.dart';
import '../ai_assistant/services/ai_clinical_service.dart';
import 'models/prescription_ai_models.dart';
import 'prescription_select_staff_screen.dart';

export 'models/prescription_ai_models.dart';

class PrescriptionAiSummaryScreen extends StatefulWidget {
  final File prescriptionImage;
  final String serviceType;
  final List<Map<String, dynamic>>? availableProviders;
  final Map<String, dynamic>? initialSelectedProvider;
  final Future<Map<String, dynamic>> Function(File image, String language)?
      aiAnalyzeOverride;
  final Future<List<Map<String, dynamic>>> Function()? providersFetcherOverride;
  final Future<({String url, String path})?> Function(File image)?
      uploadPrescriptionOverride;
  final WidgetBuilder? cartScreenBuilder;

  const PrescriptionAiSummaryScreen({
    super.key,
    required this.prescriptionImage,
    this.serviceType = 'nursing',
    this.availableProviders,
    this.initialSelectedProvider,
    this.aiAnalyzeOverride,
    this.providersFetcherOverride,
    this.uploadPrescriptionOverride,
    this.cartScreenBuilder,
  });

  @override
  State<PrescriptionAiSummaryScreen> createState() =>
      _PrescriptionAiSummaryScreenState();
}

class _PrescriptionAiSummaryScreenState
    extends State<PrescriptionAiSummaryScreen> {
  bool _isAnalyzing = true;
  bool _didStartInitialAnalysis = false;
  final double _transportFee = 3000.0;

  List<NurseServiceItem> _nurseServices = [];
  List<SelfMedicationItem> _selfMedications = [];
  String? _patientSummary;
  String? _analysisError;

  List<Map<String, dynamic>> _providers = [];

  bool get _isLab => widget.serviceType == 'lab';

  @override
  void initState() {
    super.initState();
    _initProviders();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didStartInitialAnalysis) {
      _didStartInitialAnalysis = true;
      _analyzePrescriptionWithAi();
    }
  }

  void _initProviders() {
    if (widget.availableProviders != null &&
        widget.availableProviders!.isNotEmpty) {
      // Preload providers for step 2 without ever auto-selecting any staff.
      _providers = widget.availableProviders!
          .map(
            (p) => PrescriptionProviderHelper.normalizeProvider(
              p,
              isLab: _isLab,
            ),
          )
          .toList();
    } else {
      _prefetchProviders();
    }
  }

  Future<void> _prefetchProviders() async {
    try {
      final fetched = widget.providersFetcherOverride != null
          ? (await widget.providersFetcherOverride!())
                .map(
                  (p) => PrescriptionProviderHelper.normalizeProvider(
                    p,
                    isLab: _isLab,
                  ),
                )
                .toList()
          : await PrescriptionProviderHelper.fetchProviders(isLab: _isLab);

      if (!mounted) return;
      setState(() {
        _providers = fetched;
      });
    } catch (e) {
      debugPrint('Error prefetching providers in summary: $e');
    }
  }

  Future<void> _analyzePrescriptionWithAi() async {
    setState(() {
      _isAnalyzing = true;
      _analysisError = null;
    });
    try {
      final currentLang =
          Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb';
      final aiResult = widget.aiAnalyzeOverride != null
          ? await widget.aiAnalyzeOverride!(widget.prescriptionImage, currentLang)
          : (_isLab
              ? await AiClinicalVisionService.instance.parsePrescriptionForLab(
                  imageFile: widget.prescriptionImage,
                  language: currentLang,
                )
              : await AiClinicalVisionService.instance.parsePrescriptionForNursing(
                  imageFile: widget.prescriptionImage,
                  language: currentLang,
                ));

      if (mounted) {
        final List<NurseServiceItem> parsedServices = [];
        final List<SelfMedicationItem> parsedSelfMeds = [];

        final rawServices = _isLab ? aiResult['lab_tests'] : aiResult['nurse_services'];
        if (rawServices is List) {
          for (var item in rawServices) {
            if (item is Map) {
              final iconType = item['icon_type']?.toString().toLowerCase() ?? '';
              IconData icon = _isLab ? Icons.biotech_rounded : Icons.medical_services_rounded;
              if (_isLab) {
                if (iconType.contains('blood')) {
                  icon = Icons.bloodtype_rounded;
                } else if (iconType.contains('urine')) {
                  icon = Icons.science_rounded;
                } else if (iconType.contains('hormone')) {
                  icon = Icons.hub_rounded;
                }
              } else {
                if (iconType.contains('inj') || iconType.contains('needle')) {
                  icon = Icons.vaccines_rounded;
                } else if (iconType.contains('can') || iconType.contains('fluid') || iconType.contains('serum')) {
                  icon = Icons.water_drop_rounded;
                } else if (iconType.contains('wound') || iconType.contains('dress')) {
                  icon = Icons.healing_rounded;
                } else if (iconType.contains('vital')) {
                  icon = Icons.favorite_rounded;
                }
              }

              final fallbackTitle = _isLab
                  ? 'rx_lab_default_test_title'.tr()
                  : 'rx_nurse_default_service_title'.tr();
              final itemTitle = item['title']?.toString() ?? fallbackTitle;

              parsedServices.add(
                NurseServiceItem(
                  id: item['id']?.toString() ?? 'rx_${parsedServices.length}',
                  title: itemTitle,
                  titleAr: item['title_ar']?.toString() ?? itemTitle,
                  titleEn: item['title_en']?.toString() ?? itemTitle,
                  titleKmr: item['title_kmr']?.toString() ?? itemTitle,
                  subtitle: item['subtitle']?.toString() ??
                      (_isLab ? '' : 'rx_default_service_cost_sub'.tr()),
                  cost: (item['cost'] as num?)?.toDouble() ?? (_isLab ? 0.0 : 5000.0),
                  icon: icon,
                  isSelected: true,
                ),
              );
            }
          }
        }

        if (aiResult['self_medications'] is List) {
          for (var item in aiResult['self_medications']) {
            if (item is Map) {
              final iconType = item['icon_type']?.toString().toLowerCase() ?? '';
              IconData icon = Icons.medication_rounded;
              if (iconType.contains('syrup') || iconType.contains('liquid')) {
                icon = Icons.liquor_rounded;
              } else if (iconType.contains('drop')) {
                icon = Icons.opacity_rounded;
              } else if (iconType.contains('cream') || iconType.contains('ointment')) {
                icon = Icons.sanitizer_rounded;
              }

              final selfTitle =
                  item['title']?.toString() ?? 'rx_self_med_default_title'.tr();
              parsedSelfMeds.add(
                SelfMedicationItem(
                  title: selfTitle,
                  titleAr: item['title_ar']?.toString() ?? selfTitle,
                  titleEn: item['title_en']?.toString() ?? selfTitle,
                  titleKmr: item['title_kmr']?.toString() ?? selfTitle,
                  subtitle: item['subtitle']?.toString() ?? 'rx_no_nurse_needed'.tr(),
                  icon: icon,
                ),
              );
            }
          }
        }

        final summaryText = aiResult['patient_summary']?.toString().trim();
        final failed = aiResult['is_error'] == true ||
            (parsedServices.isEmpty && parsedSelfMeds.isEmpty && (summaryText == null || summaryText.isEmpty));

        if (failed) {
          final errMsg = aiResult['error']?.toString() ?? 'rx_ai_read_failed'.tr();
          _analysisError = errMsg;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              content: Text(errMsg, style: const TextStyle(fontFamily: 'Rabar', color: Colors.white)),
            ),
          );
        }

        setState(() {
          _nurseServices = parsedServices;
          _selfMedications = parsedSelfMeds;
          _patientSummary = (summaryText != null && summaryText.isNotEmpty) ? summaryText : null;
        });
      }
    } catch (e) {
      debugPrint('Error analyzing prescription with AI: $e');
      if (mounted) {
        setState(() {
          _analysisError = 'rx_ai_analyze_error'.tr();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            content: Text(
              _analysisError!,
              style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  bool get _hasNurseServices => _nurseServices.isNotEmpty;

  double get _servicesTotal {
    return _nurseServices
        .where((s) => s.isSelected)
        .fold(0.0, (acc, s) => acc + s.cost);
  }

  int get _selectedNurseServicesCount {
    return _nurseServices.where((s) => s.isSelected).length;
  }

  double get _currentTransportFee {
    if (_isLab) return 0.0;
    return _selectedNurseServicesCount > 0 ? _transportFee : 0.0;
  }

  double get _totalCost {
    return _servicesTotal + _currentTransportFee;
  }

  void _addGeneralNurseVisitService() {
    setState(() {
      _nurseServices.add(
        NurseServiceItem(
          id: 'general_nurse_visit',
          title: 'rx_home_nursing_general_title'.tr(),
          titleAr: 'rx_home_nursing_general_title'.tr(),
          titleEn: 'rx_home_nursing_general_title'.tr(),
          titleKmr: 'rx_home_nursing_general_title'.tr(),
          subtitle: 'rx_default_service_cost_sub'.tr(),
          cost: 5000.0,
          icon: Icons.favorite_rounded,
          isSelected: true,
        ),
      );
    });
  }

  void _goToSelectStaff() {
    final selected = _nurseServices.where((s) => s.isSelected).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            _isLab
                ? 'rx_select_lab_min_one'.tr()
                : 'rx_no_services_selected'.tr(),
            style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
          ),
        ),
      );
      return;
    }

    // Never jump straight to payment/cart after AI analysis: always take the
    // user to the dedicated Select Staff screen first.
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrescriptionSelectStaffScreen(
          prescriptionImage: widget.prescriptionImage,
          serviceType: widget.serviceType,
          selectedServices: selected,
          transportFee: _currentTransportFee,
          availableProviders: _providers.isNotEmpty ? _providers : null,
          providersFetcherOverride: widget.providersFetcherOverride,
          uploadPrescriptionOverride: widget.uploadPrescriptionOverride,
          cartScreenBuilder: widget.cartScreenBuilder,
        ),
      ),
    );
  }

  void _showImagePreviewDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
                ),
                child: InteractiveViewer(
                  child: Image.file(
                    widget.prescriptionImage,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final lang = Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb';

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'rx_summary_title'.tr(),
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ),
      body: _isAnalyzing
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 38,
                          height: 38,
                          child: CircularProgressIndicator(
                            strokeWidth: 3.5,
                            color: Color(0xFF7C3AED),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'rx_analyzing_prescription'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      'rx_step_review_services'.tr(),
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF7C3AED),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── 1. Prescription Image Thumbnail & Verification ──
                  GestureDetector(
                    onTap: _showImagePreviewDialog,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              widget.prescriptionImage,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF10B981),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'rx_verified_badge'.tr(),
                                        style: const TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF10B981),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'tap_to_capture_or_upload'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.fullscreen_rounded,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_patientSummary != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFF7C3AED).withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.auto_awesome_rounded, color: Color(0xFF7C3AED), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _patientSummary!,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12.5,
                                height: 1.45,
                                color: isDark ? Colors.white : const Color(0xFF1E293B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // ── 2. Extracted Lab Tests or Nurse Services ──
                  if (_hasNurseServices) ...[
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: (_isLab ? const Color(0xFF2563EB) : const Color(0xFFEF4444))
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            _isLab ? Icons.biotech_rounded : Icons.medical_services_rounded,
                            color: _isLab ? const Color(0xFF2563EB) : const Color(0xFFEF4444),
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _isLab
                                ? 'rx_lab_tests_extracted_title'.tr()
                                : 'rx_needs_nurse_section'.tr(),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                          width: 1.4,
                        ),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < _nurseServices.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: borderColor,
                              ),
                            _buildNurseServiceRow(
                                _nurseServices[i], isDark, lang),
                          ],
                        ],
                      ),
                    ),
                  ],

                  if (_selfMedications.isNotEmpty) ...[
                    const SizedBox(height: 22),

                    // ── 3. Self Administered Section (ℹ️ خۆت بەکاری دەهێنیت - بێ تێچوو) ──
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFF10B981),
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'rx_self_administered_section'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < _selfMedications.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: borderColor,
                              ),
                            _buildSelfMedicationRow(
                                _selfMedications[i], isDark, lang),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Self-use explanation notice
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.check_circle_outline_rounded,
                            color: Color(0xFF10B981),
                            size: 17,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'rx_self_use_note'.tr(),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12,
                                color: isDark
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFF059669),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // If only self-administered medications exist, show gentle guidance
                  if (!_hasNurseServices && _selfMedications.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D9488).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF0D9488).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.info_outline_rounded,
                                  color: Color(0xFF0D9488), size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'rx_only_self_meds_note'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12.5,
                                    color: Color(0xFF0D9488),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0D9488),
                                side: const BorderSide(color: Color(0xFF0D9488)),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text('rx_add_general_home_nursing_btn'.tr()),
                              onPressed: _addGeneralNurseVisitService,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (!_hasNurseServices && _selfMedications.isEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: (_analysisError != null
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF0D9488))
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: (_analysisError != null
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF0D9488))
                              .withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(
                                _analysisError != null
                                    ? Icons.error_outline_rounded
                                    : Icons.info_outline_rounded,
                                color: _analysisError != null
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF0D9488),
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _analysisError ?? 'rx_no_services_selected'.tr(),
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12.5,
                                    color: _analysisError != null
                                        ? const Color(0xFFEF4444)
                                        : const Color(0xFF0D9488),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF7C3AED),
                                side: const BorderSide(color: Color(0xFF7C3AED)),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text('rx_reanalyze_ai'.tr(),
                                  style: const TextStyle(fontFamily: 'Rabar')),
                              onPressed: _analyzePrescriptionWithAi,
                            ),
                          ),
                          if (!_isLab) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF0D9488),
                                  side: const BorderSide(color: Color(0xFF0D9488)),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: Text('rx_add_general_home_nursing_btn'.tr()),
                                onPressed: _addGeneralNurseVisitService,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // ── 5. Transportation & Pricing Preview ──
                  if (_hasNurseServices) ...[
                    const SizedBox(height: 22),

                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          if (!_isLab) ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      '🚕 ',
                                      style: TextStyle(fontSize: 16),
                                    ),
                                    Text(
                                      'rx_transport_fee'.tr(),
                                      style: TextStyle(
                                        fontFamily: 'Rabar',
                                        fontSize: 13.5,
                                        color: isDark
                                            ? const Color(0xFF94A3B8)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  Currency.format(_currentTransportFee),
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Divider(height: 1),
                            ),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '💰 ',
                                    style: TextStyle(fontSize: 16),
                                  ),
                                  Text(
                                    'rx_total_cost'.tr(),
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                _isLab && _totalCost <= 0
                                    ? 'rx_lab_price_determined_note'.tr()
                                    : Currency.format(_totalCost),
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: _isLab && _totalCost <= 0 ? 13 : 17,
                                  fontWeight: FontWeight.bold,
                                  color: _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),
                ],
              ),
            ),

      // ── Bottom Action Button -> Dedicated Select Staff Step ──
      bottomNavigationBar: !_hasNurseServices
          ? null
          : Container(
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _goToSelectStaff,
                      icon: Icon(
                        _isLab ? Iconsax.hospital : Iconsax.people,
                        size: 20,
                      ),
                      label: Text(
                        _isLab
                            ? 'rx_next_select_lab'.tr()
                            : 'rx_next_select_staff'.tr(),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildNurseServiceRow(
      NurseServiceItem item, bool isDark, String lang) {
    return InkWell(
      onTap: () {
        setState(() {
          item.isSelected = !item.isSelected;
        });
      },
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Checkbox(
              value: item.isSelected,
              activeColor: const Color(0xFF7C3AED),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
              onChanged: (val) {
                setState(() {
                  item.isSelected = val ?? false;
                });
              },
            ),
            const SizedBox(width: 4),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                item.icon,
                color: const Color(0xFF7C3AED),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.getLocalizedTitle(lang),
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.cost > 0
                        ? '${'rx_service_cost_label'.tr()} ${Currency.format(item.cost)}'
                        : (item.subtitle.isNotEmpty
                            ? item.subtitle
                            : 'rx_lab_price_determined_note'.tr()),
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: item.isSelected
                          ? (_isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488))
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelfMedicationRow(
      SelfMedicationItem item, bool isDark, String lang) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              item.icon,
              color: const Color(0xFF10B981),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.getLocalizedTitle(lang),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'rx_no_nurse_needed'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'rx_free_badge'.tr(),
              style: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF10B981),
              ),
            ),
          ),
        ],
      ),
    );
  }


}
