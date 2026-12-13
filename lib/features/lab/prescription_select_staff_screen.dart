import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:provider/provider.dart';

import '../../core/providers/cart_provider.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/currency.dart';
import '../nursing/nursing_service_types.dart';
import '../pharmacy/screens/cart_screen.dart';
import 'models/prescription_ai_models.dart';

/// Dedicated step-2 screen opened after AI prescription analysis so the patient
/// explicitly picks a specific nurse (or laboratory) BEFORE entering cart &
/// checkout/payment.
class PrescriptionSelectStaffScreen extends StatefulWidget {
  final File prescriptionImage;
  final String serviceType; // 'nursing' or 'lab'
  final List<NurseServiceItem> selectedServices;
  final double transportFee;
  final List<Map<String, dynamic>>? availableProviders;
  final Future<List<Map<String, dynamic>>> Function()? providersFetcherOverride;
  final Future<({String url, String path})?> Function(File image)?
  uploadPrescriptionOverride;
  final WidgetBuilder? cartScreenBuilder;

  const PrescriptionSelectStaffScreen({
    super.key,
    required this.prescriptionImage,
    this.serviceType = 'nursing',
    required this.selectedServices,
    this.transportFee = 0.0,
    this.availableProviders,
    this.providersFetcherOverride,
    this.uploadPrescriptionOverride,
    this.cartScreenBuilder,
  });

  @override
  State<PrescriptionSelectStaffScreen> createState() =>
      _PrescriptionSelectStaffScreenState();
}

