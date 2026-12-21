import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/providers/favorite_provider.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/localization_extensions.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'nurse_details_screen.dart';
import 'nursing_service_types.dart';

class NurseListScreen extends StatefulWidget {
  final String? title;
  final List<Map<String, dynamic>>? initialNurses;

  const NurseListScreen({
    super.key,
    this.title,
    this.initialNurses,
  });

  @override
  State<NurseListScreen> createState() => _NurseListScreenState();
}

class _NurseListScreenState extends State<NurseListScreen> {
  List<Map<String, dynamic>> _allNurses = [];
  List<Map<String, dynamic>> _filteredNurses = [];
  bool _isLoading = true;
  String? _loadError;

  final TextEditingController _searchCtrl = TextEditingController();

  // Matches web portal service_type: all | home_nursing | clinic | hospital.
  // Shared between the horizontal tabs and the filter modal.
  String _selectedServiceType = NursingServiceTypes.all;
  String _selectedCity = NursingServiceTypes.all;
  List<String> _dynamicCities = [NursingServiceTypes.all];

  @override
  void initState() {
    super.initState();
    final seeded = widget.initialNurses;
    if (seeded != null) {
      _allNurses = seeded.map((e) => Map<String, dynamic>.from(e)).toList();
      _dynamicCities = NursingServiceTypes.extractCityKeys(_allNurses);
      _isLoading = false;
      _filteredNurses = NursingServiceTypes.filterNurses(
        _allNurses,
        query: _searchCtrl.text,
        selectedServiceType: _selectedServiceType,
        selectedCity: _selectedCity,
      );
    } else {
      _fetchNurses();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _localeCode(BuildContext ctx) =>
      Localizations.localeOf(ctx).languageCode;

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
      height: height,
    );
  }

  Future<void> _fetchNurses() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final response = await ApiClient.get('/nurses');
      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> nurses = decoded['nurses'] ?? [];
        final parsed = nurses
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

