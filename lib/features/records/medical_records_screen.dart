import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/medical_report_pdf_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/localization_extensions.dart';
import '../../core/utils/time_format_utils.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../nursing/nursing_service_types.dart';
import 'patient_emr_screen.dart';

class _RecordInfoRowData {
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  const _RecordInfoRowData({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });
}

class MedicalRecordsScreen extends StatefulWidget {
  final bool showBackButton;
  final String initialCategory;
  final List<dynamic>? initialLabResults;
  final List<dynamic>? initialNurseCares;
  final Map<String, dynamic>? initialBranding;

  const MedicalRecordsScreen({
    super.key,
    this.showBackButton = false,
    this.initialCategory = 'all',
    this.initialLabResults,
    this.initialNurseCares,
    this.initialBranding,
  });

  @override
  State<MedicalRecordsScreen> createState() => _MedicalRecordsScreenState();
}

class _MedicalRecordsScreenState extends State<MedicalRecordsScreen> {
  static const Color _blue = Color(0xFF3B82F6);
  static const Color _emerald = Color(0xFF10B981);
  static const Color _violet = Color(0xFF8B5CF6);
  static const Color _indigo = Color(0xFF4F46E5);
  static const Color _amber = Color(0xFFF59E0B);

  bool _isLoading = true;
  List<dynamic> _labResults = [];
  List<dynamic> _nurseCares = [];
  Map<String, dynamic> _branding = {};
  late String _selectedCategory;

