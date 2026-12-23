import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/widgets/app_bottom_sheet.dart';

class PatientEmrScreen extends StatefulWidget {
  final int?
  patientId; // null for current patient, or specific ID for nurse/doctor viewing
  final bool isReadOnly;
  final Map<String, dynamic>? initialEmr;

  const PatientEmrScreen({
    super.key,
    this.patientId,
    this.isReadOnly = false,
    this.initialEmr,
  });

  @override
  State<PatientEmrScreen> createState() => _PatientEmrScreenState();
}

class _PatientEmrScreenState extends State<PatientEmrScreen> {
  bool _isLoading = true;
  bool _isSaving = false;

  String? _bloodType;
  final _heightCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _emergencyNotesCtrl = TextEditingController();

  List<String> _chronicDiseases = [];
  List<String> _allergies = [];
  List<String> _currentMedications = [];
  List<String> _pastSurgeries = [];

  final _newChronicCtrl = TextEditingController();
  final _newAllergyCtrl = TextEditingController();
  final _newMedCtrl = TextEditingController();
  final _newSurgeryCtrl = TextEditingController();

  static const List<Map<String, String>> _presetTermCatalog = [
    {
      'ckb': 'شەکرە',
      'kmr': 'شەکرە',
      'ar': 'السكري',
      'en': 'Diabetes',
      'legacy': 'شەکرە (Diabetes)',
    },
    {
      'ckb': 'فشاری خوێن',
      'kmr': 'فشارا خوینێ',
      'ar': 'ضغط الدم',
      'en': 'Hypertension',
      'legacy': 'فشاری خوێن (Hypertension)',
    },
    {
      'ckb': 'ڕەبۆ',
      'kmr': 'ڕەبۆ',
      'ar': 'الربو',
      'en': 'Asthma',
      'legacy': 'ڕەبۆ (Asthma)',
    },
    {
      'ckb': 'نەخۆشی دڵ',
      'kmr': 'نەخۆشیا دلی',
      'ar': 'أمراض القلب',
      'en': 'Heart Disease',
      'legacy': 'نەخۆشی دڵ (Heart Disease)',
    },
    {
      'ckb': 'غودە',
      'kmr': 'غودە',
      'ar': 'الغدة الدرقية',
      'en': 'Thyroid',
      'legacy': 'غودە (Thyroid)',
    },
    {
      'ckb': 'پەنسیلین',
      'kmr': 'پەنسیلین',
      'ar': 'البنسلين',
      'en': 'Penicillin',
      'legacy': 'پەنسیلین (Penicillin)',
    },
    {
      'ckb': 'ئەسپیرین',
      'kmr': 'ئەسپیرین',
      'ar': 'الأسبرين',
      'en': 'Aspirin',
      'legacy': 'ئەسپیرین (Aspirin)',
    },
    {
      'ckb': 'سولفا',
      'kmr': 'سولفا',
      'ar': 'السلفا',
      'en': 'Sulfa',
      'legacy': 'سولفا (Sulfa)',
    },
    {
      'ckb': 'هەستیاری خۆراک',
      'kmr': 'هەستیاریا خوارنێ',
      'ar': 'حساسية الطعام',
      'en': 'Food Allergy',
      'legacy': 'هەستیاری خۆراک (Food)',
    },
    {
      'ckb': 'تۆز و پۆلین',
      'kmr': 'تۆز و پۆلین',
      'ar': 'الغبار وحبوب اللقاح',
      'en': 'Dust & Pollen',
      'legacy': 'تۆز و پۆلین (Pollen)',
    },
    {
      'ckb': 'نییە',
      'kmr': 'نینە',
      'ar': 'لا يوجد',
      'en': 'None',
      'legacy': 'نیە',
    },
  ];

  List<String> _commonDiseasesFor(String lang) =>
      _presetTermCatalog.sublist(0, 5).map((m) => m[lang] ?? m['ckb']!).toList();

  List<String> _commonAllergiesFor(String lang) =>
      _presetTermCatalog.sublist(5, 10).map((m) => m[lang] ?? m['ckb']!).toList();

  String _localizeTag(String raw, String lang) {
    final trimmed = raw.trim();
    final lower = trimmed.toLowerCase();
    for (final entry in _presetTermCatalog) {
      for (final val in entry.values) {
        if (val.toLowerCase() == lower) {
          return entry[lang] ?? entry['ckb'] ?? trimmed;
        }
      }
    }
    return trimmed;
  }