        setState(() {
          _allNurses = parsed;
          _dynamicCities = NursingServiceTypes.extractCityKeys(parsed);
          if (!_dynamicCities.contains(_selectedCity)) {
            _selectedCity = NursingServiceTypes.all;
          }
          _isLoading = false;
        });
        _filterNurses();
      } else {
        setState(() {
          _isLoading = false;
          _loadError = 'error_occurred'.tr();
        });
      }
    } catch (e) {
      debugPrint('Error fetching nurses: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = 'server_connection_error'.tr();
        });
      }
    }
  }

  void _filterNurses() {
    setState(() {
      _filteredNurses = NursingServiceTypes.filterNurses(
        _allNurses,
        query: _searchCtrl.text,
        selectedServiceType: _selectedServiceType,
        selectedCity: _selectedCity,
      );
    });
  }

  void _showAdvancedFilterModal() {
    String tempCity = _selectedCity;
    String tempServiceType = _selectedServiceType;

    showAppModalBottomSheet(
      context: context,
      builder: (modalCtx) {
        final isDark = Theme.of(modalCtx).brightness == Brightness.dark;
        final lang = _localeCode(modalCtx);
        final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;
        final chipBg =
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
        final chipBorder =
            isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        final headingColor =
            isDark ? Colors.white : const Color(0xFF1E293B);
        final labelColor =
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: AppInsets.sheetMaxHeight(ctx, ratio: 0.86),
              ),
              padding: EdgeInsets.fromLTRB(
                24,
                16,
                24,
                AppInsets.bottomBarClearance(ctx, extra: 22),
              ),
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF475569)
                              : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'nursing_filter_modal_title'.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _kStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: headingColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        GestureDetector(
                          onTap: () {
                            setModalState(() {
                              tempCity = NursingServiceTypes.all;
                              tempServiceType = NursingServiceTypes.all;
                            });
                          },
                          child: Text(
                            'reset_filter'.tr(),
                            style: _kStyle(
                              color: const Color(0xFFEF4444),
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // ── Section 1: By Service Type (Portal) ──
                    Row(
                      children: [
                        const Icon(
                          Iconsax.category,
                          color: Color(0xFF0D9488),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'nursing_filter_by_service_type'.tr(),
                          style: _kStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: headingColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: NursingServiceTypes.filterValues.map((typeId) {
                        final isSel = tempServiceType == typeId;
                        return GestureDetector(
                          onTap: () =>
                              setModalState(() => tempServiceType = typeId),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFF0D9488) : chipBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? const Color(0xFF0D9488)
                                    : chipBorder,
                              ),
                            ),
                            child: Text(
                              NursingServiceTypes.label(
                                typeId,
                                localeCode: lang,
                              ),
                              style: _kStyle(
                                color: isSel ? Colors.white : labelColor,
                                fontWeight: isSel
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),

                    // ── Section 2: By City ──
                    Row(
                      children: [
                        const Icon(
                          Iconsax.location,
                          color: Color(0xFF0D9488),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'filter_by_city'.tr(),
                          style: _kStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: headingColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _dynamicCities.map((cityKey) {
                        final isSel = tempCity == cityKey;
                        return GestureDetector(
                          onTap: () => setModalState(() => tempCity = cityKey),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFF0D9488) : chipBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? const Color(0xFF0D9488)
                                    : chipBorder,
                              ),
                            ),
                            child: Text(
                              NursingServiceTypes.cityDisplayName(
                                cityKey,
                                localeCode: lang,
                              ),
                              style: _kStyle(
                                color: isSel ? Colors.white : labelColor,
                                fontWeight: isSel
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 26),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _selectedCity = tempCity;
                            _selectedServiceType = tempServiceType;
                          });
                          _filterNurses();
                          Navigator.pop(modalCtx);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D9488),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          'apply_filter'.tr(),
                          style: _kStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: RefreshIndicator(
        color: const Color(0xFF0D9488),
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        displacement: 40,
        onRefresh: _fetchNurses,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            _buildSliverAppBar(),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSearchAndFilters(),
                  if (_isLoading)
                    const SizedBox(
                      height: 300,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF0D9488),
                        ),
                      ),
                    )
                  else if (_loadError != null && _allNurses.isEmpty)
                    SizedBox(
                      height: 300,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 46,
                              color: Color(0xFFEF4444),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _loadError!,
                              style: _kStyle(
                                color: isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF475569),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: _fetchNurses,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0D9488),
                                foregroundColor: Colors.white,
                                elevation: 0,
                              ),
                              child: Text('retry'.tr()),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_filteredNurses.isEmpty)
                    SizedBox(
                      height: 300,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E293B)
                                    : Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: const Icon(
                                Icons.search_rounded,
                                size: 42,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                'nursing_empty_results'.tr(),
                                textAlign: TextAlign.center,
                                style: _kStyle(
                                  color: isDark
                                      ? const Color(0xFFCBD5E1)
                                      : const Color(0xFF475569),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (_selectedCity != NursingServiceTypes.all ||
                                _selectedServiceType !=
                                    NursingServiceTypes.all ||
                                _searchCtrl.text.trim().isNotEmpty) ...[
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {
                                    _selectedCity = NursingServiceTypes.all;
                                    _selectedServiceType =
                                        NursingServiceTypes.all;
                                  });
                                  _filterNurses();
                                },
                                icon: const Icon(Icons.refresh, size: 17),
                                label: Text(
                                  'reset_filter'.tr(),
                                  style: _kStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0D9488),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.08),
                      ),
                    )
                  else
                    ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        12,
                        20,
                        AppInsets.scrollableBottomClearance(context, extra: 16),
                      ),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _filteredNurses.length,
                      itemBuilder: (context, index) =>
                          _buildPremiumNurseCard(_filteredNurses[index], index),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSliverAppBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SliverAppBar(
      pinned: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      leadingWidth: 64,
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16),
        child: Center(
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Icon(
                Icons.arrow_back_ios_new,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                size: 16,
              ),
            ),
          ),
        ),
      ),
      title: Text(
        widget.title ?? 'nursing_health_centers_title'.tr(),
        style: _kStyle(
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          fontSize: 17,
          fontWeight: FontWeight.bold,
        ),
      ),
      actions: const [SizedBox(width: 64)],
    );
  }

  Widget _buildSearchAndFilters() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = _localeCode(context);
    final hasAdvancedFilter = _selectedCity != NursingServiceTypes.all ||
        _selectedServiceType != NursingServiceTypes.all;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
                .withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Search Bar ──
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        color: Color(0xFF94A3B8),
                        size: 21,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => _filterNurses(),
                          style: _kStyle(
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'nursing_search_hint'.tr(),
                            hintStyle: _kStyle(
                              color: const Color(0xFF94A3B8),
                              fontSize: 13,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ),
                      if (_searchCtrl.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            _filterNurses();
                          },
                          child: const Icon(
                            Icons.close_rounded,
                            color: Color(0xFF94A3B8),
                            size: 19,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: _showAdvancedFilterModal,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 52,
                      width: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D9488),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Iconsax.setting_4, color: Colors.white),
                    ),
                    if (hasAdvancedFilter)
                      PositionedDirectional(
                        top: -2,
                        end: -2,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : Colors.white,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ).animate().fadeIn(delay: 80.ms).slideY(begin: 0.08),

          const SizedBox(height: 16),

          // ── Service Type Tabs (Matches Portal: All | Home Nursing | Clinic | Hospital) ──
          SizedBox(
            height: 40,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: NursingServiceTypes.filterValues.length,
              itemBuilder: (context, index) {
                final type = NursingServiceTypes.filterValues[index];
                final isSelected = _selectedServiceType == type;
                return GestureDetector(
                  onTap: () {
                    setState(() => _selectedServiceType = type);
                    _filterNurses();
                  },
                  child: Container(
                    margin: const EdgeInsetsDirectional.only(end: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF0D9488)
                          : (isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF0D9488)
                            : (isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0)),
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (type != NursingServiceTypes.all) ...[
                          Icon(
                            NursingServiceTypes.icon(type),
                            size: 14,
                            color: isSelected
                                ? Colors.white
                                : (isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B)),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          NursingServiceTypes.label(type, localeCode: lang),
                          style: _kStyle(
                            color: isSelected
                                ? Colors.white
                                : (isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF475569)),
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ).animate().fadeIn(delay: 140.ms).slideX(begin: 0.06),
          if (hasAdvancedFilter || _searchCtrl.text.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (_selectedCity != NursingServiceTypes.all)
                  GestureDetector(
                    onTap: () {
                      setState(() => _selectedCity = NursingServiceTypes.all);
                      _filterNurses();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF0D9488).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Iconsax.location,
                            size: 13,
                            color: Color(0xFF0D9488),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            NursingServiceTypes.cityDisplayName(
                              _selectedCity,
                              localeCode: lang,
                            ),
                            style: _kStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0D9488),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Color(0xFF0D9488),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    _searchCtrl.clear();
                    setState(() {
                      _selectedCity = NursingServiceTypes.all;
                      _selectedServiceType = NursingServiceTypes.all;
                    });
                    _filterNurses();
                  },
                  child: Text(
                    'reset_filter'.tr(),
                    style: _kStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFFEF4444),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPremiumNurseCard(Map<String, dynamic> nurse, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = _localeCode(context);
    final userObj = nurse['user'] is Map ? nurse['user'] as Map : nurse;
    final name = context.localizedField(userObj, 'name', fallback: 'nurse'.tr());
    final specialty = context.localizedField(nurse, 'specialty', fallback: '');
    final normalizedType =
        NursingServiceTypes.normalizeServiceType(nurse['service_type']);
    final typeLabel =
        NursingServiceTypes.label(normalizedType, localeCode: lang);
    final typeColor = NursingServiceTypes.accentColor(normalizedType);

    final fallbackImages = [
      'https://images.unsplash.com/photo-1594824813511-236b283d0cfa?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1622253692010-333f2da6031d?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1582750433449-648ed127bb54?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1579684385127-1ef15d508118?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1537368910025-700350fe46c7?w=400&h=300&fit=crop&crop=face,top&q=80',
      'https://images.unsplash.com/photo-1651008376811-b90baee60c1f?w=400&h=300&fit=crop&crop=face,top&q=80',
    ];

    final rawImage =
        nurse['image']?.toString() ?? nurse['image_path']?.toString();
    final isCustomUpload = rawImage != null &&
        rawImage.isNotEmpty &&
        !rawImage.contains('default') &&
        !rawImage.contains('assets/images/default');
    final image = isCustomUpload
        ? (rawImage.startsWith('http') || rawImage.startsWith('assets/')
            ? rawImage
            : ApiClient.getImageUrl(rawImage))
        : fallbackImages[index % fallbackImages.length];
    final isNetworkImg = image.startsWith('http');
    final isAvailable = nurse['is_available'] == true;
    final rating = double.tryParse(nurse['rating']?.toString() ?? '') ?? 0.0;
    final cityRaw = context.localizedField(nurse, 'city', fallback: 'Erbil');
    final city = NursingServiceTypes.cityDisplayName(
      cityRaw.isNotEmpty ? cityRaw : 'Erbil',
      localeCode: lang,
    );

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NurseDetailsScreen(nurse: nurse),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 92,
                height: 92,
                child: isNetworkImg
                    ? CachedNetworkImage(
                        imageUrl: image,
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                        errorWidget: (context, url, error) =>
                            _buildNursePlaceholder(name),
                      )
                    : Image.asset(
                        image,
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                        errorBuilder: (context, error, stackTrace) =>
                            _buildNursePlaceholder(name),
                      ),
              ),
            ),
            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name.isNotEmpty ? name : 'nurse'.tr(),
                          style: _kStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              NursingServiceTypes.icon(normalizedType),
                              size: 11.5,
                              color: typeColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              typeLabel,
                              style: _kStyle(
                                color: typeColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Builder(
                        builder: (context) {
                          final favProvider = FavoriteProvider.maybeOf(context);
                          final isFav = favProvider?.isFavorite(
                                nurse['id'],
                                type: 'nurse',
                              ) ??
                              false;
                          return InkWell(
                            onTap: () {
                              favProvider?.toggleFavorite(
                                nurse,
                                type: 'nurse',
                              );
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                isFav
                                    ? Icons.favorite_rounded
                                    : Iconsax.heart,
                                size: 18,
                                color: isFav
                                    ? const Color(0xFFEF4444)
                                    : (isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B)),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  if (specialty.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      specialty,
                      style: _kStyle(
                        fontSize: 12,
                        color: const Color(0xFF0D9488),
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 6),

                  Row(
                    children: [
                      const Icon(
                        Iconsax.location,
                        color: Color(0xFF0D9488),
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          city,
                          style: _kStyle(
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFFD97706).withValues(alpha: 0.2)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              color: Color(0xFFD97706),
                              size: 13,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              rating > 0 ? rating.toStringAsFixed(1) : '4.8',
                              style: _kStyle(
                                color: isDark
                                    ? const Color(0xFFFBBF24)
                                    : const Color(0xFFB45309),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: isAvailable
                                ? (isDark
                                    ? const Color(0xFF10B981)
                                        .withValues(alpha: 0.16)
                                    : const Color(0xFFECFDF5))
                                : (isDark
                                    ? const Color(0xFF0F172A)
                                    : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isAvailable
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFF94A3B8),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  isAvailable
                                      ? 'available'.tr()
                                      : 'unavailable'.tr(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _kStyle(
                                    color: isAvailable
                                        ? (isDark
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFF047857))
                                        : const Color(0xFF64748B),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0D9488).withValues(alpha: 0.16)
                              : const Color(0xFFF0FDFA),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'view_more'.tr(),
                              style: _kStyle(
                                color: isDark
                                    ? const Color(0xFF2DD4BF)
                                    : const Color(0xFF0D9488),
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_ios,
                              color: isDark
                                  ? const Color(0xFF2DD4BF)
                                  : const Color(0xFF0D9488),
                              size: 9,
                            ),
                          ],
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
    ).animate().fadeIn(delay: (50 * index).ms).slideY(begin: 0.06, end: 0);
  }

  Widget _buildNursePlaceholder(String name) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0D9488).withValues(alpha: 0.14)
            : const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Iconsax.health, color: Color(0xFF0D9488), size: 30),
            if (name.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                name.split(' ').first,
                style: _kStyle(
                  color: const Color(0xFF0D9488),
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