  TextStyle _kStyle({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.normal,
    Color color = const Color(0xFF0F172A),
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'Rabar',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height ?? 1.25,
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    if (widget.initialLabResults != null || widget.initialNurseCares != null) {
      _labResults = List<dynamic>.from(widget.initialLabResults ?? const []);
      _nurseCares = List<dynamic>.from(widget.initialNurseCares ?? const []);
      _branding = Map<String, dynamic>.from(widget.initialBranding ?? const {});
      _isLoading = false;
    } else {
      _fetchRecords();
    }
  }

  Future<void> _fetchRecords() async {
    setState(() => _isLoading = true);
    try {
      final resultsFuture = ApiClient.get('/lab-results');
      final caresFuture = ApiClient.get('/nurse-cares');

      final responses = await Future.wait([resultsFuture, caresFuture]);

      if (responses[0].statusCode == 200) {
        final labData = jsonDecode(responses[0].body);
        _labResults = labData['data'] ?? [];
        if (labData['branding'] is Map) {
          _branding = Map<String, dynamic>.from(labData['branding']);
        }
      }

      if (responses[1].statusCode == 200) {
        final nurseData = jsonDecode(responses[1].body);
        _nurseCares = nurseData['data'] ?? [];
      }
    } catch (e) {
      debugPrint('Error fetching medical records: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _localeCode(BuildContext context) =>
      (Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb')
          .toLowerCase();

  String _formatRecordDateTime(
    BuildContext context,
    dynamic rawPrimary, {
    dynamic rawSecondary,
  }) {
    final lang = _localeCode(context);
    var primary = DateFormatUtils.normalizeDigits(
      (rawPrimary ?? '').toString().trim(),
    );
    final secondary = DateFormatUtils.normalizeDigits(
      (rawSecondary ?? '').toString().trim(),
    );

    final primaryHasTime = RegExp(r'\d{1,2}:\d{2}').hasMatch(primary);
    final secondaryHasTime = RegExp(r'\d{1,2}:\d{2}').hasMatch(secondary);
    if (!primaryHasTime &&
        primary.isNotEmpty &&
        secondaryHasTime &&
        secondary.startsWith(primary)) {
      primary = secondary;
    }

    final candidate = primary.isNotEmpty ? primary : secondary;
    if (candidate.isEmpty) return '';

    final normalized = candidate.replaceFirstMapped(
      RegExp(r'^(\d{4}-\d{2}-\d{2})[\sT](\d):(\d{2})'),
      (m) => '${m.group(1)} 0${m.group(2)}:${m.group(3)}',
    );

    if (RegExp(r'\d{2}:\d{2}').hasMatch(normalized)) {
      return TimeFormatUtils.format12DateTime(normalized, localeCode: lang);
    }
    return DateFormatUtils.formatIsoShortDate(normalized, localeCode: lang);
  }

  String _localizedLabName(BuildContext context, Map<String, dynamic> item) {
    final raw = context.localizedField(item, 'lab_name', fallback: '').trim();
    return raw.isNotEmpty ? raw : 'records_default_lab_name'.tr();
  }

  String _localizedTestName(BuildContext context, Map<String, dynamic> item) {
    final raw = context.localizedField(item, 'test_name', fallback: '').trim();
    return raw.isNotEmpty ? raw : 'records_default_lab_test'.tr();
  }

  String _localizedNurseName(BuildContext context, Map<String, dynamic> item) {
    final raw = context.localizedField(item, 'nurse_name', fallback: '').trim();
    return raw.isNotEmpty ? raw : 'records_default_nurse_name'.tr();
  }

  String _localizedLabLocation(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final lang = _localeCode(context);
    final rawCity = (item['lab_city'] ?? '').toString().trim();
    final city = rawCity.isNotEmpty
        ? NursingServiceTypes.cityDisplayName(rawCity, localeCode: lang)
        : '';
    final location = context
        .localizedField(item, 'lab_location', fallback: '')
        .trim();
    if (city.isNotEmpty && location.isNotEmpty) {
      final foldedLoc = NursingServiceTypes.foldForMatch(location);
      final foldedCity = NursingServiceTypes.foldForMatch(city);
      final foldedRawCity = NursingServiceTypes.foldForMatch(rawCity);
      if (foldedLoc.contains(foldedCity) ||
          (foldedRawCity.isNotEmpty && foldedLoc.contains(foldedRawCity))) {
        return location;
      }
      return '$city · $location';
    }
    return location.isNotEmpty ? location : city;
  }

  ({String label, Color color}) _statusMeta(dynamic rawStatus) {
    final s = (rawStatus ?? '').toString().trim();
    final lower = s.toLowerCase();
    if (lower == 'completed' ||
        lower == 'delivered' ||
        lower == 'done' ||
        s == 'تەواوکراو' ||
        s == 'تەواو بوو') {
      return (label: 'records_status_completed'.tr(), color: _emerald);
    }
    if (lower == 'recorded' || s == 'تۆمارکراو') {
      return (label: 'records_status_recorded'.tr(), color: const Color(0xFF0D9488));
    }
    if (lower == 'pending' || s == 'چاوەڕوان') {
      return (label: 'records_status_pending'.tr(), color: _amber);
    }
    if (s.isNotEmpty) {
      return (label: s, color: _blue);
    }
    return (label: 'records_status_available'.tr(), color: _blue);
  }

  String _formatIqd(dynamic raw) {
    final numVal = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
    if (numVal <= 0) return '';
    final formatted = NumberFormat('#,##0', 'en_US').format(numVal.round());
    return '$formatted ${'currency_iqd'.tr()}';
  }

  String _sourceLabel(dynamic rawSource) {
    return switch ((rawSource ?? '').toString().trim()) {
      'order' => 'records_source_order'.tr(),
      'appointment' => 'records_source_appointment'.tr(),
      _ => 'records_source_care'.tr(),
    };
  }

  Color _borderColor(bool isDark) =>
      isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

  Color _cardColor(bool isDark) =>
      isDark ? const Color(0xFF1E293B) : Colors.white;

  Color _titleColor(bool isDark) =>
      isDark ? Colors.white : const Color(0xFF0F172A);

  Color _subtitleColor(bool isDark) =>
      isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = _localeCode(context);

    final visibleCount = _selectedCategory == 'lab'
        ? _labResults.length
        : (_selectedCategory == 'nurse'
              ? _nurseCares.length
              : _labResults.length + _nurseCares.length);

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF0F172A)
          : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        leading: widget.showBackButton
            ? IconButton(
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: _titleColor(isDark),
                  size: 20,
                ),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: Text(
          'medical_records'.tr(),
          style: _kStyle(
            color: _titleColor(isDark),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetchRecords,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  widget.showBackButton
                      ? AppInsets.scrollableBottomClearance(context, extra: 24)
                      : AppInsets.floatingBottomOffset(
                            context,
                            fallback: 16,
                            extraAboveBar: 8,
                          ) +
                          86,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Comprehensive Patient EMR Quick Action (flat, zero shadow) ──
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const PatientEmrScreen(isReadOnly: true),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Ink(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Iconsax.health,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'comprehensive_emr'.tr(),
                                      style: _kStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'emr_subtitle'.tr(),
                                      style: _kStyle(
                                        fontSize: 11.5,
                                        color: Colors.white.withValues(
                                          alpha: 0.88,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ).animate().fadeIn(delay: 50.ms),
                    const SizedBox(height: 22),

                    // ── Medical Categories (3 Symmetrical Flat Cards) ──
                    Text(
                      'records_sections_title'.tr(),
                      style: _kStyle(
                        color: _titleColor(isDark),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ).animate().fadeIn(delay: 100.ms),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Expanded(
                          child: _buildFolderCard(
                            context,
                            'records_all_files'.tr(),
                            'records_all_count'.tr(
                              args: ['${_labResults.length + _nurseCares.length}'],
                            ),
                            _violet,
                            Iconsax.folder_2,
                            isSelected: _selectedCategory == 'all',
                            onTap: () =>
                                setState(() => _selectedCategory = 'all'),
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildFolderCard(
                            context,
                            'records_lab_category'.tr(),
                            'records_lab_count'.tr(
                              args: ['${_labResults.length}'],
                            ),
                            _blue,
                            Iconsax.document_like,
                            isSelected: _selectedCategory == 'lab',
                            onTap: () => setState(
                              () => _selectedCategory =
                                  _selectedCategory == 'lab' ? 'all' : 'lab',
                            ),
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildFolderCard(
                            context,
                            'records_nurse_category'.tr(),
                            'records_nurse_count'.tr(
                              args: ['${_nurseCares.length}'],
                            ),
                            _emerald,
                            Iconsax.health,
                            isSelected: _selectedCategory == 'nurse',
                            onTap: () => setState(
                              () => _selectedCategory =
                                  _selectedCategory == 'nurse'
                                  ? 'all'
                                  : 'nurse',
                            ),
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ).animate().fadeIn(delay: 160.ms),

                    const SizedBox(height: 24),

                    // ── Recent Records Header ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'records_list_title'.tr(),
                            style: _kStyle(
                              color: _titleColor(isDark),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _blue.withValues(alpha: isDark ? 0.18 : 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'records_total_count'.tr(args: ['$visibleCount']),
                            style: _kStyle(
                              color: isDark ? const Color(0xFF60A5FA) : _blue,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ).animate().fadeIn(delay: 220.ms),
                    const SizedBox(height: 12),

                    // Lab Results List
                    if (_selectedCategory == 'all' ||
                        _selectedCategory == 'lab') ...[
                      ..._labResults.map((raw) {
                        final item = raw is Map
                            ? Map<String, dynamic>.from(raw)
                            : <String, dynamic>{};
                        final testTitle = _localizedTestName(context, item);
                        final labName = _localizedLabName(context, item);
                        final date12 = _formatRecordDateTime(
                          context,
                          item['created_at'],
                          rawSecondary: item['created_at_iso'],
                        );
                        final status = _statusMeta(item['status']);
                        final testType = (item['test_type'] ?? '')
                            .toString()
                            .trim();

                        return _buildRecordCard(
                          context,
                          title: testTitle,
                          providerText: 'records_provider_lab'.tr(
                            args: [labName],
                          ),
                          providerIcon: Iconsax.microscope,
                          dateTimeText: date12,
                          serviceTag: testType.isNotEmpty
                              ? testType
                              : 'records_lab_category'.tr(),
                          statusLabel: status.label,
                          statusColor: status.color,
                          icon: Iconsax.document_text,
                          accentColor: _blue,
                          isDark: isDark,
                          onTap: () =>
                              _showLabResultDetails(context, item, isDark),
                        );
                      }),
                    ],

                    // Nurse Cares List
                    if (_selectedCategory == 'all' ||
                        _selectedCategory == 'nurse') ...[
                      ..._nurseCares.map((raw) {
                        final item = raw is Map
                            ? Map<String, dynamic>.from(raw)
                            : <String, dynamic>{};
                        final nurseName = _localizedNurseName(context, item);
                        final rawTitle = (item['title'] ?? '')
                            .toString()
                            .trim();
                        final displayTitle = rawTitle.isNotEmpty
                            ? _compactRecordTitle(rawTitle)
                            : 'records_default_nurse_care'.tr();
                        final date12 = _formatRecordDateTime(
                          context,
                          item['date'],
                          rawSecondary: item['created_at'],
                        );
                        final status = _statusMeta(item['status']);
                        final rawServiceType = (item['service_type'] ?? '')
                            .toString()
                            .trim();
                        final serviceLabel = rawServiceType.isNotEmpty
                            ? NursingServiceTypes.label(
                                rawServiceType,
                                localeCode: lang,
                              )
                            : _sourceLabel(item['source']);

                        return _buildRecordCard(
                          context,
                          title: displayTitle,
                          providerText: 'records_provider_nurse'.tr(
                            args: [nurseName],
                          ),
                          providerIcon: Iconsax.user_octagon,
                          dateTimeText: date12,
                          serviceTag: serviceLabel,
                          statusLabel: status.label,
                          statusColor: status.color,
                          icon: Iconsax.heart_tick,
                          accentColor: _emerald,
                          isDark: isDark,
                          onTap: () =>
                              _showNurseCareDetails(context, item, isDark),
                        );
                      }),
                    ],

                    if (visibleCount == 0)
                      _buildEmptyState(context, isDark),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFolderCard(
    BuildContext context,
    String title,
    String count,
    Color color,
    IconData icon, {
    required bool isSelected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 118,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: isDark ? 0.18 : 0.09)
                : _cardColor(isDark),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? color : _borderColor(isDark),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isSelected ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: _kStyle(
                      color: _titleColor(isDark),
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count,
                    style: _kStyle(
                      color: isSelected ? color : _subtitleColor(isDark),
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecordCard(
    BuildContext context, {
    required String title,
    required String providerText,
    required IconData providerIcon,
    required String dateTimeText,
    required String serviceTag,
    required String statusLabel,
    required Color statusColor,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Ink(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: _cardColor(isDark),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _borderColor(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: accentColor, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: _kStyle(
                              color: _titleColor(isDark),
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                providerIcon,
                                size: 14,
                                color: accentColor,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  providerText,
                                  style: _kStyle(
                                    color: isDark
                                        ? const Color(0xFFCBD5E1)
                                        : const Color(0xFF334155),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(
                          alpha: isDark ? 0.18 : 0.11,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        statusLabel,
                        style: _kStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Iconsax.clock,
                        size: 14,
                        color: _subtitleColor(isDark),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          dateTimeText,
                          style: _kStyle(
                            color: _subtitleColor(isDark),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (serviceTag.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          fit: FlexFit.loose,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              serviceTag,
                              style: _kStyle(
                                color: accentColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 13,
                        color: _subtitleColor(isDark),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    final accentColor = _selectedCategory == 'nurse' ? _emerald : _blue;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _selectedCategory == 'nurse'
                    ? Iconsax.health
                    : Iconsax.folder_open,
                color: accentColor,
                size: 40,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _selectedCategory == 'nurse'
                  ? 'records_empty_nurse'.tr()
                  : (_selectedCategory == 'lab'
                        ? 'records_empty_lab'.tr()
                        : 'records_empty_all'.tr()),
              style: _kStyle(
                color: AppColors.getTextTitle(context),
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'records_empty_subtitle'.tr(),
              style: _kStyle(
                color: AppColors.getTextSubtitle(context),
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _showLabResultDetails(BuildContext context, dynamic rawItem, bool isDark) {
    final item = rawItem is Map
        ? Map<String, dynamic>.from(rawItem)
        : <String, dynamic>{};
    final testName = _localizedTestName(context, item);
    final labName = _localizedLabName(context, item);
    final labPhone = (item['lab_phone'] ?? '').toString().trim();
    final labLocation = _localizedLabLocation(context, item);
    final date12 = _formatRecordDateTime(
      context,
      item['created_at'],
      rawSecondary: item['created_at_iso'],
    );
    final status = _statusMeta(item['status']);
    final resultValue = (item['result_value'] ?? '').toString().trim();
    final notes = (item['notes'] ?? '').toString().trim();
    final rawFileUrl = (item['file_url'] ?? item['file_path'] ?? '').toString();
    final fullFileUrl = rawFileUrl.isNotEmpty
        ? ApiClient.getImageUrl(rawFileUrl)
        : '';
    bool isGeneratingPdf = false;

    final infoRows = <_RecordInfoRowData>[
      _RecordInfoRowData(
        icon: Iconsax.microscope,
        label: 'records_lab_name_label'.tr(),
        value: labName,
        iconColor: _blue,
      ),
      if (labPhone.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.call,
          label: 'records_lab_phone_label'.tr(),
          value: labPhone,
          iconColor: _emerald,
        ),
      if (labLocation.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.location,
          label: 'records_lab_location_label'.tr(),
          value: labLocation,
          iconColor: _violet,
        ),
      if (date12.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.clock,
          label: 'records_date_time_label'.tr(),
          value: date12,
          iconColor: _amber,
        ),
    ];

    showAppModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => AppBottomSheetContainer(
          backgroundColor: _cardColor(isDark),
          maxHeightRatio: 0.9,
          horizontalPadding: 20,
          topPadding: 14,
          extraBottomPadding: 20,
          topRadius: 28,
          showDragHandle: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              _buildModalHeaderCard(
                icon: Iconsax.document_text,
                accentColor: _blue,
                title: testName,
                subtitle: 'records_provider_lab'.tr(args: [labName]),
                statusLabel: status.label,
                statusColor: status.color,
                isDark: isDark,
              ),
              const SizedBox(height: 18),

              _buildSectionTitle(
                'records_provider_info_section'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildInfoCard(rows: infoRows, isDark: isDark),
              const SizedBox(height: 16),

              if (resultValue.isNotEmpty) ...[
                _buildSectionTitle(
                  'records_result_section'.tr(),
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _blue.withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _blue.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    resultValue,
                    style: _kStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              if (notes.isNotEmpty) ...[
                _buildSectionTitle(
                  'lab_notes_instructions'.tr(),
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                _buildNoteCard(notes, isDark: isDark),
                const SizedBox(height: 16),
              ],

              if (fullFileUrl.isNotEmpty) ...[
                _buildSectionTitle(
                  'official_lab_file'.tr(),
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                if (fullFileUrl.toLowerCase().contains('.pdf'))
                  _buildLabPdfCard(ctx, fullFileUrl, isDark)
                else
                  _buildLabImagePreview(context, fullFileUrl, isDark),
                const SizedBox(height: 18),
              ],

              // Official Branded PDF Card (Logo + Stamp + Watermark + Signature)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _indigo.withValues(alpha: isDark ? 0.14 : 0.07),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _indigo.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _indigo.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Iconsax.verify,
                            color: _indigo,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'records_branded_pdf_title'.tr(),
                                style: _kStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: _titleColor(isDark),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'records_branded_pdf_sub'.tr(),
                                style: _kStyle(
                                  fontSize: 11,
                                  color: _subtitleColor(isDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: isGeneratingPdf
                                ? null
                                : () async {
                                    setSheetState(
                                      () => isGeneratingPdf = true,
                                    );
                                    try {
                                      await MedicalReportPdfService.previewAndPrint(
                                        ctx,
                                        result: item,
                                        branding: _branding,
                                      );
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          SnackBar(content: Text('PDF: $e')),
                                        );
                                      }
                                    } finally {
                                      if (ctx.mounted) {
                                        setSheetState(
                                          () => isGeneratingPdf = false,
                                        );
                                      }
                                    }
                                  },
                            icon: isGeneratingPdf
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Iconsax.document_download,
                                    size: 17,
                                  ),
                            label: Text(
                              'records_pdf_save_view'.tr(),
                              style: _kStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _indigo,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: isGeneratingPdf
                                ? null
                                : () async {
                                    setSheetState(
                                      () => isGeneratingPdf = true,
                                    );
                                    try {
                                      await MedicalReportPdfService.shareReport(
                                        result: item,
                                        branding: _branding,
                                      );
                                    } finally {
                                      if (ctx.mounted) {
                                        setSheetState(
                                          () => isGeneratingPdf = false,
                                        );
                                      }
                                    }
                                  },
                            icon: const Icon(Iconsax.share, size: 16),
                            label: Text(
                              'records_share_btn'.tr(),
                              style: _kStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: _indigo,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _indigo,
                              side: const BorderSide(color: _indigo),
                              padding: const EdgeInsets.symmetric(vertical: 11),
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
              const SizedBox(height: 16),

              _buildCloseButton(ctx, color: _blue),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabPdfCard(BuildContext ctx, String fullFileUrl, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: Color(0xFFEF4444),
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'records_pdf_title'.tr(),
                      style: _kStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _titleColor(isDark),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'records_pdf_hint'.tr(),
                      style: _kStyle(
                        fontSize: 11.5,
                        color: _subtitleColor(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final uri = Uri.parse(fullFileUrl);
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(
                'records_pdf_open_btn'.tr(),
                style: _kStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabImagePreview(
    BuildContext context,
    String fullFileUrl,
    bool isDark,
  ) {
    return GestureDetector(
      onTap: () => _openFullImageView(context, fullFileUrl),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxHeight: 260),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _borderColor(isDark)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.network(
              fullFileUrl,
              width: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(30),
                    child: CircularProgressIndicator(),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  padding: const EdgeInsets.all(24),
                  color: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF1F5F9),
                  child: Column(
                    children: [
                      const Icon(
                        Iconsax.document_text,
                        size: 36,
                        color: _blue,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'records_lab_report_fallback'.tr(),
                        style: _kStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _titleColor(isDark),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            Positioned(
              bottom: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Iconsax.maximize_4,
                      color: Colors.white,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'zoom_in'.tr(),
                      style: _kStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _compactRecordTitle(String raw) {
    final parts = raw
        .split(RegExp(r'[،,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.length > 1) {
      return '${parts.first} (+${parts.length - 1})';
    }
    if (raw.length > 44) {
      return '${raw.substring(0, 42)}…';
    }
    return raw;
  }

  void _showNurseCareDetails(BuildContext context, dynamic rawItem, bool isDark) {
    final item = rawItem is Map
        ? Map<String, dynamic>.from(rawItem)
        : <String, dynamic>{};
    final lang = _localeCode(context);
    final fullTitle = (item['full_title'] ?? item['title'] ?? '')
        .toString()
        .trim();
    final services = item['services'] is List
        ? (item['services'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList()
        : (fullTitle.contains('،')
              ? fullTitle
                    .split('،')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList()
              : <String>[]);
    final itemsList = item['items'] is List
        ? (item['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : <Map<String, dynamic>>[];

    final title = services.length > 1
        ? 'records_nursing_services_count'.tr(args: ['${services.length}'])
        : (fullTitle.isNotEmpty
              ? fullTitle
              : 'records_default_nurse_care'.tr());
    final nurseName = _localizedNurseName(context, item);
    final nursePhone = (item['nurse_phone'] ?? '').toString().trim();
    final driverName = (item['driver_name'] ?? '').toString().trim();
    final driverPhone = (item['driver_phone'] ?? '').toString().trim();
    final serviceTypeRaw = (item['service_type'] ?? '').toString().trim();
    final serviceTypeLabel = serviceTypeRaw.isNotEmpty
        ? NursingServiceTypes.label(serviceTypeRaw, localeCode: lang)
        : _sourceLabel(item['source']);
    final address = (item['address'] ?? '').toString().trim();
    final priceText = _formatIqd(item['total_price'] ?? item['fee']);
    final date12 = _formatRecordDateTime(
      context,
      item['date'],
      rawSecondary: item['created_at'],
    );
    final status = _statusMeta(item['status']);
    final symptoms = (item['symptoms'] ?? '').toString().trim();
    final medication = (item['medication_given'] ?? '').toString().trim();
    final notes = (item['notes'] ?? '').toString().trim();
    final vitals = item['vitals'] is Map ? item['vitals'] as Map : null;

    final infoRows = <_RecordInfoRowData>[
      _RecordInfoRowData(
        icon: Iconsax.user_octagon,
        label: 'records_nurse_name_label'.tr(),
        value: nurseName,
        iconColor: _emerald,
      ),
      if (nursePhone.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.call,
          label: 'records_nurse_phone_label'.tr(),
          value: nursePhone,
          iconColor: _blue,
        ),
      if (driverName.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.truck_fast,
          label: 'records_provider_driver'.tr(),
          value: driverPhone.isNotEmpty
              ? '$driverName • $driverPhone'
              : driverName,
          iconColor: _indigo,
        ),
      _RecordInfoRowData(
        icon: Iconsax.category,
        label: 'records_service_type_label'.tr(),
        value: serviceTypeLabel,
        iconColor: NursingServiceTypes.accentColor(serviceTypeRaw),
      ),
      if (date12.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.clock,
          label: 'records_date_time_label'.tr(),
          value: date12,
          iconColor: _amber,
        ),
      if (address.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.location,
          label: 'records_address_label'.tr(),
          value: address,
          iconColor: _violet,
        ),
      if (priceText.isNotEmpty)
        _RecordInfoRowData(
          icon: Iconsax.wallet_2,
          label: 'records_total_price_label'.tr(),
          value: priceText,
          iconColor: _emerald,
        ),
    ];

    showAppModalBottomSheet(
      context: context,
      builder: (ctx) => AppBottomSheetContainer(
        backgroundColor: _cardColor(isDark),
        maxHeightRatio: 0.9,
        horizontalPadding: 20,
        topPadding: 14,
        extraBottomPadding: 20,
        topRadius: 28,
        showDragHandle: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            _buildModalHeaderCard(
              icon: Iconsax.heart_tick,
              accentColor: _emerald,
              title: title,
              subtitle: 'records_provider_nurse'.tr(args: [nurseName]),
              statusLabel: status.label,
              statusColor: status.color,
              isDark: isDark,
            ),
            const SizedBox(height: 18),

            _buildSectionTitle(
              'records_provider_info_section'.tr(),
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            _buildInfoCard(rows: infoRows, isDark: isDark),

            if (itemsList.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSectionTitle(
                'records_nursing_services_section'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildOrderItemsCard(itemsList, isDark: isDark),
            ] else if (services.length > 1) ...[
              const SizedBox(height: 16),
              _buildSectionTitle(
                'records_nursing_services_section'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: services.map((s) => _vitalChip(s, isDark)).toList(),
              ),
            ],

            if (symptoms.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSectionTitle(
                'records_symptoms_label'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildNoteCard(symptoms, isDark: isDark),
            ],

            if (vitals != null && vitals.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSectionTitle(
                'records_vitals_label'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (vitals['blood_pressure'] != null)
                    _vitalChip(
                      'records_vital_bp'.tr(
                        args: ['${vitals['blood_pressure']}'],
                      ),
                      isDark,
                    ),
                  if (vitals['heart_rate'] != null)
                    _vitalChip(
                      'records_vital_hr'.tr(args: ['${vitals['heart_rate']}']),
                      isDark,
                    ),
                  if (vitals['temperature'] != null)
                    _vitalChip(
                      'records_vital_temp'.tr(
                        args: ['${vitals['temperature']}'],
                      ),
                      isDark,
                    ),
                ],
              ),
            ],

            if (medication.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSectionTitle(
                'records_medication_label'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildNoteCard(medication, isDark: isDark),
            ],

            if (notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSectionTitle(
                'notes_instructions'.tr(),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _buildNoteCard(notes, isDark: isDark),
            ],

            const SizedBox(height: 20),
            _buildCloseButton(ctx, color: _emerald),
          ],
        ),
      ),
    );
  }

  Widget _buildModalHeaderCard({
    required IconData icon,
    required Color accentColor,
    required String title,
    required String subtitle,
    required String statusLabel,
    required Color statusColor,
    required bool isDark,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.28 : 0.2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accentColor, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: _kStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: _titleColor(isDark),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: _kStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _subtitleColor(isDark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: isDark ? 0.2 : 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              statusLabel,
              style: _kStyle(
                color: statusColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String label, {required bool isDark}) {
    return Text(
      label.replaceAll(':', ''),
      style: _kStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.bold,
        color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
      ),
    );
  }

  Widget _buildInfoCard({
    required List<_RecordInfoRowData> rows,
    required bool isDark,
  }) {
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = _borderColor(isDark);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: rows[i].iconColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      rows[i].icon,
                      size: 16,
                      color: rows[i].iconColor,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i].label,
                          style: _kStyle(
                            fontSize: 11,
                            color: _subtitleColor(isDark),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rows[i].value,
                          style: _kStyle(
                            fontSize: 13,
                            color: _titleColor(isDark),
                            fontWeight: FontWeight.bold,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderItemsCard(
    List<Map<String, dynamic>> items, {
    required bool isDark,
  }) {
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = _borderColor(isDark);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Iconsax.tick_circle,
                    size: 16,
                    color: _emerald,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      (items[i]['name'] ?? '').toString(),
                      style: _kStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _titleColor(isDark),
                      ),
                    ),
                  ),
                  if ((items[i]['quantity'] ?? 1) is num &&
                      (items[i]['quantity'] as num) > 1) ...[
                    const SizedBox(width: 6),
                    Text(
                      'x${items[i]['quantity']}',
                      style: _kStyle(
                        fontSize: 12,
                        color: _subtitleColor(isDark),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                  if (_formatIqd(items[i]['price']).isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text(
                      _formatIqd(items[i]['price']),
                      style: _kStyle(
                        fontSize: 12,
                        color: _emerald,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNoteCard(String text, {required bool isDark}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor(isDark)),
      ),
      child: Text(
        text,
        style: _kStyle(
          fontSize: 13,
          color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
          height: 1.5,
        ),
      ),
    );
  }

  Widget _buildCloseButton(BuildContext ctx, {required Color color}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(ctx),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(16),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.close_rounded, size: 20, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'close'.tr(),
                style: _kStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vitalChip(String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: _emerald.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _emerald.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: _kStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669),
        ),
      ),
    );
  }

  void _openFullImageView(BuildContext context, String imageUrl) async {
    if (imageUrl.toLowerCase().contains('.pdf')) {
      final uri = Uri.parse(imageUrl);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            elevation: 0,
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              'test_image'.tr(),
              style: _kStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              boundaryMargin: const EdgeInsets.all(20),
              minScale: 0.5,
              maxScale: 4.0,
              child: Image.network(
                imageUrl,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  );
                },
                errorBuilder: (context, error, stackTrace) => Center(
                  child: Text(
                    'image_load_error'.tr(),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
