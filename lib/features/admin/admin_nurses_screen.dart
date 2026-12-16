import 'dart:convert';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/localization_extensions.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../nursing/nursing_service_types.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminNursesScreen extends StatefulWidget {
  final bool isRoot;
  const AdminNursesScreen({super.key, this.isRoot = false});

  @override
  State<AdminNursesScreen> createState() => _AdminNursesScreenState();
}

class _AdminNursesScreenState extends State<AdminNursesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _nurses = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchNurses();
  }

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchNurses() async {
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient.get('/admin/nurses');
      if (mounted) {
        if (response.statusCode == 200) {
          setState(() {
            _nurses = jsonDecode(response.body);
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

  Future<void> _approveNurse(int id) async {
    try {
      final response = await ApiClient.patch('/admin/nurses/$id/approve');
      if (!mounted) return;
      if (response.statusCode == 200) {
        AdminUi.toast(context, 'پەرستار پەسەندکرا');
        _fetchNurses();
      } else {
        AdminUi.toast(context, AdminUi.readError(response), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _rejectNurse(int id) async {
    try {
      final response = await ApiClient.patch('/admin/nurses/$id/reject');
      if (!mounted) return;
      if (response.statusCode == 200) {
        AdminUi.toast(context, 'داواکاری پەرستار ڕەتکرایەوە');
        _fetchNurses();
      } else {
        AdminUi.toast(context, AdminUi.readError(response), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _deleteNurse(int id) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'سڕینەوەی پەرستار',
      message: 'ئایا دڵنیایت لە سڕینەوەی ئەم پەرستارە؟',
    );
    if (!ok) return;
    try {
      final response = await ApiClient.delete('/admin/nurses/$id');
      if (!mounted) return;
      if (response.statusCode == 204 || response.statusCode == 200) {
        AdminUi.toast(context, 'پەرستار سڕایەوە');
        _fetchNurses();
      } else {
        AdminUi.toast(context, AdminUi.readError(response), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  List<dynamic> _filterList(List<dynamic> list) {
    if (_searchQuery.trim().isEmpty) return list;
    final q = _searchQuery.toLowerCase().trim();
    return list.where((n) {
      final nurse = n['nurse'] is Map ? n['nurse'] as Map : const {};
      final name = (n['name'] ?? '').toString().toLowerCase();
      final phone = (n['phone'] ?? '').toString().toLowerCase();
      final address = (n['address'] ?? nurse['address'] ?? '').toString().toLowerCase();
      return name.contains(q) || phone.contains(q) || address.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final pendingNurses =
        _nurses.where((n) => n['status'] == 'pending').toList();
    final approvedNurses =
        _nurses.where((n) => n['status'] == 'approved').toList();

    final filteredPending = _filterList(pendingNurses);
    final filteredApproved = _filterList(approvedNurses);

    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      appBar: AdminAppBar(
        title: 'admin_health_centers'.tr(),
        subtitle: '${pendingNurses.length} چاوەڕێکراو',
        icon: Iconsax.profile_2user,
        iconColor: const Color(0xFFEC4899),
        iconBackgroundColor: const Color(0xFFFDF2F8),
        showBackButton: !widget.isRoot,
        actions: [
          AdminPdfActions(
            enabled: !_isLoading,
            accentColor: const Color(0xFFEC4899),
            buildPayload: () => _buildNursesPdfPayload(
              pendingNurses: pendingNurses,
              approvedNurses: approvedNurses,
              filteredPending: filteredPending,
              filteredApproved: filteredApproved,
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Search Field ──
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'admin_health_centers_search_hint'.tr(),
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
                          child: Icon(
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

          // ── Tabs ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: const Color(0xFFEC4899),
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
                  Tab(text: 'چاوەڕێکراو (${pendingNurses.length})'),
                  Tab(text: 'پەسەندکراو (${approvedNurses.length})'),
                ],
              ),
            ).animate().fadeIn().slideX(begin: 0.1, end: 0),
          ),
          const SizedBox(height: 16),

          // ── Content ──
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFFEC4899)))
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildNurseList(filteredPending, isPending: true),
                      _buildNurseList(filteredApproved, isPending: false),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNurseList(List<dynamic> list, {required bool isPending}) {
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchNurses,
        color: const Color(0xFFEC4899),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.5,
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Iconsax.profile_remove,
                  color: const Color(0xFFCBD5E1),
                  size: 56,
                ),
                const SizedBox(height: 16),
                Text(
                  isPending
                      ? 'admin_no_pending_health_centers'.tr()
                      : 'admin_no_approved_health_centers'.tr(),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    color: const Color(0xFF94A3B8),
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
      onRefresh: _fetchNurses,
      color: const Color(0xFFEC4899),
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
          final name = user['name'] ?? 'نەزانراو';
          final email = user['email'] ?? '';
          final phone = user['phone'] ?? '';

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: const Color(0xFFFDF2F8),
                      child: const Icon(
                        Iconsax.user,
                        color: Color(0xFFEC4899),
                        size: 22,
                      ),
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
                              color: const Color(0xFF1E293B),
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Icons.email_outlined,
                                  color: Color(0xFF94A3B8),
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    email,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      color: const Color(0xFF94A3B8),
                                      fontSize: 12,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (phone.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Icons.phone_outlined,
                                  color: Color(0xFF94A3B8),
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    phone,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      color: const Color(0xFF94A3B8),
                                      fontSize: 12,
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
                        label: 'وردەکاری پرۆفایل',
                        icon: Iconsax.eye,
                        color: const Color(0xFFEC4899),
                        onTap: () => _showNurseDetails(user, isPending),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isPending)
                      Expanded(
                        child: _buildActionBtn(
                          label: 'پەسەندکردن',
                          icon: Iconsax.tick_circle,
                          color: const Color(0xFF10B981),
                          onTap: () => _approveNurse(user['id']),
                        ),
                      ),
                    if (!isPending)
                      Expanded(
                        child: _buildActionBtn(
                          label: 'ڕەتکردنەوە',
                          icon: Iconsax.close_circle,
                          color: const Color(0xFFF59E0B),
                          onTap: () => _rejectNurse(user['id']),
                        ),
                      ),
                    const SizedBox(width: 8),
                    _buildIconActionBtn(
                      icon: Iconsax.trash,
                      color: const Color(0xFFEF4444),
                      onTap: () => _deleteNurse(user['id']),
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

  void _showNurseDetails(dynamic user, bool isPending) {
    final nurse = user['nurse'] is Map ? user['nurse'] as Map : const {};
    final name = (user['name'] ?? 'نەزانراو').toString().trim();
    final nameKmr = (user['name_kmr'] ?? '').toString().trim();
    final nameEn = (user['name_en'] ?? '').toString().trim();
    final nameAr = (user['name_ar'] ?? '').toString().trim();
    final altNames = [nameKmr, nameEn, nameAr]
        .where((s) => s.isNotEmpty && s != name)
        .toSet()
        .join(' | ');
    final phone = (user['phone'] ?? nurse['phone'] ?? '').toString().trim();
    final email = (user['email'] ?? '').toString().trim();
    final specialty =
        (nurse['specialty'] ?? 'پەرستاری گشتی').toString().trim();
    final specialtyEn = (nurse['specialty_en'] ?? '').toString().trim();
    final bio = (nurse['bio'] ?? '').toString().trim();
    final rawCity = (nurse['city'] ?? '').toString().trim();
    final lang = Localizations.localeOf(context).languageCode;
    final city = rawCity.isNotEmpty
        ? NursingServiceTypes.cityDisplayName(rawCity, localeCode: lang)
        : '';
    final address = (nurse['address'] ?? '').toString().trim();
    final cityAndAddress =
        [city, address].where((s) => s.isNotEmpty).join(' • ');
    final serviceTypeLabel = NursingServiceTypes.label(
      nurse['service_type'],
      localeCode: lang,
    );
    final fee = nurse['fee']?.toString() ?? '';
    final experience = nurse['experience_years']?.toString() ?? '';
    final customServices = nurse['custom_services'] is List
        ? nurse['custom_services'] as List
        : const [];
    final rawCreatedAt =
        (user['created_at'] ?? nurse['created_at'] ?? '').toString().trim();
    final createdAtDisplay = DateFormatUtils.formatIsoShortDate(
      rawCreatedAt,
      localeCode: lang,
    );
    final imagePath = nurse['image_path'] ?? user['profile_image'];

    showAppModalBottomSheet(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;
        final borderCol =
            isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        final sectionCol =
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
        final cardBg =
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
        final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);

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
                        'admin_health_center_profile_details'.tr(),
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
                      accentColor: const Color(0xFFEC4899),
                      buildPayload: () => _buildSingleNursePdfPayload(user),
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
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF831843).withValues(alpha: 0.25)
                              : const Color(0xFFFDF2F8),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFFEC4899).withValues(alpha: 0.4)
                                : const Color(0xFFFCE7F3),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 32,
                              backgroundColor: isDark
                                  ? const Color(0xFFEC4899).withValues(alpha: 0.2)
                                  : const Color(0xFFFCE7F3),
                              backgroundImage:
                                  ApiClient.getImageProvider(imagePath),
                              child: imagePath == null ||
                                      imagePath.toString().isEmpty
                                  ? const Icon(
                                      Iconsax.user,
                                      color: Color(0xFFEC4899),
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
                                      style: const TextStyle(
                                        fontFamily: 'Rabar',
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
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
                                          color: const Color(0xFFFCE7F3),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          specialty +
                                              (specialtyEn.isNotEmpty
                                                  ? ' ($specialtyEn)'
                                                  : ''),
                                          style: const TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFFDB2777),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0D9488)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          serviceTypeLabel,
                                          style: const TextStyle(
                                            fontFamily: 'Rabar',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0D9488),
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
                      Text(
                        'admin_lab_contact_section'.tr(),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: sectionCol,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoTile(
                        icon: Iconsax.call,
                        title: 'admin_lab_phone'.tr(),
                        value: phone.isNotEmpty
                            ? phone
                            : 'admin_lab_not_registered'.tr(),
                      ),
                      _buildInfoTile(
                        icon: Iconsax.sms,
                        title: 'admin_lab_email'.tr(),
                        value: email.isNotEmpty
                            ? email
                            : 'admin_lab_not_registered'.tr(),
                      ),
                      _buildInfoTile(
                        icon: Iconsax.location,
                        title: 'admin_lab_city_address'.tr(),
                        value: cityAndAddress.isNotEmpty
                            ? cityAndAddress
                            : 'admin_lab_not_specified'.tr(),
                      ),
                      if (createdAtDisplay.isNotEmpty)
                        _buildInfoTile(
                          icon: Iconsax.calendar_1,
                          title: 'admin_lab_registered_at'.tr(),
                          value: createdAtDisplay,
                        ),
                      const SizedBox(height: 16),
                      Text(
                        'زانیاریی پیشەیی و خزمەتگوزاری',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: sectionCol,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildInfoTile(
                        icon: Iconsax.hospital,
                        title: 'nursing_type_service_label'.tr(),
                        value: serviceTypeLabel,
                      ),
                      if (experience.isNotEmpty)
                        _buildInfoTile(
                          icon: Iconsax.medal_star,
                          title: 'ساڵانی ئەزموون',
                          value: '$experience ساڵ',
                        ),
                      if (fee.isNotEmpty)
                        _buildInfoTile(
                          icon: Iconsax.money,
                          title: 'کرێی سەردانی ماڵەوە',
                          value: '$fee دینار',
                        ),
                      if (bio.isNotEmpty) ...[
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
                                'دەربارە / بیۆگرافی:',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: sectionCol,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                bio,
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 12.5,
                                  color: primaryText,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (customServices.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        ...customServices.map((rawCs) {
                          final cs = rawCs is Map ? rawCs : const {};
                          final csName = ctx.localizedField(
                            cs,
                            'name',
                            fallback: (cs['name'] ?? '').toString(),
                          );
                          return _buildInfoTile(
                            icon: Iconsax.health,
                            title: csName.isNotEmpty ? csName : 'خزمەتگوزاری',
                            value: '${cs['price'] ?? 0} ${'currency_iqd'.tr()}',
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
                            _approveNurse(user['id']);
                          },
                          icon: const Icon(
                            Iconsax.tick_circle,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'پەسەندکردن',
                            style: TextStyle(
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
                            _rejectNurse(user['id']);
                          },
                          icon: const Icon(
                            Iconsax.close_circle,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'ڕەتکردنەوە',
                            style: TextStyle(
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
                        _deleteNurse(user['id']);
                      },
                      icon: const Icon(
                        Iconsax.trash,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: const Text(
                        'سڕینەوە',
                        style: TextStyle(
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

  Widget _buildInfoTile({required IconData icon, required String title, required String value}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Rabar',
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  AdminReportPayload _buildNursesPdfPayload({
    required List<dynamic> pendingNurses,
    required List<dynamic> approvedNurses,
    required List<dynamic> filteredPending,
    required List<dynamic> filteredApproved,
  }) {
    final lang = Localizations.localeOf(context).languageCode;
    final rowsList = [...filteredPending, ...filteredApproved];
    final availableCount = _nurses.where((u) {
      final n = u is Map && u['nurse'] is Map ? u['nurse'] as Map : const {};
      return n['is_available'] == true;
    }).length;

    return AdminReportPayload(
      reportTitle: 'ڕاپۆرتی ناوەندە تەندروستییەکان و پەرستاران',
      reportSubtitle: 'admin_health_centers'.tr(),
      fileNamePrefix: 'HealthCenters',
      accentColor: AdminReportPdfService.pink,
      badgeLabel: 'ناوەندە تەندروستییەکان',
      localeCode: lang,
      filterNotes: [
        if (_searchQuery.trim().isNotEmpty) 'گەڕان: ${_searchQuery.trim()}',
      ],
      kpis: [
        AdminPdfKpi(
          label: 'کۆی گشتی',
          value: '${_nurses.length}',
          caption: 'ناوەند و پەرستار',
          color: AdminReportPdfService.pink,
        ),
        AdminPdfKpi(
          label: 'پەسەندکراو',
          value: '${approvedNurses.length}',
          caption: 'چالاک لە سیستەم',
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'چاوەڕێکراو',
          value: '${pendingNurses.length}',
          caption: 'پێداچوونەوە',
          color: AdminReportPdfService.amber,
        ),
        AdminPdfKpi(
          label: 'ئێستا لە هێڵ',
          value: '$availableCount',
          caption: 'بەردەست بۆ سەردان',
          color: AdminReportPdfService.blue,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'لیستی ناوەندە تەندروستییەکان و پەرستاران',
          emptyMessage: 'هیچ ناوەندێکی تەندروستی نەدۆزرایەوە',
          columns: const [
            AdminPdfColumn(header: 'ناو / ناوەند', flex: 2.1),
            AdminPdfColumn(header: 'مۆبایل', flex: 1.4),
            AdminPdfColumn(header: 'شار', flex: 1.1),
            AdminPdfColumn(header: 'جۆر', flex: 1.3),
            AdminPdfColumn(header: 'پسپۆڕی', flex: 1.5),
            AdminPdfColumn(header: 'کرێ', flex: 1.1),
            AdminPdfColumn(header: 'دۆخ', flex: 1.1),
          ],
          rows: rowsList.map((raw) {
            final u = raw is Map ? raw : const {};
            final n = u['nurse'] is Map ? u['nurse'] as Map : const {};
            final st = (u['status'] ?? 'approved').toString();
            final isApproved = st == 'approved';
            final city = (n['city'] ?? '').toString().trim().isNotEmpty
                ? NursingServiceTypes.cityDisplayName(n['city'], localeCode: lang)
                : '—';
            final sType = NursingServiceTypes.label(n['service_type'], localeCode: lang);
            final feeVal = AdminReportPdfService.formatIqd(n['fee'], fallback: '—');
            return [
              AdminPdfCell(
                AdminReportPdfService.clean(u['name']),
                bold: true,
              ),
              AdminPdfCell(AdminReportPdfService.clean(u['phone'] ?? n['phone'])),
              AdminPdfCell(city),
              AdminPdfCell(sType),
              AdminPdfCell(AdminReportPdfService.clean(n['specialty'])),
              AdminPdfCell(feeVal),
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

  AdminReportPayload _buildSingleNursePdfPayload(dynamic user) {
    final lang = Localizations.localeOf(context).languageCode;
    final n = user is Map && user['nurse'] is Map ? user['nurse'] as Map : const {};
    final customServices = n['custom_services'] is List ? n['custom_services'] as List : const [];
    final city = (n['city'] ?? '').toString().trim().isNotEmpty
        ? NursingServiceTypes.cityDisplayName(n['city'], localeCode: lang)
        : '—';
    final status = (user['status'] ?? 'approved').toString();

    return AdminReportPayload(
      reportTitle: AdminReportPdfService.clean(user['name']),
      reportSubtitle: 'پڕۆفایلی ناوەندی تەندروستی / پەرستار',
      fileNamePrefix: 'HealthCenter_${user['id'] ?? 'profile'}',
      accentColor: AdminReportPdfService.pink,
      badgeLabel: status == 'approved' ? 'پەسەندکراو' : 'چاوەڕێکراو',
      localeCode: lang,
      infoSectionTitle: 'زانیارییە گشتییەکان',
      infoItems: [
        AdminPdfInfoItem(label: 'ناو', value: AdminReportPdfService.clean(user['name'])),
        AdminPdfInfoItem(label: 'مۆبایل', value: AdminReportPdfService.clean(user['phone'] ?? n['phone'])),
        AdminPdfInfoItem(label: 'ئیمەیڵ', value: AdminReportPdfService.clean(user['email'])),
        AdminPdfInfoItem(
          label: 'جۆری خزمەتگوزاری',
          value: NursingServiceTypes.label(n['service_type'], localeCode: lang),
        ),
        AdminPdfInfoItem(label: 'شار و ناونیشان', value: '$city ${AdminReportPdfService.clean(n['address'], fallback: '')}'.trim()),
        AdminPdfInfoItem(label: 'پسپۆڕی', value: AdminReportPdfService.clean(n['specialty'])),
        AdminPdfInfoItem(
          label: 'ئەزموون',
          value: (n['experience_years'] ?? '').toString().trim().isNotEmpty
              ? '${n['experience_years']} ساڵ'
              : '—',
        ),
        AdminPdfInfoItem(label: 'کرێ', value: AdminReportPdfService.formatIqd(n['fee'])),
        AdminPdfInfoItem(
          label: 'بەرواری تۆماربوون',
          value: AdminReportPdfService.formatDateTime12(
            user['created_at'] ?? n['created_at'],
            localeCode: lang,
          ),
        ),
        AdminPdfInfoItem(
          label: 'دەربارە / بیۆگرافی',
          value: AdminReportPdfService.clean(n['bio']),
        ),
      ],
      sections: [
        if (customServices.isNotEmpty)
          AdminPdfSection(
            title: 'خزمەتگوزارییە تایبەتەکان',
            columns: const [
              AdminPdfColumn(header: 'ناوی خزمەتگوزاری', flex: 2.6),
              AdminPdfColumn(header: 'نرخ', flex: 1.2),
            ],
            rows: customServices.map((raw) {
              final cs = raw is Map ? raw : const {};
              final sName = cs['name'] ?? cs['title'] ?? cs['name_ckb'] ?? '—';
              return [
                AdminPdfCell(AdminReportPdfService.clean(sName), bold: true),
                AdminPdfCell(AdminReportPdfService.formatIqd(cs['price'])),
              ];
            }).toList(),
          ),
      ],
    );
  }
}