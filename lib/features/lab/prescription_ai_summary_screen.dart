import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:provider/provider.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/providers/cart_provider.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/localization_extensions.dart';
import '../pharmacy/screens/cart_screen.dart';
import '../ai_assistant/services/ai_clinical_service.dart';

class NurseServiceItem {
  final String id;
  final String title;
  final String titleAr;
  final String titleEn;
  final String titleKmr;
  final String subtitle;
  final double cost;
  final IconData icon;
  bool isSelected;

  NurseServiceItem({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.titleEn,
    required this.titleKmr,
    required this.subtitle,
    required this.cost,
    required this.icon,
    this.isSelected = true,
  });

  String getLocalizedTitle(String lang) {
    if (lang == 'ar') return titleAr;
    if (lang == 'en') return titleEn;
    if (lang == 'kmr') return titleKmr;
    return title;
  }
}

class SelfMedicationItem {
  final String title;
  final String titleAr;
  final String titleEn;
  final String titleKmr;
  final String subtitle;
  final IconData icon;

  SelfMedicationItem({
    required this.title,
    required this.titleAr,
    required this.titleEn,
    required this.titleKmr,
    required this.subtitle,
    required this.icon,
  });

  String getLocalizedTitle(String lang) {
    if (lang == 'ar') return titleAr;
    if (lang == 'en') return titleEn;
    if (lang == 'kmr') return titleKmr;
    return title;
  }
}



class PrescriptionAiSummaryScreen extends StatefulWidget {
  final File prescriptionImage;
  final String serviceType;
  final List<Map<String, dynamic>>? availableProviders;
  final Map<String, dynamic>? initialSelectedProvider;

  const PrescriptionAiSummaryScreen({
    super.key,
    required this.prescriptionImage,
    this.serviceType = 'nursing',
    this.availableProviders,
    this.initialSelectedProvider,
  });

  @override
  State<PrescriptionAiSummaryScreen> createState() =>
      _PrescriptionAiSummaryScreenState();
}

