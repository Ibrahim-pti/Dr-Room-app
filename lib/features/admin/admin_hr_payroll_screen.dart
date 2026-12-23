import 'dart:convert';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/admin_permissions.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/time_format_utils.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminHrPayrollScreen extends StatefulWidget {
  /// Optional preloaded payload for widget testing.
  final Map<String, dynamic>? initialData;

  const AdminHrPayrollScreen({super.key, this.initialData});

  @override
  State<AdminHrPayrollScreen> createState() => _AdminHrPayrollScreenState();
}

class _AdminHrPayrollScreenState extends State<AdminHrPayrollScreen> {
  static const _accent = Color(0xFF0EA5E9);

  final _searchCtrl = TextEditingController();
  String _selectedMonth = DateFormat('yyyy-MM', 'en').format(DateTime.now());
  String _statusFilter = 'all'; // all | online | late | on_leave | absent
  int _activeTab = 0; // 0 = Attendance & Check-in, 1 = Monthly Payroll

  bool _loading = true;
  String? _error;
  String _clientIp = '';
  int? _myHrStaffId;
  Map<String, dynamic> _officeConfig = {};
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _staff = [];
  List<Map<String, dynamic>> _adminUsers = [];

  String get _localeCode => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    final preloaded = widget.initialData;
    if (preloaded != null) {
      _applyOverview(preloaded);
      _loading = false;
    } else {
      _loadOverview();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applyOverview(Map<String, dynamic> data) {
    _selectedMonth = (data['month'] ?? _selectedMonth).toString();
    _clientIp = (data['client_ip'] ?? '').toString();
    _myHrStaffId = (data['my_hr_staff_id'] as num?)?.toInt();
    _officeConfig = Map<String, dynamic>.from(
      (data['office_config'] as Map?) ?? const {},
    );
    _summary = Map<String, dynamic>.from(
      (data['summary'] as Map?) ?? const {},
    );
    _staff = (data['staff'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    _adminUsers = (data['admin_users'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _loadOverview() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await ApiClient.get('/admin/hr/overview?month=$_selectedMonth');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final data = Map<String, dynamic>.from(
          (decoded['data'] as Map?) ?? const {},
        );
        setState(() {
          _applyOverview(data);
          _loading = false;
        });
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  List<String> _recentMonths() {
    final now = DateTime.now();
    return List.generate(6, (i) {
      final dt = DateTime(now.year, now.month - i, 1);
      return DateFormat('yyyy-MM', 'en').format(dt);
    });
  }

  List<Map<String, dynamic>> get _filteredStaff {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _staff.where((s) {
      if (_statusFilter != 'all' &&
          (s['today_status'] ?? 'absent').toString() != _statusFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (s['full_name'] ?? '').toString().toLowerCase();
      final phone = (s['phone'] ?? '').toString().toLowerCase();
      final dept = (s['department'] ?? '').toString().toLowerCase();
      final role = _jobTitleLabel(s['job_title']?.toString()).toLowerCase();
      return name.contains(q) ||
          phone.contains(q) ||
          dept.contains(q) ||
          role.contains(q);
    }).toList();
  }

  String _jobTitleLabel(String? code) {
    return switch (code) {
      'director' => 'admin_hr_role_director'.tr(),
      'department_head' => 'admin_hr_role_department_head'.tr(),
      'supervisor' => 'admin_hr_role_supervisor'.tr(),
      _ => 'admin_hr_role_staff'.tr(),
    };
  }

  (String, Color, IconData) _statusStyle(String? status) {
    return switch (status) {
      'online' => (
        'admin_hr_status_online'.tr(),
        const Color(0xFF059669),
        Iconsax.wifi,
      ),
      'on_leave' => (
        'admin_hr_status_on_leave'.tr(),
        const Color(0xFF7C3AED),
        Iconsax.calendar_tick,
      ),
      'late' => (
        'admin_hr_status_late'.tr(),
        const Color(0xFFD97706),
        Iconsax.timer_1,
      ),
      _ => (
        'admin_hr_status_absent'.tr(),
        const Color(0xFFEF4444),
        Iconsax.user_remove,
      ),
    };
  }

  String _verificationLabel(String? method) {
    return switch (method) {
      'gps' => 'admin_hr_verify_gps'.tr(),
      'ip' => 'admin_hr_verify_ip'.tr(),
      _ => 'admin_hr_verify_manual'.tr(),
    };
  }

  String _fmtMoney(dynamic val) {
    final n = double.tryParse('$val') ?? 0;
    final formatted = NumberFormat('#,##0', 'en').format(n.round());
    return '$formatted ${'admin_hr_iqd_suffix'.tr()}';
  }

  Future<Position?> _tryGetPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _performCheckIn(int staffId, {bool manualOverride = true}) async {
    final pos = await _tryGetPosition();
    try {
      final res = await ApiClient.post(
        '/admin/hr/attendance/check-in',
        body: {
          'hr_staff_id': staffId,
          if (pos != null) 'lat': pos.latitude,
          if (pos != null) 'lng': pos.longitude,
          'manual_override': manualOverride,
        },
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        final msg = jsonDecode(res.body)['message']?.toString() ?? 'OK';
        AdminUi.toast(context, msg);
        await _loadOverview();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _performCheckOut(int staffId) async {
    final pos = await _tryGetPosition();
    try {
      final res = await ApiClient.post(
        '/admin/hr/attendance/check-out',
        body: {
          'hr_staff_id': staffId,
          if (pos != null) 'lat': pos.latitude,
          if (pos != null) 'lng': pos.longitude,
        },
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        final msg = jsonDecode(res.body)['message']?.toString() ?? 'OK';
        AdminUi.toast(context, msg);
        await _loadOverview();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filteredStaff;
    final canManageStaff = AdminPermissions.can(AdminPermissions.manageStaff);

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'admin_hr_payroll_title'.tr(),
        subtitle: 'admin_hr_payroll_sub'.tr(),
        icon: Iconsax.user_tag,
        iconColor: _accent,
        iconBackgroundColor: _accent.withValues(alpha: 0.1),
        showBackButton: true,
        actions: [
          AdminPdfActions(
            enabled: !_loading,
            accentColor: _accent,
            buildPayload: () => _buildPdfPayload(rows),
          ),
          if (canManageStaff)
            IconButton(
              tooltip: 'admin_hr_office_settings'.tr(),
              onPressed: _openOfficeConfigSheet,
              icon: const Icon(Iconsax.location, color: _accent, size: 20),
            ),
        ],
      ),
      floatingActionButton: canManageStaff
          ? FloatingActionButton.extended(
              onPressed: () => _openStaffFormSheet(),
              backgroundColor: _accent,
              foregroundColor: Colors.white,
              elevation: 0,
              icon: const Icon(Icons.add_rounded),
              label: Text(
                'admin_hr_add_staff'.tr(),
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: AdminUi.subtitle),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _loadOverview,
                        child: Text(
                          'admin_staff_schedule_retry'.tr(),
                          style: const TextStyle(fontFamily: 'Rabar'),
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadOverview,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                    children: [
                      _buildKpiRow(),
                      const SizedBox(height: 12),
                      if (_myHrStaffId != null) ...[
                        _buildMySelfCheckInCard(),
                        const SizedBox(height: 12),
                      ],
                      _buildMonthSelector(),
                      const SizedBox(height: 10),
                      _buildTabSwitch(),
                      const SizedBox(height: 12),
                      _buildSearchField(),
                      const SizedBox(height: 10),
                      _buildStatusFilterBar(),
                      const SizedBox(height: 12),
                      if (rows.isEmpty)
                        _buildEmptyState()
                      else
                        ...rows.map(_buildStaffCard),
                    ],
                  ),
                ),
    );
  }

  Widget _buildMySelfCheckInCard() {
    final myStaff = _staff.where((s) => (s['id'] as num?)?.toInt() == _myHrStaffId).firstOrNull;
    if (myStaff == null) return const SizedBox.shrink();
    final att = myStaff['today_attendance'] as Map?;
    final hasIn = att != null && (att['check_in_at'] ?? '').toString().isNotEmpty;
    final hasOut = att != null && (att['check_out_at'] ?? '').toString().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: _accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Iconsax.finger_scan, size: 20, color: _accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  myStaff['full_name']?.toString() ?? '',
                  style: AdminUi.title.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 2),
                Text(
                  'IP: $_clientIp',
                  style: AdminUi.subtitle.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          if (!hasIn)
            ElevatedButton(
              onPressed: () => _performCheckIn(_myHrStaffId!, manualOverride: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              child: Text(
                'admin_hr_checkin_btn'.tr(),
                style: const TextStyle(fontFamily: 'Rabar', fontSize: 11.5),
              ),
            )
          else if (!hasOut)
            ElevatedButton(
              onPressed: () => _performCheckOut(_myHrStaffId!),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              child: Text(
                'admin_hr_checkout_btn'.tr(),
                style: const TextStyle(fontFamily: 'Rabar', fontSize: 11.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKpiRow() {
    final total = '${_summary['total_staff'] ?? _staff.length}';
    final online = '${_summary['online_count'] ?? 0}';
    final late = '${_summary['late_count'] ?? 0}';
    final onLeave = '${_summary['on_leave_count'] ?? 0}';
    final absent = '${_summary['absent_count'] ?? 0}';
    final totalNet = _fmtMoney(_summary['total_net_payroll'] ?? 0);

    return SingleChildScrollView(
      key: const Key('hr_kpi_scroll'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _kpiTile(
            label: 'admin_hr_kpi_total'.tr(),
            value: total,
            icon: Iconsax.people,
            color: _accent,
            selected: _statusFilter == 'all',
            onTap: () => setState(() => _statusFilter = 'all'),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_hr_kpi_online'.tr(),
            value: online,
            icon: Iconsax.wifi,
            color: const Color(0xFF059669),
            selected: _statusFilter == 'online',
            onTap: () => setState(
              () => _statusFilter = _statusFilter == 'online' ? 'all' : 'online',
            ),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_hr_kpi_late'.tr(),
            value: late,
            icon: Iconsax.timer_1,
            color: const Color(0xFFD97706),
            selected: _statusFilter == 'late',
            onTap: () => setState(
              () => _statusFilter = _statusFilter == 'late' ? 'all' : 'late',
            ),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_hr_kpi_on_leave'.tr(),
            value: onLeave,
            icon: Iconsax.calendar_tick,
            color: const Color(0xFF7C3AED),
            selected: _statusFilter == 'on_leave',
            onTap: () => setState(
              () => _statusFilter =
                  _statusFilter == 'on_leave' ? 'all' : 'on_leave',
            ),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_hr_kpi_absent'.tr(),
            value: absent,
            icon: Iconsax.user_remove,
            color: const Color(0xFFEF4444),
            selected: _statusFilter == 'absent',
            onTap: () => setState(
              () => _statusFilter = _statusFilter == 'absent' ? 'all' : 'absent',
            ),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_hr_kpi_net_payroll'.tr(),
            value: totalNet,
            icon: Iconsax.wallet_check,
            color: const Color(0xFF2563EB),
            width: 162,
          ),
        ],
      ),
    );
  }

  Widget _kpiTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    bool selected = false,
    VoidCallback? onTap,
    double width = 126,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.08)
              : AppColors.getSurface(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : AppColors.getBorder(context),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      height: 1.15,
                      color: color,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10,
                      color: AppColors.getTextSubtitle(context),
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

  Widget _buildMonthSelector() {
    final months = _recentMonths();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: months.map((m) {
          final selected = _selectedMonth == m;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: GestureDetector(
              onTap: () {
                if (_selectedMonth == m) return;
                setState(() => _selectedMonth = m);
                if (widget.initialData == null) _loadOverview();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: selected ? _accent : AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? _accent : AppColors.getBorder(context),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Iconsax.calendar_1,
                      size: 13,
                      color: selected ? Colors.white : _accent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      m,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: selected
                            ? Colors.white
                            : AppColors.getTextTitle(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTabSwitch() {
    return Row(
      children: [
        Expanded(
          child: _tabPill(
            index: 0,
            label: 'admin_hr_tab_attendance'.tr(),
            icon: Iconsax.clock,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _tabPill(
            index: 1,
            label: 'admin_hr_tab_payroll'.tr(),
            icon: Iconsax.wallet_money,
          ),
        ),
      ],
    );
  }

  Widget _tabPill({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final selected = _activeTab == index;
    return GestureDetector(
      onTap: () => setState(() => _activeTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2563EB) : AppColors.getSurface(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : AppColors.getBorder(context),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : const Color(0xFF2563EB),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: selected
                      ? Colors.white
                      : AppColors.getTextTitle(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 19,
            color: AppColors.getTextSubtitle(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 12.5,
                color: AppColors.getTextTitle(context),
              ),
              decoration: InputDecoration(
                hintText: 'admin_hr_search_hint'.tr(),
                hintStyle: AdminUi.subtitle.copyWith(fontSize: 12),
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (_searchCtrl.text.isNotEmpty)
            GestureDetector(
              onTap: () => setState(() => _searchCtrl.clear()),
              child: Icon(
                Icons.close_rounded,
                size: 17,
                color: AppColors.getTextSubtitle(context),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusFilterBar() {
    final items = [
      ('all', 'admin_staff_schedule_att_all'.tr(), _accent),
      ('online', 'admin_hr_status_online'.tr(), const Color(0xFF059669)),
      ('late', 'admin_hr_status_late'.tr(), const Color(0xFFD97706)),
      ('on_leave', 'admin_hr_status_on_leave'.tr(), const Color(0xFF7C3AED)),
      ('absent', 'admin_hr_status_absent'.tr(), const Color(0xFFEF4444)),
    ];

    return SingleChildScrollView(
      key: const Key('hr_status_filter_list'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((entry) {
          final selected = _statusFilter == entry.$1;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: GestureDetector(
              onTap: () => setState(() => _statusFilter = entry.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: selected ? entry.$3 : AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? entry.$3 : AppColors.getBorder(context),
                  ),
                ),
                child: Text(
                  entry.$2,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: selected
                        ? Colors.white
                        : AppColors.getTextTitle(context),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      decoration: AdminUi.cardDecoration,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(
            Iconsax.user_tag,
            size: 36,
            color: AppColors.getTextSubtitle(context),
          ),
          const SizedBox(height: 10),
          Text(
            'admin_hr_empty_title'.tr(),
            style: AdminUi.title.copyWith(fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'admin_hr_empty_sub'.tr(),
            style: AdminUi.subtitle,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(Map<String, dynamic> s) {
    final staffId = (s['id'] as num).toInt();
    final fullName = (s['full_name'] ?? '').toString();
    final phone = (s['phone'] ?? '').toString();
    final department = (s['department'] ?? '').toString();
    final roleLabel = _jobTitleLabel(s['job_title']?.toString());
    final (statusLabel, statusColor, statusIcon) =
        _statusStyle(s['today_status']?.toString());
    final att = s['today_attendance'] as Map?;
    final payroll = Map<String, dynamic>.from((s['payroll'] as Map?) ?? const {});
    final isPaid = payroll['status'] == 'paid';
    final canManageStaff = AdminPermissions.can(AdminPermissions.manageStaff);

    final checkInRaw = att?['check_in_time']?.toString();
    final checkOutRaw = att?['check_out_time']?.toString();
    final checkIn12 = (checkInRaw != null && checkInRaw.isNotEmpty)
        ? TimeFormatUtils.format12TimeString(checkInRaw, localeCode: _localeCode)
        : '—';
    final checkOut12 = (checkOutRaw != null && checkOutRaw.isNotEmpty)
        ? TimeFormatUtils.format12TimeString(checkOutRaw, localeCode: _localeCode)
        : '—';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: AdminUi.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Name, Phone, Role, Department, Status
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  fullName.isNotEmpty ? fullName.characters.first.toUpperCase() : '?',
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: _accent,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fullName,
                      style: AdminUi.title.copyWith(fontSize: 14.5),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _tag(roleLabel, const Color(0xFF6366F1)),
                        if (department.isNotEmpty)
                          _tag(department, const Color(0xFF0EA5E9)),
                        _tag(statusLabel, statusColor, icon: statusIcon),
                      ],
                    ),
                    if (phone.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            Iconsax.call,
                            size: 12,
                            color: AppColors.getTextSubtitle(context),
                          ),
                          const SizedBox(width: 4),
                          Directionality(
                            textDirection: ui.TextDirection.ltr,
                            child: Text(
                              phone,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                color: AppColors.getTextSubtitle(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (canManageStaff)
                PopupMenuButton<String>(
                  onSelected: (val) {
                    if (val == 'edit') {
                      _openStaffFormSheet(existing: s);
                    } else if (val == 'delete') {
                      _confirmDeleteStaff(staffId, fullName);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(
                        'admin_hr_edit_staff'.tr(),
                        style: const TextStyle(fontFamily: 'Rabar'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        'delete'.tr(),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (_activeTab == 0)
            _buildAttendanceTabContent(
              s,
              staffId,
              att,
              checkIn12,
              checkOut12,
              canManageStaff,
            )
          else
            _buildPayrollTabContent(s, staffId, payroll, isPaid),
        ],
      ),
    );
  }

  Widget _buildAttendanceTabContent(
    Map<String, dynamic> s,
    int staffId,
    Map? att,
    String checkIn12,
    String checkOut12,
    bool canManageStaff,
  ) {
    final hasIn = att != null && (att['check_in_at'] ?? '').toString().isNotEmpty;
    final hasOut = att != null && (att['check_out_at'] ?? '').toString().isNotEmpty;
    final otMins = (att?['overtime_minutes'] as num?)?.toInt() ?? 0;
    final verifyMethod = _verificationLabel(att?['verification_method']?.toString());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.getBackground(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.getBorder(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'admin_hr_checkin_time'.tr(),
                      style: AdminUi.subtitle.copyWith(fontSize: 10.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      checkIn12,
                      style: AdminUi.title.copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'admin_hr_checkout_time'.tr(),
                      style: AdminUi.subtitle.copyWith(fontSize: 10.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      checkOut12,
                      style: AdminUi.title.copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _tag(verifyMethod, const Color(0xFF0EA5E9)),
                  if (otMins > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '+${(otMins / 60).toStringAsFixed(1)}h OT',
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF059669),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!hasIn)
              _actionChip(
                label: 'admin_hr_checkin_btn'.tr(),
                icon: Iconsax.login,
                color: const Color(0xFF059669),
                onTap: () => _performCheckIn(staffId, manualOverride: true),
              ),
            if (hasIn && !hasOut)
              _actionChip(
                label: 'admin_hr_checkout_btn'.tr(),
                icon: Iconsax.logout,
                color: const Color(0xFF2563EB),
                onTap: () => _performCheckOut(staffId),
              ),
            if (canManageStaff)
              _actionChip(
                label: 'admin_hr_set_status_btn'.tr(),
                icon: Iconsax.edit_2,
                color: const Color(0xFFD97706),
                onTap: () => _openStatusSheet(s),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPayrollTabContent(
    Map<String, dynamic> s,
    int staffId,
    Map<String, dynamic> payroll,
    bool isPaid,
  ) {
    final adjustments = (s['adjustments'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: AppColors.getBackground(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.getBorder(context)),
          ),
          child: Column(
            children: [
              _payrollRow(
                'admin_hr_base_salary'.tr(),
                _fmtMoney(payroll['base_salary'] ?? 0),
              ),
              const SizedBox(height: 5),
              _payrollRow(
                '${'admin_hr_overtime_label'.tr()} (${payroll['overtime_hours'] ?? 0} ${'admin_hr_overtime_hours_unit'.tr()})',
                '+${_fmtMoney(payroll['overtime_amount'] ?? 0)}',
                valueColor: const Color(0xFF059669),
              ),
              const SizedBox(height: 5),
              _payrollRow(
                'admin_hr_bonus_label'.tr(),
                '+${_fmtMoney(payroll['bonus_amount'] ?? 0)}',
                valueColor: const Color(0xFF0EA5E9),
              ),
              const SizedBox(height: 5),
              _payrollRow(
                'admin_hr_advance_label'.tr(),
                '-${_fmtMoney(payroll['advance_amount'] ?? 0)}',
                valueColor: const Color(0xFFEF4444),
              ),
              const SizedBox(height: 5),
              _payrollRow(
                '${'admin_hr_absence_deduction_label'.tr()} (${payroll['absence_days'] ?? 0} ${'admin_hr_absence_days_unit'.tr()})',
                '-${_fmtMoney(payroll['absence_deduction'] ?? 0)}',
                valueColor: const Color(0xFFEF4444),
              ),
              const Divider(height: 14),
              _payrollRow(
                'admin_hr_net_salary_label'.tr(),
                _fmtMoney(payroll['net_salary'] ?? 0),
                isBold: true,
                valueColor: const Color(0xFF2563EB),
              ),
            ],
          ),
        ),
        if (adjustments.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: adjustments.map((a) {
              final isDeduct = a['type'] == 'advance' || a['type'] == 'deduction';
              final c = isDeduct ? const Color(0xFFEF4444) : const Color(0xFF0EA5E9);
              final prefix = isDeduct ? '-' : '+';
              final note = (a['note'] ?? '').toString().trim();
              final text = note.isNotEmpty
                  ? '$prefix${_fmtMoney(a['amount'])} ($note)'
                  : '$prefix${_fmtMoney(a['amount'])}';
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: c,
                      ),
                    ),
                    if (!isPaid && a['id'] != null) ...[
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: () => _deleteAdjustment((a['id'] as num).toInt()),
                        child: Icon(Icons.close_rounded, size: 13, color: c),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 10),
        if (isPaid)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF059669).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: const Color(0xFF059669).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Color(0xFF059669),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${'admin_hr_paid_badge'.tr()} • ${'admin_hr_recorded_in_expenses'.tr()}',
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF059669),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _actionChip(
                label: 'admin_hr_add_bonus_btn'.tr(),
                icon: Iconsax.add_circle,
                color: const Color(0xFF0EA5E9),
                onTap: () => _openAdjustmentSheet(staffId, s['full_name'].toString(), 'bonus'),
              ),
              _actionChip(
                label: 'admin_hr_add_advance_btn'.tr(),
                icon: Iconsax.minus_cirlce,
                color: const Color(0xFFEF4444),
                onTap: () => _openAdjustmentSheet(staffId, s['full_name'].toString(), 'advance'),
              ),
              _actionChip(
                label: 'admin_hr_add_deduction_btn'.tr(),
                icon: Iconsax.user_remove,
                color: const Color(0xFFDC2626),
                onTap: () => _openAdjustmentSheet(staffId, s['full_name'].toString(), 'deduction'),
              ),
              ElevatedButton.icon(
                onPressed: () => _confirmPayPayroll(staffId, s['full_name'].toString(), payroll),
                icon: const Icon(Icons.check_rounded, size: 16),
                label: Text(
                  'admin_hr_mark_paid_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _payrollRow(
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: isBold ? 12.5 : 11.5,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              color: isBold
                  ? AppColors.getTextTitle(context)
                  : AppColors.getTextSubtitle(context),
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: isBold ? 13 : 11.5,
            fontWeight: FontWeight.bold,
            color: valueColor ?? AppColors.getTextTitle(context),
          ),
        ),
      ],
    );
  }

  Widget _actionChip({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tag(String text, Color color, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAdjustment(int id) async {
    try {
      final res = await ApiClient.delete('/admin/hr/adjustments/$id');
      if (!mounted) return;
      if (res.statusCode == 200) {
        await _loadOverview();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _confirmPayPayroll(
    int staffId,
    String fullName,
    Map<String, dynamic> payroll,
  ) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'admin_hr_pay_confirm_title'.tr(),
      message: 'admin_hr_pay_confirm_msg'.tr(
        args: [fullName, _selectedMonth, _fmtMoney(payroll['net_salary'] ?? 0)],
      ),
      confirmLabel: 'admin_hr_mark_paid_btn'.tr(),
    );
    if (!ok || !mounted) return;

    try {
      final res = await ApiClient.post(
        '/admin/hr/payroll/pay',
        body: {'hr_staff_id': staffId, 'month': _selectedMonth},
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        AdminUi.toast(context, 'admin_hr_recorded_in_expenses'.tr());
        await _loadOverview();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _confirmDeleteStaff(int staffId, String name) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'admin_hr_delete_staff_title'.tr(),
      message: 'admin_hr_delete_staff_msg'.tr(args: [name]),
    );
    if (!ok || !mounted) return;

    try {
      final res = await ApiClient.delete('/admin/hr/staff/$staffId');
      if (!mounted) return;
      if (res.statusCode == 200) {
        await _loadOverview();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _openAdjustmentSheet(
    int staffId,
    String fullName,
    String type,
  ) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var saving = false;

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${switch (type) { 'advance' => 'admin_hr_add_advance_btn'.tr(), 'deduction' => 'admin_hr_add_deduction_btn'.tr(), _ => 'admin_hr_add_bonus_btn'.tr() }} • $fullName',
                  style: AdminUi.title.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_amount_iqd'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_note'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                          if (amt <= 0) return;
                          setModalState(() => saving = true);
                          try {
                            final res = await ApiClient.post(
                              '/admin/hr/adjustments',
                              body: {
                                'hr_staff_id': staffId,
                                'month': _selectedMonth,
                                'type': type,
                                'amount': amt,
                                'note': noteCtrl.text.trim(),
                              },
                            );
                            if (!ctx.mounted) return;
                            if (res.statusCode == 201 || res.statusCode == 200) {
                              Navigator.pop(ctx);
                              if (mounted) await _loadOverview();
                            } else {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, AdminUi.readError(res), isError: true);
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, '$e', isError: true);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'admin_hr_save'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    amountCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _openStatusSheet(Map<String, dynamic> s) async {
    final staffId = (s['id'] as num).toInt();
    var status = (s['today_status'] ?? 'online').toString();
    final att = s['today_attendance'] as Map?;
    final inCtrl = TextEditingController(
      text: (att?['check_in_time'] ?? s['shift_start'] ?? '08:30').toString(),
    );
    final outCtrl = TextEditingController(
      text: (att?['check_out_time'] ?? '').toString(),
    );
    final noteCtrl = TextEditingController(
      text: (att?['notes'] ?? '').toString(),
    );
    var saving = false;

    final statuses = [
      ('online', 'admin_hr_status_online'.tr(), const Color(0xFF059669)),
      ('on_leave', 'admin_hr_status_on_leave'.tr(), const Color(0xFF7C3AED)),
      ('late', 'admin_hr_status_late'.tr(), const Color(0xFFD97706)),
      ('absent', 'admin_hr_status_absent'.tr(), const Color(0xFFEF4444)),
    ];

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${'admin_hr_set_status_btn'.tr()} • ${s['full_name']}',
                  style: AdminUi.title.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: statuses.map((item) {
                    final selected = status == item.$1;
                    return GestureDetector(
                      onTap: () => setModalState(() => status = item.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? item.$3
                              : AppColors.getSurface(ctx),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? item.$3
                                : AppColors.getBorder(ctx),
                          ),
                        ),
                        child: Text(
                          item.$2,
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: selected
                                ? Colors.white
                                : AppColors.getTextTitle(ctx),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: inCtrl,
                        decoration: InputDecoration(
                          labelText: '${'admin_hr_checkin_time'.tr()} (HH:MM)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: outCtrl,
                        decoration: InputDecoration(
                          labelText: '${'admin_hr_checkout_time'.tr()} (HH:MM)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_note'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setModalState(() => saving = true);
                          try {
                            final res = await ApiClient.post(
                              '/admin/hr/attendance/status',
                              body: {
                                'hr_staff_id': staffId,
                                'status': status,
                                if (inCtrl.text.trim().isNotEmpty)
                                  'check_in_time': inCtrl.text.trim(),
                                if (outCtrl.text.trim().isNotEmpty)
                                  'check_out_time': outCtrl.text.trim(),
                                'notes': noteCtrl.text.trim(),
                              },
                            );
                            if (!ctx.mounted) return;
                            if (res.statusCode == 200) {
                              Navigator.pop(ctx);
                              if (mounted) await _loadOverview();
                            } else {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, AdminUi.readError(res), isError: true);
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, '$e', isError: true);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'admin_hr_save'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    inCtrl.dispose();
    outCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _openStaffFormSheet({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: (existing?['full_name'] ?? '').toString(),
    );
    final phoneCtrl = TextEditingController(
      text: (existing?['phone'] ?? '').toString(),
    );
    final deptCtrl = TextEditingController(
      text: (existing?['department'] ?? '').toString(),
    );
    final salaryCtrl = TextEditingController(
      text: existing != null ? '${existing['base_salary'] ?? 0}' : '',
    );
    final otRateCtrl = TextEditingController(
      text: existing != null ? '${existing['overtime_hourly_rate'] ?? 0}' : '0',
    );
    final bonusCtrl = TextEditingController(
      text: existing != null ? '${existing['monthly_bonus_default'] ?? 0}' : '0',
    );
    final shiftStartCtrl = TextEditingController(
      text: (existing?['shift_start'] ?? '08:30').toString(),
    );
    final shiftEndCtrl = TextEditingController(
      text: (existing?['shift_end'] ?? '16:30').toString(),
    );
    final graceCtrl = TextEditingController(
      text: (existing?['late_grace_minutes'] ?? 15).toString(),
    );

    var jobTitle = (existing?['job_title'] ?? 'supervisor').toString();
    int? linkedUserId = (existing?['user_id'] as num?)?.toInt();
    var saving = false;

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEdit ? 'admin_hr_edit_staff'.tr() : 'admin_hr_add_staff'.tr(),
                  style: AdminUi.title.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_full_name'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_phone'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: jobTitle,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_job_title'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'director',
                      child: Text('admin_hr_role_director'.tr()),
                    ),
                    DropdownMenuItem(
                      value: 'department_head',
                      child: Text('admin_hr_role_department_head'.tr()),
                    ),
                    DropdownMenuItem(
                      value: 'supervisor',
                      child: Text('admin_hr_role_supervisor'.tr()),
                    ),
                    DropdownMenuItem(
                      value: 'staff',
                      child: Text('admin_hr_role_staff'.tr()),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => jobTitle = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deptCtrl,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_department'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (_adminUsers.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: _adminUsers.any((u) => (u['id'] as num?)?.toInt() == linkedUserId)
                        ? linkedUserId
                        : null,
                    decoration: InputDecoration(
                      labelText: 'admin_hr_linked_account'.tr(),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text('admin_hr_no_linked_account'.tr()),
                      ),
                      ..._adminUsers.map((u) {
                        final uid = (u['id'] as num).toInt();
                        return DropdownMenuItem<int?>(
                          value: uid,
                          child: Text('${u['name']} (${u['phone'] ?? ''})'),
                        );
                      }),
                    ],
                    onChanged: (v) => setModalState(() => linkedUserId = v),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: salaryCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'admin_hr_base_salary'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: otRateCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'admin_hr_overtime_rate'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: bonusCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'admin_hr_default_bonus'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: graceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'admin_hr_grace_minutes'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: shiftStartCtrl,
                        decoration: InputDecoration(
                          labelText: 'admin_hr_shift_start'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: shiftEndCtrl,
                        decoration: InputDecoration(
                          labelText: 'admin_hr_shift_end'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty ||
                              phoneCtrl.text.trim().isEmpty ||
                              deptCtrl.text.trim().isEmpty) {
                            return;
                          }
                          setModalState(() => saving = true);
                          final body = {
                            'user_id': linkedUserId,
                            'full_name': nameCtrl.text.trim(),
                            'phone': phoneCtrl.text.trim(),
                            'job_title': jobTitle,
                            'department': deptCtrl.text.trim(),
                            'base_salary': double.tryParse(salaryCtrl.text.trim()) ?? 0,
                            'overtime_hourly_rate':
                                double.tryParse(otRateCtrl.text.trim()) ?? 0,
                            'monthly_bonus_default':
                                double.tryParse(bonusCtrl.text.trim()) ?? 0,
                            'shift_start': shiftStartCtrl.text.trim(),
                            'shift_end': shiftEndCtrl.text.trim(),
                            'late_grace_minutes':
                                int.tryParse(graceCtrl.text.trim()) ?? 15,
                          };
                          try {
                            final res = isEdit
                                ? await ApiClient.put(
                                    '/admin/hr/staff/${existing['id']}',
                                    body: body,
                                  )
                                : await ApiClient.post('/admin/hr/staff', body: body);
                            if (!ctx.mounted) return;
                            if (res.statusCode == 200 || res.statusCode == 201) {
                              Navigator.pop(ctx);
                              if (mounted) await _loadOverview();
                            } else {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, AdminUi.readError(res), isError: true);
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, '$e', isError: true);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'admin_hr_save'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
    deptCtrl.dispose();
    salaryCtrl.dispose();
    otRateCtrl.dispose();
    bonusCtrl.dispose();
    shiftStartCtrl.dispose();
    shiftEndCtrl.dispose();
    graceCtrl.dispose();
  }

  Future<void> _openOfficeConfigSheet() async {
    final nameCtrl = TextEditingController(
      text: (_officeConfig['office_name'] ?? 'DrRoom HQ').toString(),
    );
    final latCtrl = TextEditingController(
      text: (_officeConfig['office_lat'] ?? '').toString(),
    );
    final lngCtrl = TextEditingController(
      text: (_officeConfig['office_lng'] ?? '').toString(),
    );
    final radiusCtrl = TextEditingController(
      text: (_officeConfig['office_radius_meters'] ?? 250).toString(),
    );
    final ipsCtrl = TextEditingController(
      text: ((_officeConfig['allowed_ips'] as List?) ?? const []).join(', '),
    );
    var enforce = _officeConfig['enforce_verification'] == true;
    var saving = false;

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'admin_hr_office_settings'.tr(),
                  style: AdminUi.title.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'admin_hr_office_settings_sub'.tr(),
                  style: AdminUi.subtitle,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_office_name'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'admin_hr_office_lat'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'admin_hr_office_lng'.tr(),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final pos = await _tryGetPosition();
                    if (pos != null) {
                      setModalState(() {
                        latCtrl.text = pos.latitude.toStringAsFixed(6);
                        lngCtrl.text = pos.longitude.toStringAsFixed(6);
                      });
                    }
                  },
                  icon: const Icon(Iconsax.gps, size: 16),
                  label: Text('admin_hr_use_current_gps'.tr()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: radiusCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_office_radius'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ipsCtrl,
                  decoration: InputDecoration(
                    labelText: 'admin_hr_allowed_ips'.tr(),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (_clientIp.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${'admin_hr_current_ip'.tr()}: $_clientIp',
                          style: AdminUi.subtitle.copyWith(fontSize: 11),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          final existing = ipsCtrl.text
                              .split(',')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                          if (!existing.contains(_clientIp)) {
                            existing.add(_clientIp);
                            ipsCtrl.text = existing.join(', ');
                          }
                        },
                        child: Text('admin_hr_add_current_ip'.tr()),
                      ),
                    ],
                  ),
                ],
                SwitchListTile(
                  value: enforce,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'admin_hr_enforce_verification'.tr(),
                    style: AdminUi.title.copyWith(fontSize: 12.5),
                  ),
                  onChanged: (v) => setModalState(() => enforce = v),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setModalState(() => saving = true);
                          try {
                            final res = await ApiClient.post(
                              '/admin/hr/office-config',
                              body: {
                                'office_name': nameCtrl.text.trim(),
                                if (latCtrl.text.trim().isNotEmpty)
                                  'office_lat': double.tryParse(latCtrl.text.trim()),
                                if (lngCtrl.text.trim().isNotEmpty)
                                  'office_lng': double.tryParse(lngCtrl.text.trim()),
                                'office_radius_meters':
                                    int.tryParse(radiusCtrl.text.trim()) ?? 250,
                                'allowed_ips': ipsCtrl.text.trim(),
                                'enforce_verification': enforce,
                              },
                            );
                            if (!ctx.mounted) return;
                            if (res.statusCode == 200) {
                              Navigator.pop(ctx);
                              if (mounted) await _loadOverview();
                            } else {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, AdminUi.readError(res), isError: true);
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setModalState(() => saving = false);
                              AdminUi.toast(ctx, '$e', isError: true);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'admin_hr_save'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    latCtrl.dispose();
    lngCtrl.dispose();
    radiusCtrl.dispose();
    ipsCtrl.dispose();
  }

  AdminReportPayload _buildPdfPayload(List<Map<String, dynamic>> rows) {
    return AdminReportPayload(
      reportTitle: 'admin_hr_payroll_title'.tr(),
      reportSubtitle: _selectedMonth,
      fileNamePrefix: 'HR_Payroll_$_selectedMonth',
      accentColor: AdminReportPdfService.blue,
      badgeLabel: _selectedMonth,
      localeCode: _localeCode,
      kpis: [
        AdminPdfKpi(
          label: 'admin_hr_kpi_total'.tr(),
          value: '${_summary['total_staff'] ?? rows.length}',
          color: AdminReportPdfService.blue,
        ),
        AdminPdfKpi(
          label: 'admin_hr_kpi_online'.tr(),
          value: '${_summary['online_count'] ?? 0}',
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'admin_hr_kpi_late'.tr(),
          value: '${_summary['late_count'] ?? 0}',
          color: AdminReportPdfService.amber,
        ),
        AdminPdfKpi(
          label: 'admin_hr_kpi_net_payroll'.tr(),
          value: _fmtMoney(_summary['total_net_payroll'] ?? 0),
          color: AdminReportPdfService.indigo,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: '${'admin_hr_payroll_title'.tr()} ($_selectedMonth)',
          emptyMessage: 'admin_hr_empty_title'.tr(),
          columns: [
            AdminPdfColumn(header: 'admin_hr_full_name'.tr(), flex: 1.8),
            AdminPdfColumn(header: 'admin_hr_job_title'.tr(), flex: 1.3),
            AdminPdfColumn(header: 'admin_hr_base_salary'.tr(), flex: 1.2),
            AdminPdfColumn(header: 'admin_hr_overtime_label'.tr(), flex: 1.1),
            AdminPdfColumn(header: 'admin_hr_advance_label'.tr(), flex: 1.1),
            AdminPdfColumn(header: 'admin_hr_net_salary_label'.tr(), flex: 1.3),
          ],
          rows: rows.map((s) {
            final p = Map<String, dynamic>.from((s['payroll'] as Map?) ?? const {});
            return [
              AdminPdfCell(AdminReportPdfService.clean(s['full_name']), bold: true),
              AdminPdfCell(_jobTitleLabel(s['job_title']?.toString())),
              AdminPdfCell(_fmtMoney(p['base_salary'] ?? 0)),
              AdminPdfCell(_fmtMoney(p['overtime_amount'] ?? 0)),
              AdminPdfCell(_fmtMoney(p['advance_amount'] ?? 0)),
              AdminPdfCell(_fmtMoney(p['net_salary'] ?? 0), bold: true),
            ];
          }).toList(),
        ),
      ],
    );
  }
}