  String _formatMeasure(String raw) {
    final cleaned = raw.trim();
    final parsed = double.tryParse(cleaned);
    if (parsed == null) return cleaned;
    if (parsed == parsed.roundToDouble()) {
      return parsed.toInt().toString();
    }
    return parsed.toStringAsFixed(1);
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialEmr != null) {
      _applyEmrData(widget.initialEmr!);
      _isLoading = false;
    } else {
      _loadEmr();
    }
  }

  void _applyEmrData(Map emr) {
    final rawBlood = emr['blood_type']?.toString();
    _bloodType = _validBloodTypes.contains(rawBlood) ? rawBlood : null;
    _heightCtrl.text = emr['height_cm']?.toString() ?? '';
    _weightCtrl.text = emr['weight_kg']?.toString() ?? '';
    _emergencyNotesCtrl.text = emr['emergency_notes'] ?? '';

    _chronicDiseases = List<String>.from(emr['chronic_diseases'] ?? []);
    _allergies = List<String>.from(emr['allergies'] ?? []);
    _currentMedications = List<String>.from(emr['current_medications'] ?? []);
    _pastSurgeries = List<String>.from(emr['past_surgeries'] ?? []);
  }

  @override
  void dispose() {
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    _emergencyNotesCtrl.dispose();
    _newChronicCtrl.dispose();
    _newAllergyCtrl.dispose();
    _newMedCtrl.dispose();
    _newSurgeryCtrl.dispose();
    super.dispose();
  }

  static const List<String> _validBloodTypes = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-',
  ];

  Future<void> _loadEmr() async {
    setState(() => _isLoading = true);
    try {
      final endpoint = widget.patientId != null
          ? '/patients/${widget.patientId}/emr'
          : '/patient/emr';
      final res = await ApiClient.get(endpoint);

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body)['data'];
        final emr = (widget.patientId != null ? body['emr'] : body) ?? {};

        if (!mounted) return;
        setState(() {
          if (emr is Map) _applyEmrData(emr);
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveEmr() async {
    setState(() => _isSaving = true);
    try {
      final payload = {
        'blood_type': _bloodType,
        'height_cm': double.tryParse(_heightCtrl.text.trim()),
        'weight_kg': double.tryParse(_weightCtrl.text.trim()),
        'emergency_notes': _emergencyNotesCtrl.text.trim(),
        'chronic_diseases': _chronicDiseases,
        'allergies': _allergies,
        'current_medications': _currentMedications,
        'past_surgeries': _pastSurgeries,
      };

      final res = await ApiClient.post('/patient/emr', body: payload);
      if (!mounted) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              'emr_saved_success'.tr(),
              style: const TextStyle(fontFamily: 'Rabar'),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text(
              'error_occurred'.tr(),
              style: const TextStyle(fontFamily: 'Rabar'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text(
              'error_occurred'.tr(),
              style: const TextStyle(fontFamily: 'Rabar'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = (Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb')
        .toLowerCase();
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'comprehensive_emr'.tr(),
          style: const TextStyle(
            fontFamily: 'Rabar',
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
      ),
      bottomNavigationBar: widget.isReadOnly
          ? null
          : Container(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                AppInsets.bottomBarClearance(
                  context,
                  extra: 14,
                  includeKeyboard: false,
                ),
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.getBorder(context))),
              ),
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveEmr,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        'save_emr'.tr(),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                widget.isReadOnly
                    ? AppInsets.scrollableBottomClearance(context, extra: 16)
                    : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Info banner
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.2),
                      ),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(
                          Iconsax.info_circle,
                          color: Color(0xFF0284C7),
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'emr_info_banner'.tr(),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12,
                              color: Color(0xFF0F172A),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Vitals / Basic info
                  _buildSectionCard(
                    title: 'emr_basic_info'.tr(),
                    icon: Iconsax.heart,
                    child: widget.isReadOnly
                        ? Row(
                            children: [
                              Expanded(
                                child: _buildReadOnlyMetric(
                                  'blood_type'.tr(),
                                  (_bloodType ?? '').isNotEmpty
                                      ? _bloodType!
                                      : 'emr_not_set'.tr(),
                                  forceLtrValue: (_bloodType ?? '').isNotEmpty,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildReadOnlyMetric(
                                  'height'.tr(),
                                  _heightCtrl.text.trim().isNotEmpty
                                      ? '${_formatMeasure(_heightCtrl.text)} ${'unit_cm'.tr()}'
                                      : 'emr_not_set'.tr(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildReadOnlyMetric(
                                  'weight'.tr(),
                                  _weightCtrl.text.trim().isNotEmpty
                                      ? '${_formatMeasure(_weightCtrl.text)} ${'unit_kg'.tr()}'
                                      : 'emr_not_set'.tr(),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: _bloodType,
                                decoration: InputDecoration(
                                  labelText: 'blood_type'.tr(),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                selectedItemBuilder: (ctx) => _validBloodTypes
                                    .map(
                                      (b) => Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(b),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                items: _validBloodTypes
                                    .map(
                                      (b) => DropdownMenuItem<String>(
                                        value: b,
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Text(b),
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setState(() => _bloodType = v),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _heightCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: 'height'.tr(),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _weightCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: 'weight'.tr(),
                                        border: OutlineInputBorder(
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

                  // Chronic Diseases
                  _buildTagsCard(
                    lang: lang,
                    title: 'chronic_diseases'.tr(),
                    icon: Iconsax.activity,
                    items: _chronicDiseases,
                    suggestions: _commonDiseasesFor(lang),
                    inputCtrl: _newChronicCtrl,
                    onAdd: (val) => setState(() => _chronicDiseases.add(val)),
                    onRemove: (val) =>
                        setState(() => _chronicDiseases.remove(val)),
                  ),
                  const SizedBox(height: 16),

                  // Allergies
                  _buildTagsCard(
                    lang: lang,
                    title: 'allergies'.tr(),
                    icon: Iconsax.danger,
                    items: _allergies,
                    suggestions: _commonAllergiesFor(lang),
                    inputCtrl: _newAllergyCtrl,
                    onAdd: (val) => setState(() => _allergies.add(val)),
                    onRemove: (val) => setState(() => _allergies.remove(val)),
                  ),
                  const SizedBox(height: 16),

                  // Current Medications
                  _buildTagsCard(
                    lang: lang,
                    title: 'current_medications'.tr(),
                    icon: Iconsax.hospital,
                    items: _currentMedications,
                    suggestions: const [],
                    inputCtrl: _newMedCtrl,
                    onAdd: (val) =>
                        setState(() => _currentMedications.add(val)),
                    onRemove: (val) =>
                        setState(() => _currentMedications.remove(val)),
                  ),
                  const SizedBox(height: 16),

                  // Past Surgeries
                  _buildTagsCard(
                    lang: lang,
                    title: 'past_surgeries'.tr(),
                    icon: Iconsax.firstline,
                    items: _pastSurgeries,
                    suggestions: const [],
                    inputCtrl: _newSurgeryCtrl,
                    onAdd: (val) => setState(() => _pastSurgeries.add(val)),
                    onRemove: (val) =>
                        setState(() => _pastSurgeries.remove(val)),
                  ),
                  const SizedBox(height: 16),

                  // Emergency Notes
                  _buildSectionCard(
                    title: 'emergency_notes'.tr(),
                    icon: Iconsax.warning_2,
                    child: widget.isReadOnly
                        ? Text(
                            _emergencyNotesCtrl.text.trim().isNotEmpty
                                ? _emergencyNotesCtrl.text.trim()
                                : 'emr_no_notes'.tr(),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              color: _emergencyNotesCtrl.text.trim().isNotEmpty
                                  ? const Color(0xFF0F172A)
                                  : Colors.grey,
                              height: 1.5,
                            ),
                          )
                        : TextField(
                            controller: _emergencyNotesCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(
                              hintText: 'emr_notes_hint'.tr(),
                              hintStyle: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildReadOnlyMetric(
    String label,
    String value, {
    bool forceLtrValue = false,
  }) {
    final valueText = Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Rabar',
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: Color(0xFF0F172A),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          forceLtrValue
              ? Directionality(
                  textDirection: TextDirection.ltr,
                  child: valueText,
                )
              : valueText,
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildTagsCard({
    required String lang,
    required String title,
    required IconData icon,
    required List<String> items,
    required List<String> suggestions,
    required TextEditingController inputCtrl,
    required Function(String) onAdd,
    required Function(String) onRemove,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Items Chips
          if (items.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: items.map((it) {
                return Chip(
                  label: Text(
                    _localizeTag(it, lang),
                    style: const TextStyle(fontFamily: 'Rabar', fontSize: 12),
                  ),
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  deleteIcon: widget.isReadOnly
                      ? null
                      : const Icon(Icons.close, size: 14),
                  onDeleted: widget.isReadOnly ? null : () => onRemove(it),
                );
              }).toList(),
            )
          else
            Text(
              'emr_none_recorded'.tr(),
              style: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 12,
                color: Colors.grey,
              ),
            ),

          if (!widget.isReadOnly) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: inputCtrl,
                    decoration: InputDecoration(
                      hintText: 'emr_add_item_hint'.tr(),
                      hintStyle: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12,
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: () {
                    final txt = inputCtrl.text.trim();
                    if (txt.isNotEmpty && !items.contains(txt)) {
                      onAdd(txt);
                      inputCtrl.clear();
                    }
                  },
                ),
              ],
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: suggestions
                    .where((s) => !items.any((it) => _localizeTag(it, lang) == s))
                    .map((s) {
                  return ActionChip(
                    label: Text(
                      '+ $s',
                      style: const TextStyle(fontFamily: 'Rabar', fontSize: 10),
                    ),
                    onPressed: () => onAdd(s),
                  );
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