class _PrescriptionAiSummaryScreenState
    extends State<PrescriptionAiSummaryScreen> {
  bool _isAnalyzing = true;
  bool _isLoadingProviders = false;
  final double _transportFee = 3000.0;

  List<NurseServiceItem> _nurseServices = [];
  List<SelfMedicationItem> _selfMedications = [];
  String? _patientSummary;
  String? _analysisError;

  List<Map<String, dynamic>> _providers = [];
  Map<String, dynamic>? _selectedProvider;
  List<Map<String, dynamic>> _labCatalogTests = [];

  bool get _isLab => widget.serviceType == 'lab';

  @override
  void initState() {
    super.initState();
    _initProviders();
    _analyzePrescriptionWithAi();
  }

  void _initProviders() {
    if (widget.availableProviders != null &&
        widget.availableProviders!.isNotEmpty) {
      _providers = List<Map<String, dynamic>>.from(widget.availableProviders!);
      _selectedProvider = widget.initialSelectedProvider ?? _providers.first;
      if (_isLab && _selectedProvider != null) {
        _fetchLabCatalogTests(_selectedProvider!['id']);
      }
    } else {
      _fetchProviders();
    }
  }

  Future<void> _fetchLabCatalogTests(dynamic labId) async {
    if (!_isLab || labId == null) return;
    try {
      final res = await ApiClient.get('/labs/$labId/tests');
      if (res.statusCode == 200 && mounted) {
        final decoded = jsonDecode(res.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map ? (decoded['data'] ?? decoded['tests'] ?? []) : []);
        if (list is List) {
          setState(() {
            _labCatalogTests = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
            _matchLabPrices();
          });
        }
      }
    } catch (_) {}
  }

  void _matchLabPrices() {
    if (!_isLab || _labCatalogTests.isEmpty || _nurseServices.isEmpty) return;
    final updated = <NurseServiceItem>[];
    for (final item in _nurseServices) {
      final candidates = [item.titleEn, item.title, item.id]
          .map((s) => s.toLowerCase().trim())
          .where((s) => s.isNotEmpty)
          .toList();
      Map<String, dynamic>? matched;
      for (final t in _labCatalogTests) {
        final tNames = [
          (t['name'] ?? '').toString().toLowerCase(),
          (t['name_en'] ?? '').toString().toLowerCase(),
          (t['name_ar'] ?? '').toString().toLowerCase(),
        ];
        final hit = candidates.any((c) => tNames.any((tn) => tn.isNotEmpty && (tn.contains(c) || c.contains(tn))));
        if (hit) {
          matched = t;
          break;
        }
      }
      if (matched != null) {
        final price = double.tryParse('${matched['price'] ?? 0}') ?? item.cost;
        updated.add(NurseServiceItem(
          id: matched['id']?.toString() ?? item.id,
          title: item.title,
          titleAr: item.titleAr,
          titleEn: item.titleEn,
          titleKmr: item.titleKmr,
          subtitle: item.subtitle,
          cost: price,
          icon: item.icon,
          isSelected: item.isSelected,
        ));
      } else {
        updated.add(item);
      }
    }
    _nurseServices = updated;
  }

  Future<void> _fetchProviders() async {
    setState(() => _isLoadingProviders = true);
    try {
      List<dynamic> rawStaff = [];
      if (_isLab) {
        final labsRes = await ApiClient.get('/labs');
        if (labsRes.statusCode == 200) {
          final decoded = jsonDecode(labsRes.body);
          final list = decoded is List
              ? decoded
              : (decoded is Map ? (decoded['labs'] ?? decoded['data'] ?? []) : []);
          if (list is List) rawStaff = list;
        }
      } else {
        final nursesRes = await ApiClient.get('/nurses');
        if (nursesRes.statusCode == 200) {
          final decoded = jsonDecode(nursesRes.body);
          if (decoded is Map &&
              decoded['nurses'] is List &&
              (decoded['nurses'] as List).isNotEmpty) {
            rawStaff = decoded['nurses'] as List;
          } else if (decoded is Map &&
              decoded['data'] is List &&
              (decoded['data'] as List).isNotEmpty) {
            rawStaff = decoded['data'] as List;
          }
        }

        if (rawStaff.isEmpty) {
          final staffRes = await ApiClient.get('/labs/staff');
          if (staffRes.statusCode == 200) {
            final decoded = jsonDecode(staffRes.body);
            if (decoded is Map &&
                decoded['data'] is List &&
                (decoded['data'] as List).isNotEmpty) {
              rawStaff = decoded['data'] as List;
            }
          }
        }
      }

      if (rawStaff.isNotEmpty && mounted) {
        setState(() {
          _providers = rawStaff.map((e) {
            final s = Map<String, dynamic>.from(e);
            return {
              'id': s['id'].toString(),
              'user_id': s['user_id']?.toString() ?? s['id'].toString(),
              'nurse_id': s['nurse_id']?.toString() ?? s['id'].toString(),
              'name': s['name'] ?? '',
              'name_en': s['name_en'] ?? s['name'] ?? '',
              'name_ar': s['name_ar'] ?? s['name'] ?? '',
              'title': s['title'] ??
                  s['specialty'] ??
                  (_isLab ? 'تاقیگەی پزیشکی' : 'nursing_verified_nurse'.tr()),
              'title_en': s['title_en'] ??
                  s['specialty_en'] ??
                  (_isLab ? 'Medical Lab' : 'Specialist Nurse'),
              'title_ar': s['title_ar'] ??
                  s['specialty_ar'] ??
                  (_isLab ? 'مختبر طبي' : 'ممرض معتمد'),
              'specialty': s['specialty'] ??
                  s['title'] ??
                  (_isLab ? 'تاقیگەی پزیشکی' : 'nursing_verified_nurse'.tr()),
              'specialty_en': s['specialty_en'] ??
                  s['title_en'] ??
                  (_isLab ? 'Medical Lab' : 'Specialist Nurse'),
              'specialty_ar': s['specialty_ar'] ??
                  s['title_ar'] ??
                  (_isLab ? 'مختبر طبي' : 'ممرض معتمد'),
              'city': s['city'] ?? s['location'] ?? '',
              'rating': (s['rating'] as num?)?.toDouble() ?? 5.0,
              'image': s['image'] ?? s['profile_image'] ?? s['image_path'],
            };
          }).toList();

          if (_providers.isNotEmpty && _selectedProvider == null) {
            _selectedProvider = _providers.first;
            if (_isLab) {
              _fetchLabCatalogTests(_selectedProvider!['id']);
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching providers in summary: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingProviders = false);
      }
    }
  }

  Future<void> _analyzePrescriptionWithAi() async {
    setState(() {
      _isAnalyzing = true;
      _analysisError = null;
    });
    try {
      final currentLang = context.locale.languageCode;
      final aiResult = _isLab
          ? await AiClinicalVisionService.instance.parsePrescriptionForLab(
              imageFile: widget.prescriptionImage,
              language: currentLang,
            )
          : await AiClinicalVisionService.instance.parsePrescriptionForNursing(
              imageFile: widget.prescriptionImage,
              language: currentLang,
            );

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

              parsedServices.add(
                NurseServiceItem(
                  id: item['id']?.toString() ?? 'rx_${parsedServices.length}',
                  title: item['title']?.toString() ?? (_isLab ? 'پشکنینی تاقیگە' : 'لێدانی دەرزی'),
                  titleAr: item['title_ar']?.toString() ?? item['title']?.toString() ?? (_isLab ? 'فحص مختبري' : 'حقن إبرة'),
                  titleEn: item['title_en']?.toString() ?? item['title']?.toString() ?? (_isLab ? 'Lab Test' : 'Injection'),
                  titleKmr: item['title_kmr']?.toString() ?? item['title']?.toString() ?? (_isLab ? 'پشکنینا تاقیگەهێ' : 'لێدانا دەرزیێ'),
                  subtitle: item['subtitle']?.toString() ?? (_isLab ? '' : 'تێچووی خزمەتگوزاری: ٥,٠٠٠ د.ع'),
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

              parsedSelfMeds.add(
                SelfMedicationItem(
                  title: item['title']?.toString() ?? 'دەرمانی خۆبەکارھێنان',
                  titleAr: item['title_ar']?.toString() ?? item['title']?.toString() ?? 'أدوية استخدام ذاتي',
                  titleEn: item['title_en']?.toString() ?? item['title']?.toString() ?? 'Self Medication',
                  titleKmr: item['title_kmr']?.toString() ?? item['title']?.toString() ?? 'دەرمانێن بخۆ بکارئینانێ',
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
          final errMsg = aiResult['error']?.toString() ?? 'نەتوانرا ڕەچەتەکە بخوێنرێتەوە، تکایە دووبارە هەوڵبدەرەوە';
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
          if (_isLab) _matchLabPrices();
        });
      }
    } catch (e) {
      debugPrint('Error analyzing prescription with AI: $e');
      if (mounted) {
        setState(() {
          _analysisError = 'کێشە لە شیکردنەوەی ڕەچەتە ڕوویدا، تکایە دووبارە هەوڵبدەرەوە';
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

  Future<void> _proceedToCheckout() async {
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
            _isLab ? 'تکایە لایەنی کەم پشکنینێک هەڵبژێرە' : 'rx_no_services_selected'.tr(),
            style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
          ),
        ),
      );
      return;
    }

    if (_selectedProvider == null && _providers.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            _isLab ? 'please_select_lab_first'.tr() : 'rx_please_select_nurse'.tr(),
            style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
          ),
        ),
      );
      return;
    }

    String uploadedUrl = widget.prescriptionImage.path;
    String uploadedPath = widget.prescriptionImage.path;
    try {
      final uploadRes = await ApiClient.uploadMultipart(
        '/upload/prescription',
        fileField: 'image',
        filePath: widget.prescriptionImage.path,
      );
      if (uploadRes.statusCode == 200 || uploadRes.statusCode == 201) {
        final decoded = jsonDecode(uploadRes.body);
        if (decoded is Map) {
          uploadedUrl = (decoded['url'] ?? decoded['path'] ?? uploadedUrl).toString();
          uploadedPath = (decoded['path'] ?? uploadedUrl).toString();
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text('error_occurred'.tr(), style: const TextStyle(fontFamily: 'Rabar', color: Colors.white)),
          ),
        );
        return;
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          content: Text('error_occurred'.tr(), style: const TextStyle(fontFamily: 'Rabar', color: Colors.white)),
        ),
      );
      return;
    }

    if (!mounted) return;
    final cart = context.read<CartProvider>();

    if (_isLab) {
      cart.setServiceType('lab', extraFee: 0.0);
      final labId = _selectedProvider?['id'];
      final labName = _selectedProvider?['name'] ?? '';
      final labUserId = _selectedProvider?['user_id'] ?? labId;

      for (final s in selected) {
        final tName = s.getLocalizedTitle(context.locale.languageCode);
        cart.addItem(
          CartItem(
            id: 'rx_lab_${s.id}_${DateTime.now().millisecondsSinceEpoch}',
            name: tName,
            price: s.cost,
            quantity: 1,
            extraData: {
              'prescription_url': uploadedUrl,
              'prescription_image': uploadedUrl,
              'prescription_path': uploadedPath,
              'is_prescription': true,
              'service_type': 'lab',
              'lab_id': ?labId,
              if (labName.toString().isNotEmpty) 'lab_name': labName,
              'lab_user_id': ?labUserId,
              'test_id': s.id,
              'test_name': tName,
            },
          ),
        );
      }
    } else {
      cart.setServiceType('nursing', extraFee: 0.0);

      final staffName = _selectedProvider?['name'] ?? '';
      final staffId = _selectedProvider?['id'];
      final nurseId = _selectedProvider?['nurse_id'] ?? staffId;
      final staffTitle =
          _selectedProvider?['specialty'] ?? _selectedProvider?['title'];

      for (final s in selected) {
        cart.addItem(
          CartItem(
            id: 'rx_${s.id}_${DateTime.now().millisecondsSinceEpoch}',
            name: '${s.getLocalizedTitle(context.locale.languageCode)} ($staffName)',
            price: s.cost,
            quantity: 1,
            extraData: {
              'prescription_url': uploadedUrl,
              'prescription_image': uploadedUrl,
              'prescription_path': uploadedPath,
              'is_prescription': true,
              'service_type': 'nursing',
              'transport_fee': _currentTransportFee,
              'staff_id': staffId,
              'nurse_id': nurseId,
              'staff_name': staffName,
              'staff_title': staffTitle,
            },
          ),
        );
      }
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CartScreen(),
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
              child: Image.file(
                widget.prescriptionImage,
                fit: BoxFit.contain,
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
    final lang = context.locale.languageCode;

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
                  // ── 1. Prescription Image Thumbnail & Verification ──
                  GestureDetector(
                    onTap: _showImagePreviewDialog,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: borderColor),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.3 : 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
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
                                ? 'پشکنینە دەرهێنراوەکان لە ڕەچەتە'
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
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF7C3AED)
                                .withValues(alpha: isDark ? 0.2 : 0.04),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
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
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.3 : 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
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
                              label: Text('خزمەتگوزاری پەرستار بۆ ماڵەوە زیاد بکە (پشکنینی گشتی)'.tr()),
                              onPressed: () {
                                setState(() {
                                  _nurseServices.add(
                                    NurseServiceItem(
                                      id: 'general_nurse_visit',
                                      title: 'پشکنینی نیشانەکان و چاودێری پەرستاری لە ماڵەوە',
                                      titleAr: 'فحص العلامات الحيوية والرعاية المنزلية',
                                      titleEn: 'Home Nursing & Vital Signs Check',
                                      titleKmr: 'پێڤانا نیشانێن ژیانێ و چاڤدێرییا مالێ',
                                      subtitle: 'تێچووی خزمەتگوزاری: ٥,٠٠٠ د.ع',
                                      cost: 5000.0,
                                      icon: Icons.favorite_rounded,
                                      isSelected: true,
                                    ),
                                  );
                                });
                              },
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
                              label: const Text('دووبارە شیکردنەوە بە AI',
                                  style: TextStyle(fontFamily: 'Rabar')),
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
                                label: Text('خزمەتگوزاری پەرستار بۆ ماڵەوە زیاد بکە (پشکنینی گشتی)'.tr()),
                                onPressed: () {
                                  setState(() {
                                    _nurseServices.add(
                                      NurseServiceItem(
                                        id: 'general_nurse_visit',
                                        title: 'پشکنینی نیشانەکان و چاودێری پەرستاری لە ماڵەوە',
                                        titleAr: 'فحص العلامات الحيوية والرعاية المنزلية',
                                        titleEn: 'Home Nursing & Vital Signs Check',
                                        titleKmr: 'پێڤانا نیشانێن ژیانێ و چاڤدێرییا مالێ',
                                        subtitle: 'تێچووی خزمەتگوزاری: ٥,٠٠٠ د.ع',
                                        cost: 5000.0,
                                        icon: Icons.favorite_rounded,
                                        isSelected: true,
                                      ),
                                    );
                                  });
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // ── 5. Select Provider Section (Lab or Nurse) ──
                  if (_hasNurseServices) ...[
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: (_isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488))
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                _isLab ? Iconsax.hospital : Iconsax.user,
                                color: _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488),
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _isLab ? 'select_lab_title'.tr() : 'rx_select_nurse_section'.tr(),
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
                        if (_selectedProvider != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: (_isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488))
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'selected'.tr(),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isLab
                          ? 'تاقیگەیەک هەڵبژێرە بۆ ناردنی پشکنینەکانی ڕەچەتەکەت'
                          : 'rx_select_nurse_hint'.tr(),
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (_isLoadingProviders)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488),
                          ),
                        ),
                      )
                    else if (_providers.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor),
                        ),
                        child: Center(
                          child: Text(
                            'no_staff_available'.tr(),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                      )
                    else
                      Column(
                        children: _providers.map((provider) {
                          return _buildNurseCard(
                              provider, isDark, borderColor, cardBg);
                        }).toList(),
                      ),

                    const SizedBox(height: 22),

                    // ── 6. Transportation & Pricing Summary ──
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
                                    ? 'نرخ لە تاقیگە دیاری دەکرێت'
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

      // ── Bottom Action Button ──
      bottomNavigationBar: !_hasNurseServices
          ? null
          : Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 14,
                    offset: const Offset(0, -4),
                  ),
                ],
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
                      onPressed: _proceedToCheckout,
                      icon: Icon(
                        _isLab ? Icons.biotech_rounded : Icons.local_hospital_rounded,
                        size: 20,
                      ),
                      label: Text(
                        _isLab ? 'ناردنی پشکنینەکان بۆ تاقیگە' : 'rx_confirm_and_call_nurse'.tr(),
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

  Widget _buildNurseCard(Map<String, dynamic> nurse, bool isDark,
      Color borderColor, Color cardBg) {
    final isSelected = _selectedProvider?['id'] == nurse['id'];
    final themeColor = _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() {
              _selectedProvider = nurse;
            });
            if (_isLab) {
              _fetchLabCatalogTests(nurse['id']);
            }
          },
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? themeColor : borderColor,
                width: isSelected ? 1.8 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: isSelected
                      ? themeColor.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                _buildNurseAvatar(nurse, isDark, themeColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.localizedField(
                          nurse,
                          'name',
                          fallback: nurse['name'] ?? '',
                        ),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              context.localizedField(
                                nurse,
                                'specialty',
                                fallback: nurse['title'] ??
                                    'nursing_verified_nurse'.tr(),
                              ),
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (nurse['city'] != null &&
                              nurse['city'].toString().isNotEmpty) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Iconsax.location,
                              size: 11,
                              color: Color(0xFF64748B),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              nurse['city'].toString(),
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? themeColor
                        : (isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0)),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      isSelected ? Icons.check_rounded : null,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNurseAvatar(
      Map<String, dynamic> nurse, bool isDark, Color themeColor) {
    final imageRaw =
        nurse['image'] ?? nurse['profile_image'] ?? nurse['image_path'];
    final String imagePath =
        (imageRaw != null && imageRaw.toString().trim().isNotEmpty)
            ? imageRaw.toString().trim()
            : '';

    Widget avatarWidget;
    if (imagePath.startsWith('assets/')) {
      avatarWidget = Image.asset(
        imagePath,
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            _buildFallbackAvatar(isDark, themeColor),
      );
    } else if (imagePath.isNotEmpty) {
      avatarWidget = Image.network(
        ApiClient.getImageUrl(imagePath),
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            _buildFallbackAvatar(isDark, themeColor),
      );
    } else {
      avatarWidget = _buildFallbackAvatar(isDark, themeColor);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 46,
        height: 46,
        child: avatarWidget,
      ),
    );
  }

  Widget _buildFallbackAvatar(bool isDark, Color themeColor) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: themeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Iconsax.user,
        color: themeColor,
        size: 24,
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
                        : (item.subtitle.isNotEmpty ? item.subtitle : 'نرخ لە تاقیگە دیاری دەکرێت'),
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