class _PrescriptionSelectStaffScreenState
    extends State<PrescriptionSelectStaffScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isLoading = false;
  bool _isSubmitting = false;

  List<Map<String, dynamic>> _providers = [];
  Map<String, dynamic>? _selectedProvider;

  String _selectedServiceType = NursingServiceTypes.all;
  String _selectedCity = NursingServiceTypes.all;
  List<String> _cities = [NursingServiceTypes.all];

  bool get _isLab => widget.serviceType == 'lab';

  Color get _themeColor =>
      _isLab ? const Color(0xFF2563EB) : const Color(0xFF0D9488);

  @override
  void initState() {
    super.initState();
    _initProviders();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _initProviders() {
    if (widget.availableProviders != null &&
        widget.availableProviders!.isNotEmpty) {
      // Never auto-select any provider: user must choose explicitly.
      _providers = widget.availableProviders!
          .map(
            (p) => PrescriptionProviderHelper.normalizeProvider(
              p,
              isLab: _isLab,
            ),
          )
          .toList();
      _selectedProvider = null;
      _refreshCityOptions();
    } else {
      _loadProviders();
    }
  }

  void _refreshCityOptions() {
    if (_isLab) {
      _cities = [NursingServiceTypes.all];
      return;
    }
    _cities = NursingServiceTypes.extractCityKeys(_providers);
  }

  Future<void> _loadProviders() async {
    setState(() => _isLoading = true);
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
        _selectedProvider = null;
        _refreshCityOptions();
      });
    } catch (e) {
      debugPrint('Error loading staff list: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<Map<String, dynamic>> get _filteredProviders {
    return PrescriptionProviderHelper.filterProviders(
      _providers,
      isLab: _isLab,
      query: _searchCtrl.text,
      serviceType: _selectedServiceType,
      city: _selectedCity,
    );
  }

  double get _servicesTotal =>
      widget.selectedServices.fold(0.0, (acc, s) => acc + s.cost);

  double get _grandTotal => _servicesTotal + (_isLab ? 0.0 : widget.transportFee);

  Future<void> _confirmAndAddToCart() async {
    if (_isSubmitting) return;

    if (_selectedProvider == null) {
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

    setState(() => _isSubmitting = true);
    try {
      final uploadResult = widget.uploadPrescriptionOverride != null
          ? await widget.uploadPrescriptionOverride!(widget.prescriptionImage)
          : await PrescriptionProviderHelper.uploadPrescriptionImage(
              widget.prescriptionImage,
            );

      if (!mounted) return;

      if (uploadResult == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text(
              'error_occurred'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
          ),
        );
        return;
      }

      final provider = _selectedProvider!;
      final staffName = PrescriptionProviderHelper.displayName(
        context,
        provider,
      );
      final staffTitle = PrescriptionProviderHelper.displaySpecialty(
        context,
        provider,
        isLab: _isLab,
      );

      final cart = context.read<CartProvider>();
      PrescriptionProviderHelper.addSelectedToCart(
        cart: cart,
        isLab: _isLab,
        services: widget.selectedServices,
        provider: provider,
        uploadedUrl: uploadResult.url,
        uploadedPath: uploadResult.path,
        localeCode:
            Localizations.maybeLocaleOf(context)?.languageCode ?? 'ckb',
        resolvedStaffName: staffName,
        resolvedStaffTitle: staffTitle,
        transportFee: widget.transportFee,
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: widget.cartScreenBuilder ?? (_) => const CartScreen(),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _syncSelectedAfterFilter() {
    if (_selectedProvider == null) return;
    final stillVisible = _filteredProviders.any(
      (p) => p['id']?.toString() == _selectedProvider?['id']?.toString(),
    );
    if (!stillVisible) {
      _selectedProvider = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final filtered = _filteredProviders;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Icon(
              Icons.arrow_back_ios_new,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              size: 16,
            ),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _isLab ? 'select_lab_step'.tr() : 'select_nurse_step'.tr(),
          style: TextStyle(
            fontFamily: 'Rabar',
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
            fontSize: 17.5,
          ),
        ),
      ),
      body: Column(
        children: [
          // ── Step & Summary Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _themeColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _themeColor.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _themeColor,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'rx_step_choose_staff'.tr(),
                                style: const TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: borderColor),
                              ),
                              child: Text(
                                _isLab && _grandTotal <= 0
                                    ? '${widget.selectedServices.length} ${'selected_tests_count'.tr()}'
                                    : '${widget.selectedServices.length} ${'nursing_selected_services_count'.tr()} • ${Currency.format(_grandTotal)}',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: _themeColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _isLab
                            ? 'select_lab_subtitle'.tr()
                            : 'rx_select_staff_page_subtitle'.tr(),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12.5,
                          color: isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF475569),
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // ── Search Bar (flat, crisp Material icon) ──
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        color: Color(0xFF94A3B8),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(_syncSelectedAfterFilter),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13.5,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: _isLab
                                ? 'search_lab_or_test_hint'.tr()
                                : 'nursing_search_hint'.tr(),
                            hintStyle: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12.5,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                      ),
                      if (_searchCtrl.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(_syncSelectedAfterFilter);
                          },
                          child: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                    ],
                  ),
                ),

                // ── Service Type Filter Chips (Nursing: All / Home / Clinic / Hospital) ──
                if (!_isLab) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: NursingServiceTypes.filterValues.length,
                      itemBuilder: (context, index) {
                        final type = NursingServiceTypes.filterValues[index];
                        final isSelected = _selectedServiceType == type;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedServiceType = type;
                              _syncSelectedAfterFilter();
                            });
                          },
                          child: Container(
                            margin: const EdgeInsetsDirectional.only(end: 8),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected ? _themeColor : cardBg,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isSelected ? _themeColor : borderColor,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (type != NursingServiceTypes.all) ...[
                                  Icon(
                                    NursingServiceTypes.icon(type),
                                    size: 13.5,
                                    color: isSelected
                                        ? Colors.white
                                        : (isDark
                                            ? const Color(0xFF94A3B8)
                                            : const Color(0xFF64748B)),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  NursingServiceTypes.label(
                                    type,
                                    localeCode: lang,
                                  ),
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white
                                        : (isDark
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF475569)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                // ── City Filter Chips (when multiple cities available) ──
                if (!_isLab && _cities.length > 2) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 32,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _cities.length,
                      itemBuilder: (context, index) {
                        final cityKey = _cities[index];
                        final isSelected = _selectedCity == cityKey;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedCity = cityKey;
                              _syncSelectedAfterFilter();
                            });
                          },
                          child: Container(
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? _themeColor.withValues(alpha: 0.14)
                                  : cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected ? _themeColor : borderColor,
                              ),
                            ),
                            child: Text(
                              NursingServiceTypes.cityDisplayName(
                                cityKey,
                                localeCode: lang,
                              ),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11.5,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: isSelected
                                    ? _themeColor
                                    : (isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B)),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Staff / Lab List ──
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: _themeColor))
                : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isLab ? Iconsax.hospital : Iconsax.people,
                                  size: 36,
                                  color: const Color(0xFF94A3B8),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _isLab
                                      ? 'no_labs_found'.tr()
                                      : 'nursing_empty_results'.tr(),
                                  textAlign: TextAlign.center,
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
                          ),
                        ),
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(18, 2, 18, 20),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) => _buildProviderCard(
                          filtered[index],
                          isDark,
                          cardBg,
                          borderColor,
                          lang,
                        ),
                      ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: cardBg,
          border: Border(top: BorderSide(color: borderColor)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      _selectedProvider == null
                          ? Icons.info_outline_rounded
                          : Icons.check_circle_rounded,
                      size: 16,
                      color: _selectedProvider == null
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF10B981),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _selectedProvider == null
                            ? (_isLab
                                ? 'rx_no_lab_selected_hint'.tr()
                                : 'rx_no_staff_selected_hint'.tr())
                            : '${_isLab ? 'rx_selected_lab_label'.tr() : 'rx_selected_staff_label'.tr()}: ${PrescriptionProviderHelper.displayName(context, _selectedProvider!)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _selectedProvider == null
                              ? (isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFD97706))
                              : const Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _confirmAndAddToCart,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _selectedProvider == null
                          ? _themeColor.withValues(alpha: 0.45)
                          : _themeColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.shopping_cart_checkout_rounded,
                            size: 20),
                    label: Text(
                      _isSubmitting
                          ? 'uploading_image_to_server'.tr()
                          : 'rx_confirm_and_go_cart'.tr(),
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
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

  Widget _buildProviderCard(
    Map<String, dynamic> provider,
    bool isDark,
    Color cardBg,
    Color borderColor,
    String lang,
  ) {
    final isSelected = _selectedProvider?['id']?.toString() ==
        provider['id']?.toString();
    final name = PrescriptionProviderHelper.displayName(context, provider);
    final specialty = PrescriptionProviderHelper.displaySpecialty(
      context,
      provider,
      isLab: _isLab,
    );
    final city = NursingServiceTypes.cityDisplayName(
      provider['city'] ?? provider['location'] ?? 'Erbil',
      localeCode: lang,
    );
    final rating = (provider['rating'] as num?)?.toDouble() ?? 5.0;
    final normalizedType =
        NursingServiceTypes.normalizeServiceType(provider['service_type']);
    final typeLabel =
        NursingServiceTypes.label(normalizedType, localeCode: lang);
    final typeColor = NursingServiceTypes.accentColor(normalizedType);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedProvider = provider;
          });
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected
                ? _themeColor.withValues(alpha: isDark ? 0.14 : 0.06)
                : cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? _themeColor : borderColor,
              width: isSelected ? 1.8 : 1,
            ),
          ),
          child: Row(
            children: [
              _buildAvatar(provider),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color:
                            isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      specialty,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!_isLab)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: typeColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              typeLabel,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: typeColor,
                              ),
                            ),
                          ),
                        if (city.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Iconsax.location,
                                size: 12,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                city,
                                style: const TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: Color(0xFFF59E0B),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              rating.toStringAsFixed(1),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(0xFF334155),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? _themeColor : borderColor,
                    width: 1.6,
                  ),
                  color: isSelected ? _themeColor : Colors.transparent,
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(Map<String, dynamic> provider) {
    final rawImg = (provider['image'] ??
            provider['profile_image'] ??
            provider['image_path'] ??
            '')
        .toString()
        .trim();

    Widget child;
    if (rawImg.startsWith('assets/')) {
      child = Image.asset(
        rawImg,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackAvatar(),
      );
    } else if (rawImg.isNotEmpty) {
      child = Image.network(
        ApiClient.getImageUrl(rawImg),
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackAvatar(),
      );
    } else {
      child = _fallbackAvatar();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(width: 52, height: 52, child: child),
    );
  }

  Widget _fallbackAvatar() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: _themeColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        _isLab ? Iconsax.hospital : Iconsax.user,
        color: _themeColor,
        size: 24,
      ),
    );
  }
}
