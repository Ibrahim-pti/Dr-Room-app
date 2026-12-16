import 'dart:convert';
import 'package:easy_localization/easy_localization.dart' hide TextDirection, NumberFormat;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:intl/intl.dart';

import '../../core/utils/api_client.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/localization_extensions.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../nursing/nursing_service_types.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminLabsScreen extends StatefulWidget {
  final bool isRoot;
  final List<dynamic>? initialLabs;

  const AdminLabsScreen({
    super.key,
    this.isRoot = false,
    this.initialLabs,
  });

  @override
  State<AdminLabsScreen> createState() => _AdminLabsScreenState();
}

class _AdminLabsScreenState extends State<AdminLabsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _labs = [];
  bool _isLoading = true;

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final seeded = widget.initialLabs;
    if (seeded != null) {
      _labs = List<dynamic>.from(seeded);
      _isLoading = false;
    } else {
      _fetchLabs();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _localeCode(BuildContext ctx) =>
      Localizations.localeOf(ctx).languageCode;

  String _formatIqd(dynamic value) {
    final parsed = double.tryParse('${value ?? 0}') ?? 0;
    return '${NumberFormat('#,##0').format(parsed.round())} ${'currency_iqd'.tr()}';
  }

  String _localizedCityAndLocation(
    BuildContext ctx,
    Map<dynamic, dynamic> lab, {
    String fallback = '',
  }) {
    final lang = _localeCode(ctx);
    final rawCity = ctx.localizedField(lab, 'city', fallback: '');
    final cityText = rawCity.isNotEmpty
        ? NursingServiceTypes.cityDisplayName(rawCity, localeCode: lang)
        : '';
    final locationText = ctx.localizedField(
      lab,
      'location',
      fallback: (lab['address'] ?? '').toString().trim(),
    );

    final parts = <String>[];
    if (cityText.isNotEmpty) {
      parts.add(cityText);
    }
    if (locationText.isNotEmpty &&
        NursingServiceTypes.foldForMatch(locationText) !=
            NursingServiceTypes.foldForMatch(cityText) &&
        NursingServiceTypes.foldForMatch(locationText) !=
            NursingServiceTypes.foldForMatch(rawCity)) {
      parts.add(locationText);
    }
    if (parts.isEmpty) return fallback;
    return parts.join(' • ');
  }

  String _statusLabel(String status) => switch (status.toLowerCase().trim()) {
        'approved' => 'admin_lab_status_approved'.tr(),
        'rejected' => 'admin_lab_status_rejected'.tr(),
        _ => 'admin_lab_status_pending'.tr(),
      };

  Color _statusColor(String status) => switch (status.toLowerCase().trim()) {
        'approved' => const Color(0xFF10B981),
        'rejected' => const Color(0xFFEF4444),
        _ => const Color(0xFFF59E0B),
      };

  Future<void> _fetchLabs() async {
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient.get('/admin/labs');
      if (mounted) {
        if (response.statusCode == 200) {
          setState(() {
            _labs = jsonDecode(response.body);
            _isLoading = false;
          });
        } else {
          setState(() => _isLoading = false);
          AdminUi.toast(context, AdminUi.readError(response), isError: true);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _approveLab(int id) async {
    try {
      final response = await ApiClient.patch('/admin/labs/$id/approve');
      if (!mounted) return;
      if (response.statusCode == 200) {
        AdminUi.toast(context, 'تاقیگە پەسەندکرا');
        _fetchLabs();
      } else {
        AdminUi.toast(context, AdminUi.readError(response), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _rejectLab(int id) async {
    try {
      final response = await ApiClient.patch('/admin/labs/$id/reject');
      if (!mounted) return;
      if (response.statusCode == 200) {
        AdminUi.toast(context, 'داواکاری تاقیگە ڕەتکرایەوە');
        _fetchLabs();
      } else {
        AdminUi.toast(context, AdminUi.readError(response), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _deleteLab(int id) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'سڕینەوەی تاقیگە',
      message: 'ئایا دڵنیایت لە سڕینەوەی ئەم تاقیگەیە؟',
    );
    if (!ok) return;
    try {
      final response = await ApiClient.delete('/admin/labs/$id');
      if (!mounted) return;
      if (response.statusCode == 204 || response.statusCode == 200) {
        AdminUi.toast(context, 'تاقیگە سڕایەوە');
        _fetchLabs();
      } else {
        AdminUi.toast(context, AdminUi.readError(response), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  List<dynamic> _filterList(List<dynamic> list) {
    if (_searchQuery.trim().isEmpty) return list;
    final q = NursingServiceTypes.foldForMatch(_searchQuery);
    return list.where((d) {
      final lab = d['lab'] is Map ? d['lab'] as Map : const {};
      final parts = [
        d['name'],
        d['name_en'],
        d['name_ar'],
        d['name_kmr'],
        d['email'],
        d['phone'],
        lab['phone'],
        lab['city'],
        lab['location'],
        lab['location_en'],
        lab['location_ar'],
        lab['location_kmr'],
        lab['address'],
        lab['license_number'],
        lab['lab_type'],
        NursingServiceTypes.cityDisplayName(lab['city'], localeCode: 'ckb'),
      ].map((v) => NursingServiceTypes.foldForMatch(v)).join(' ');
      return parts.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingLabs = _labs.where((d) => d['status'] == 'pending').toList();
    final approvedLabs = _labs.where((d) => d['status'] == 'approved').toList();

    final filteredPending = _filterList(pendingLabs);
    final filteredApproved = _filterList(approvedLabs);

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      appBar: AdminAppBar(
        title: 'admin_labs_title'.tr(),
        subtitle: 'admin_labs_subtitle'.tr(),
        icon: Icons.science_rounded,
        iconColor: Colors.white,
        iconBackgroundColor: const Color(0xFF8B5CF6),
        showBackButton: !widget.isRoot,
        actions: [
          AdminPdfActions(
            enabled: !_isLoading,
            accentColor: const Color(0xFF8B5CF6),
            buildPayload: () => _buildLabsPdfPayload(
              pendingLabs: pendingLabs,
              approvedLabs: approvedLabs,
              filteredPending: filteredPending,
              filteredApproved: filteredApproved,
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'admin_labs_search_hint'.tr(),
                  hintStyle: const TextStyle(
                    fontFamily: 'Rabar',
                    color: Color(0xFF94A3B8),
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Iconsax.search_normal_1,
                    color: Color(0xFF94A3B8),
                    size: 18,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          child: const Icon(
                            Icons.close,
                            color: Color(0xFF94A3B8),
                            size: 18,
                          ),
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: const Color(0xFF8B5CF6),
                  borderRadius: BorderRadius.circular(12),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Colors.white,
                unselectedLabelColor: const Color(0xFF64748B),
                labelStyle: const TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
                dividerColor: Colors.transparent,
                tabs: [
                  Tab(
                    text: 'admin_labs_tab_pending'
                        .tr(args: ['${pendingLabs.length}']),
                  ),
                  Tab(
                    text: 'admin_labs_tab_approved'
                        .tr(args: ['${approvedLabs.length}']),
                  ),
                ],
              ),
            ).animate().fadeIn().slideX(begin: 0.1, end: 0),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF8B5CF6)),
                  )
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildLabList(filteredPending, isPending: true),
                      _buildLabList(filteredApproved, isPending: false),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabList(List<dynamic> list, {required bool isPending}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchLabs,
        color: const Color(0xFF8B5CF6),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.5,
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Iconsax.user_search,
                  color: Color(0xFFCBD5E1),
                  size: 56,
                ),
                const SizedBox(height: 16),
                Text(
                  isPending
                      ? 'admin_labs_empty_pending'.tr()
                      : 'admin_labs_empty_approved'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    color: Color(0xFF94A3B8),
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchLabs,
      color: const Color(0xFF8B5CF6),
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          widget.isRoot
              ? AppInsets.floatingBottomOffset(
                    context,
                    fallback: 16,
                    extraAboveBar: 10,
                  ) +
                  86
              : AppInsets.scrollableBottomClearance(context, extra: 24),
        ),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final user = list[index];
          final lab = user['lab'] is Map ? user['lab'] as Map : const {};
          final name = (user['name'] ?? 'نەزانراو').toString();
          final email = (user['email'] ?? '').toString().trim();
          final phone = (user['phone'] ?? lab['phone'] ?? '').toString().trim();
          final type = (lab['lab_type'] ?? 'admin_lab_default_type'.tr())
              .toString()
              .trim();
          final imagePath = lab['image_path'] ?? user['profile_image'];
          final cityLabel = _localizedCityAndLocation(context, lab);
          final homeSample = lab['home_sample_collection'] == true;

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: isDark
                          ? const Color(0xFF8B5CF6).withValues(alpha: 0.18)
                          : const Color(0xFFF5F3FF),
                      backgroundImage: ApiClient.getImageProvider(imagePath),
                      child: imagePath == null || imagePath.toString().isEmpty
                          ? const Icon(
                              Iconsax.microscope,
                              color: Color(0xFF8B5CF6),
                              size: 22,
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF1E293B),
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  type.isNotEmpty
                                      ? type
                                      : 'admin_lab_default_type'.tr(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    color: Color(0xFF8B5CF6),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (homeSample) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'home_sample_collection'.tr(),
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (cityLabel.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Iconsax.location,
                                  color: Color(0xFF94A3B8),
                                  size: 13.5,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    cityLabel,
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(
                                  Icons.email_outlined,
                                  color: Color(0xFF94A3B8),
                                  size: 13.5,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    email,
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (phone.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(
                                  Icons.phone_outlined,
                                  color: Color(0xFF94A3B8),
                                  size: 13.5,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    phone,
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _buildActionBtn(
                        label: 'admin_lab_view_profile'.tr(),
                        icon: Iconsax.eye,
                        color: const Color(0xFF6366F1),
                        onTap: () => _showLabDetails(user, isPending),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isPending)
                      Expanded(
                        child: _buildActionBtn(
                          label: 'admin_lab_approve'.tr(),
                          icon: Iconsax.tick_circle,
                          color: const Color(0xFF10B981),
                          onTap: () => _approveLab(user['id']),
                        ),
                      ),
                    if (!isPending)
                      Expanded(
                        child: _buildActionBtn(
                          label: 'admin_lab_reject'.tr(),
                          icon: Iconsax.close_circle,
                          color: const Color(0xFFF59E0B),
                          onTap: () => _rejectLab(user['id']),
                        ),
                      ),
                    const SizedBox(width: 8),
                    _buildIconActionBtn(
                      icon: Iconsax.trash,
                      color: const Color(0xFFEF4444),
                      onTap: () => _deleteLab(user['id']),
                    ),
                  ],
                ),
              ],
            ),
          )
              .animate(delay: Duration(milliseconds: index * 60))
              .fadeIn()
              .slideY(begin: 0.1, end: 0);
        },
      ),
    );
  }

  void _showLabDetails(dynamic user, bool isPending) {
    final lab = user['lab'] is Map ? user['lab'] as Map : const {};
    final name = (user['name'] ?? 'نەزانراو').toString().trim();
    final nameKmr = (user['name_kmr'] ?? '').toString().trim();
    final nameEn = (user['name_en'] ?? '').toString().trim();
    final nameAr = (user['name_ar'] ?? '').toString().trim();
    final altNames = [nameKmr, nameEn, nameAr]
        .where((s) => s.isNotEmpty && s != name)
        .toSet()
        .join(' | ');

    final phone = (user['phone'] ?? lab['phone'] ?? '').toString().trim();
    final email = (user['email'] ?? '').toString().trim();
    final status =
        (user['status'] ?? (isPending ? 'pending' : 'approved')).toString();
    final statusCol = _statusColor(status);

    final labTypeRaw = (lab['lab_type'] ?? '').toString().trim();
    final labType =
        labTypeRaw.isNotEmpty ? labTypeRaw : 'admin_lab_default_type'.tr();

    final license = (lab['license_number'] ?? '').toString().trim();
    final workingHours =
        (lab['opening_hours'] ?? lab['working_hours'] ?? '').toString().trim();
    final equipmentLevel = (lab['equipment_level'] ?? '').toString().trim();
    final homeSample = lab['home_sample_collection'] == true;
    final youtubeUrl = (lab['youtube_url'] ?? '').toString().trim();
    final discount = int.tryParse('${lab['discount'] ?? 0}') ?? 0;
    final rating = double.tryParse('${lab['rating'] ?? 0}') ?? 0.0;
    final totalReviews = int.tryParse('${lab['total_reviews'] ?? 0}') ?? 0;

    final availableDaysRaw = lab['available_days'];
    final availableDays = availableDaysRaw is List
        ? availableDaysRaw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .join('، ')
        : '';

    final aboutKu =
        (lab['about_us'] ?? lab['bio'] ?? '').toString().trim();
    final aboutKmr = (lab['about_us_kmr'] ?? '').toString().trim();
    final aboutAr = (lab['about_us_ar'] ?? '').toString().trim();
    final aboutEn = (lab['about_us_en'] ?? '').toString().trim();

    final lat = (lab['latitude'] ?? '').toString().trim();
    final lng = (lab['longitude'] ?? '').toString().trim();
    final coordsText = (lat.isNotEmpty && lng.isNotEmpty) ? '$lat, $lng' : '';

    final rawCreatedAt =
        (user['created_at'] ?? lab['created_at'] ?? '').toString().trim();
    final createdAtDisplay = DateFormatUtils.formatIsoShortDate(
      rawCreatedAt,
      localeCode: _localeCode(context),
    );

    final tests = (lab['tests'] is List) ? lab['tests'] as List : const [];
    final packages =
        (lab['packages'] is List) ? lab['packages'] as List : const [];
    final imagePath = lab['image_path'] ?? user['profile_image'];

    showAppModalBottomSheet(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;
        final sectionTitleColor =
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
        final cardBg =
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
        final borderCol =
            isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
        final cityAddress = _localizedCityAndLocation(
          ctx,
          lab,
          fallback: 'admin_lab_not_specified'.tr(),
        );
        final localizedAbout = context.localizedField(
          lab,
          'about_us',
          fallback: aboutKu.isNotEmpty
              ? aboutKu
              : (aboutEn.isNotEmpty ? aboutEn : aboutAr),
        );

        return Container(
          height: AppInsets.sheetMaxHeight(ctx, ratio: 0.86),
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF475569)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'admin_lab_details_title'.tr(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: primaryText,
                        ),
                      ),
                    ),
                    AdminPdfActions(
                      compact: true,
                      accentColor: const Color(0xFF8B5CF6),
                      buildPayload: () => _buildSingleLabPdfPayload(user, isPending),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: borderCol),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    AppInsets.bottomBarClearance(ctx, extra: 20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Master Header Card ──
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF312E81).withValues(alpha: 0.25)
                              : const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF4F46E5).withValues(alpha: 0.4)
                                : const Color(0xFFC7D2FE),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 32,
                              backgroundColor: isDark
                                  ? const Color(0xFF4F46E5).withValues(alpha: 0.2)
                                  : const Color(0xFFE0E7FF),
                              backgroundImage:
                                  ApiClient.getImageProvider(imagePath),
                              child: imagePath == null ||
                                      imagePath.toString().isEmpty
                                  ? const Icon(
                                      Iconsax.microscope,
                                      color: Color(0xFF4F46E5),
                                      size: 30,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: primaryText,
                                    ),
                                  ),
                                  if (altNames.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      altNames,
                                      style: TextStyle(
                                        fontFamily: 'Rabar',
                                        fontSize: 12,
                                        color: isDark
                                            ? const Color(0xFF94A3B8)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF4F46E5)
                                                  .withValues(alpha: 0.3)
                                              : const Color(0xFFE0E7FF),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          labType,
                                          style: TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: isDark
                                                ? const Color(0xFFA5B4FC)
                                                : const Color(0xFF4338CA),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: statusCol.withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _statusLabel(status),
                                          style: TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: statusCol,
                                          ),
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
                      const SizedBox(height: 18),

                      // ── Section 1: Contact & Location ──
                      Text(
                        'admin_lab_contact_section'.tr(),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: sectionTitleColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoTile(
                        ctx,
                        icon: Iconsax.call,
                        title: 'admin_lab_phone'.tr(),
                        value: phone.isNotEmpty
                            ? phone
                            : 'admin_lab_not_registered'.tr(),
                      ),
                      _buildInfoTile(
                        ctx,
                        icon: Iconsax.sms,
                        title: 'admin_lab_email'.tr(),
                        value: email.isNotEmpty
                            ? email
                            : 'admin_lab_not_registered'.tr(),
                      ),
                      _buildInfoTile(
                        ctx,
                        icon: Iconsax.location,
                        title: 'admin_lab_city_address'.tr(),
                        value: cityAddress,
                      ),
                      if (coordsText.isNotEmpty)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.gps,
                          title: 'admin_lab_coordinates'.tr(),
                          value: coordsText,
                        ),
                      if (createdAtDisplay.isNotEmpty)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.calendar_1,
                          title: 'admin_lab_registered_at'.tr(),
                          value: createdAtDisplay,
                        ),
                      const SizedBox(height: 16),

                      // ── Section 2: License, Services & Profile Details ──
                      Text(
                        'admin_lab_license_services_section'.tr(),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: sectionTitleColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoTile(
                        ctx,
                        icon: Iconsax.verify,
                        title: 'admin_lab_license_number'.tr(),
                        value: license.isNotEmpty
                            ? license
                            : 'admin_lab_not_registered'.tr(),
                      ),
                      _buildInfoTile(
                        ctx,
                        icon: Iconsax.clock,
                        title: 'admin_lab_opening_hours'.tr(),
                        value: workingHours.isNotEmpty
                            ? workingHours
                            : 'admin_lab_not_specified'.tr(),
                      ),
                      _buildInfoTile(
                        ctx,
                        icon: Iconsax.home_2,
                        title: 'admin_lab_home_sample'.tr(),
                        value: homeSample
                            ? 'admin_lab_available_yes'.tr()
                            : 'admin_lab_available_no'.tr(),
                      ),
                      if (availableDays.isNotEmpty)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.calendar_tick,
                          title: 'admin_lab_available_days'.tr(),
                          value: availableDays,
                        ),
                      if (equipmentLevel.isNotEmpty)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.cpu,
                          title: 'admin_lab_equipment'.tr(),
                          value: equipmentLevel,
                        ),
                      if (discount > 0)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.discount_shape,
                          title: 'admin_lab_discount'.tr(),
                          value: '$discount%',
                        ),
                      if (rating > 0 || totalReviews > 0)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.star_1,
                          title: 'admin_lab_rating'.tr(),
                          value: 'admin_lab_rating_value'.tr(
                            args: [
                              rating.toStringAsFixed(1),
                              '$totalReviews',
                            ],
                          ),
                        ),
                      if (youtubeUrl.isNotEmpty)
                        _buildInfoTile(
                          ctx,
                          icon: Iconsax.video_circle,
                          title: 'admin_lab_youtube'.tr(),
                          value: youtubeUrl,
                        ),
                      if (localizedAbout.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderCol),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${'admin_lab_about'.tr()}:',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: sectionTitleColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                localizedAbout,
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 12.5,
                                  color: primaryText,
                                  height: 1.5,
                                ),
                              ),
                              if (aboutKmr.isNotEmpty &&
                                  aboutKmr != localizedAbout)
                                _buildSecondaryText(
                                  'بادینی: $aboutKmr',
                                  sectionTitleColor,
                                ),
                              if (aboutAr.isNotEmpty &&
                                  aboutAr != localizedAbout)
                                _buildSecondaryText(
                                  'عەرەبی: $aboutAr',
                                  sectionTitleColor,
                                ),
                              if (aboutEn.isNotEmpty &&
                                  aboutEn != localizedAbout)
                                _buildSecondaryText(
                                  'EN: $aboutEn',
                                  sectionTitleColor,
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // ── Section 3: Tests ──
                      if (tests.isNotEmpty) ...[
                        Text(
                          'admin_lab_tests_section'.tr(args: ['${tests.length}']),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: sectionTitleColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...tests.map((rawTest) {
                          final t = rawTest is Map ? rawTest : const {};
                          final tName = ctx.localizedField(
                            t,
                            'name',
                            fallback: (t['name'] ?? '').toString(),
                          );
                          final tDisc =
                              int.tryParse('${t['discount'] ?? 0}') ?? 0;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderCol),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                if (tDisc > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEF4444)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '-$tDisc%',
                                      style: const TextStyle(
                                        fontFamily: 'Rabar',
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFEF4444),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 8),
                                Text(
                                  _formatIqd(t['price']),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF4F46E5),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 12),
                      ],

                      // ── Section 4: Packages ──
                      if (packages.isNotEmpty) ...[
                        Text(
                          'admin_lab_packages_section'
                              .tr(args: ['${packages.length}']),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: sectionTitleColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...packages.map((rawPkg) {
                          final p = rawPkg is Map ? rawPkg : const {};
                          final pName = ctx.localizedField(
                            p,
                            'name',
                            fallback: (p['name'] ?? '').toString(),
                          );
                          final pDesc = ctx.localizedField(
                            p,
                            'description',
                            fallback: (p['description'] ?? '').toString(),
                          );
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderCol),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        pName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: primaryText,
                                        ),
                                      ),
                                      if (pDesc.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          pDesc,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 11,
                                            color: sectionTitleColor,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _formatIqd(p['price']),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  AppInsets.bottomBarClearance(ctx, extra: 14),
                ),
                decoration: BoxDecoration(
                  color: sheetBg,
                  border: Border(top: BorderSide(color: borderCol)),
                ),
                child: Row(
                  children: [
                    if (isPending)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _approveLab(user['id']);
                          },
                          icon: const Icon(
                            Iconsax.tick_circle,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: Text(
                            'admin_lab_approve'.tr(),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                          ),
                        ),
                      ),
                    if (!isPending)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _rejectLab(user['id']);
                          },
                          icon: const Icon(
                            Iconsax.close_circle,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: Text(
                            'admin_lab_reject'.tr(),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF59E0B),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                          ),
                        ),
                      ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _deleteLab(user['id']);
                      },
                      icon: const Icon(
                        Iconsax.trash,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: Text(
                        'admin_lab_delete'.tr(),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF4444),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 16,
                        ),
                        elevation: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSecondaryText(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 11,
          color: color,
          height: 1.35,
        ),
      ),
    );
  }

  Widget _buildInfoTile(
    BuildContext ctx, {
    required IconData icon,
    required String title,
    required String value,
  }) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            size: 18,
          ),
          const SizedBox(width: 10),
          Text(
            '$title: ',
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 12,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconActionBtn({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }

  Widget _buildActionBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  AdminReportPayload _buildLabsPdfPayload({
    required List<dynamic> pendingLabs,
    required List<dynamic> approvedLabs,
    required List<dynamic> filteredPending,
    required List<dynamic> filteredApproved,
  }) {
    final lang = _localeCode(context);
    final rowsList = [...filteredPending, ...filteredApproved];
    final homeSampleCount = _labs.where((u) {
      final l = u is Map && u['lab'] is Map ? u['lab'] as Map : const {};
      return l['home_sample_collection'] == true;
    }).length;

    return AdminReportPayload(
      reportTitle: 'ڕاپۆرتی تاقیگە پزیشکییەکان',
      reportSubtitle: 'admin_labs_subtitle'.tr(),
      fileNamePrefix: 'Laboratories',
      accentColor: AdminReportPdfService.violet,
      badgeLabel: 'تاقیگەکان',
      localeCode: lang,
      filterNotes: [
        if (_searchQuery.trim().isNotEmpty) 'گەڕان: ${_searchQuery.trim()}',
      ],
      kpis: [
        AdminPdfKpi(
          label: 'کۆی تاقیگەکان',
          value: '${_labs.length}',
          color: AdminReportPdfService.violet,
        ),
        AdminPdfKpi(
          label: 'پەسەندکراو',
          value: '${approvedLabs.length}',
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'چاوەڕێکراو',
          value: '${pendingLabs.length}',
          color: AdminReportPdfService.amber,
        ),
        AdminPdfKpi(
          label: 'سەردانی ماڵەوە',
          value: '$homeSampleCount',
          caption: 'وەرگرتنی نموونە',
          color: AdminReportPdfService.blue,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'لیستی تاقیگەکان',
          emptyMessage: 'هیچ تاقیگەیەک نەدۆزرایەوە',
          columns: const [
            AdminPdfColumn(header: 'ناوی تاقیگە', flex: 2.0),
            AdminPdfColumn(header: 'مۆبایل', flex: 1.3),
            AdminPdfColumn(header: 'شار / ناونیشان', flex: 1.6),
            AdminPdfColumn(header: 'مۆڵەت', flex: 1.1),
            AdminPdfColumn(header: 'پشکنین / پاکێج', flex: 1.1),
            AdminPdfColumn(header: 'هەڵسەنگاندن', flex: 0.9),
            AdminPdfColumn(header: 'دۆخ', flex: 1.0),
          ],
          rows: rowsList.map((raw) {
            final u = raw is Map ? raw : const {};
            final l = u['lab'] is Map ? u['lab'] as Map : const {};
            final st = (u['status'] ?? 'approved').toString();
            final isApproved = st == 'approved';
            final testsLen = l['tests'] is List ? (l['tests'] as List).length : 0;
            final pkgsLen = l['packages'] is List ? (l['packages'] as List).length : 0;
            final loc = _localizedCityAndLocation(context, l);
            return [
              AdminPdfCell(AdminReportPdfService.clean(u['name']), bold: true),
              AdminPdfCell(AdminReportPdfService.clean(u['phone'] ?? l['phone'])),
              AdminPdfCell(AdminReportPdfService.clean(loc)),
              AdminPdfCell(AdminReportPdfService.clean(l['license_number'])),
              AdminPdfCell('$testsLen / $pkgsLen'),
              AdminPdfCell('${l['rating'] ?? '0'} ★'),
              AdminPdfCell(
                isApproved ? 'پەسەندکراو' : 'چاوەڕێکراو',
                bold: true,
                color: isApproved
                    ? AdminReportPdfService.emerald
                    : AdminReportPdfService.amber,
              ),
            ];
          }).toList(),
        ),
      ],
    );
  }

  AdminReportPayload _buildSingleLabPdfPayload(dynamic user, bool isPending) {
    final lang = _localeCode(context);
    final l = user is Map && user['lab'] is Map ? user['lab'] as Map : const {};
    final tests = l['tests'] is List ? l['tests'] as List : const [];
    final packages = l['packages'] is List ? l['packages'] as List : const [];
    final status = (user['status'] ?? (isPending ? 'pending' : 'approved')).toString();
    final cityLoc = _localizedCityAndLocation(context, l);

    return AdminReportPayload(
      reportTitle: AdminReportPdfService.clean(user['name']),
      reportSubtitle: 'پڕۆفایلی تەواوی تاقیگەی پزیشکی',
      fileNamePrefix: 'Lab_${user['id'] ?? 'profile'}',
      accentColor: AdminReportPdfService.violet,
      badgeLabel: _statusLabel(status),
      localeCode: lang,
      infoSectionTitle: 'زانیارییەکانی مۆڵەت و پەیوەندی',
      infoItems: [
        AdminPdfInfoItem(label: 'ناوی تاقیگە', value: AdminReportPdfService.clean(user['name'])),
        AdminPdfInfoItem(label: 'مۆبایل', value: AdminReportPdfService.clean(user['phone'] ?? l['phone'])),
        AdminPdfInfoItem(label: 'ئیمەیڵ', value: AdminReportPdfService.clean(user['email'])),
        AdminPdfInfoItem(label: 'شار و ناونیشان', value: AdminReportPdfService.clean(cityLoc)),
        AdminPdfInfoItem(label: 'ژمارەی مۆڵەت', value: AdminReportPdfService.clean(l['license_number'])),
        AdminPdfInfoItem(label: 'کاتژمێری کارکردن', value: AdminReportPdfService.clean(l['opening_hours'] ?? l['working_hours'])),
        AdminPdfInfoItem(
          label: 'وەرگرتنی نموونە لە ماڵەوە',
          value: l['home_sample_collection'] == true ? 'بەردەستە' : 'بەردەست نییە',
        ),
        AdminPdfInfoItem(label: 'ئاستی ئامێرەکان', value: AdminReportPdfService.clean(l['equipment_level'])),
        AdminPdfInfoItem(
          label: 'داشکاندنی گشتی',
          value: '${l['discount'] ?? 0}%',
        ),
        AdminPdfInfoItem(
          label: 'بەرواری تۆماربوون',
          value: AdminReportPdfService.formatDateTime12(
            user['created_at'] ?? l['created_at'],
            localeCode: lang,
          ),
        ),
      ],
      sections: [
        if (tests.isNotEmpty)
          AdminPdfSection(
            title: 'پشکنینە بەردەستەکان (${tests.length})',
            columns: const [
              AdminPdfColumn(header: 'ناوی پشکنین', flex: 2.5),
              AdminPdfColumn(header: 'جۆر', flex: 1.2),
              AdminPdfColumn(header: 'داشکاندن', flex: 0.9),
              AdminPdfColumn(header: 'نرخ', flex: 1.2),
            ],
            rows: tests.map((raw) {
              final t = raw is Map ? raw : const {};
              return [
                AdminPdfCell(AdminReportPdfService.clean(t['name']), bold: true),
                AdminPdfCell(AdminReportPdfService.clean(t['type'])),
                AdminPdfCell('${t['discount'] ?? 0}%'),
                AdminPdfCell(AdminReportPdfService.formatIqd(t['price'])),
              ];
            }).toList(),
          ),
        if (packages.isNotEmpty)
          AdminPdfSection(
            title: 'پاکێجە بەردەستەکان (${packages.length})',
            columns: const [
              AdminPdfColumn(header: 'ناوی پاکێج', flex: 2.2),
              AdminPdfColumn(header: 'وەسف', flex: 2.0),
              AdminPdfColumn(header: 'نرخ', flex: 1.2),
            ],
            rows: packages.map((raw) {
              final p = raw is Map ? raw : const {};
              return [
                AdminPdfCell(AdminReportPdfService.clean(p['name']), bold: true),
                AdminPdfCell(AdminReportPdfService.clean(p['description'])),
                AdminPdfCell(AdminReportPdfService.formatIqd(p['price'])),
              ];
            }).toList(),
          ),
      ],
    );
  }
}
