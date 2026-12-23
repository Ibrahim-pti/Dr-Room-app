import 'dart:convert';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/time_format_utils.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'staff_schedule_helper.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminStaffScheduleScreen extends StatefulWidget {
  final bool embedded;
  final int? initialDriverId;

  /// Optional preloaded drivers list (primarily for widget tests).
  final List<Map<String, dynamic>>? initialDrivers;

  const AdminStaffScheduleScreen({
    super.key,
    this.embedded = false,
    this.initialDriverId,
    this.initialDrivers,
  });

  @override
  State<AdminStaffScheduleScreen> createState() =>
      _AdminStaffScheduleScreenState();
}

class _AdminStaffScheduleScreenState extends State<AdminStaffScheduleScreen> {
  static const _accent = Color(0xFF2563EB);

  final _searchCtrl = TextEditingController();
  String _roleFilter = StaffScheduleHelper.roleAll;
  String _attendanceFilter = StaffScheduleHelper.attendanceAll;
  String _selectedDay = StaffScheduleHelper.resolveTodayDayOfWeek(const []);
  bool _daySelectedManually = false;
  String _selectedShift = StaffScheduleHelper.shiftAll;
  bool _showOffDutyOnEmpty = false;

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _allDrivers = [];
  bool _openedInitial = false;

  String get _localeCode => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    final preloaded = widget.initialDrivers;
    if (preloaded != null) {
      _allDrivers = preloaded.map((e) => Map<String, dynamic>.from(e)).toList();
      _selectedDay = StaffScheduleHelper.resolveTodayDayOfWeek(_allDrivers);
      _isLoading = false;
    } else {
      _loadDrivers();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AdminStaffScheduleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDriverId != null &&
        widget.initialDriverId != oldWidget.initialDriverId) {
      final match = _allDrivers.where(
        (d) => (d['id'] as num?)?.toInt() == widget.initialDriverId,
      );
      if (match.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openDriverSheet(match.first);
        });
      }
    }
  }

  String _dayLabel(dynamic dayOfWeek) {
    final key =
        StaffScheduleHelper.dayTranslationKeys[dayOfWeek?.toString() ?? ''];
    return key != null ? key.tr() : (dayOfWeek?.toString() ?? '');
  }

  String _roleLabel(Map<String, dynamic> d) {
    final role = (d['applicant_role'] ?? 'phlebotomist')
        .toString()
        .toLowerCase();
    return switch (role) {
      'mobile_nurse' => 'admin_staff_schedule_role_nurse'.tr(),
      'phlebotomist' => 'admin_staff_schedule_role_lab'.tr(),
      'both' => 'admin_staff_schedule_role_both'.tr(),
      'courier' => 'admin_staff_schedule_role_courier'.tr(),
      _ => 'admin_staff_schedule_delivery_badge'.tr(),
    };
  }

  Color _roleColor(Map<String, dynamic> d) {
    final role = (d['applicant_role'] ?? 'phlebotomist')
        .toString()
        .toLowerCase();
    return switch (role) {
      'mobile_nurse' => const Color(0xFF0D9488),
      'phlebotomist' => const Color(0xFF8B5CF6),
      'both' => _accent,
      _ => const Color(0xFF64748B),
    };
  }

  String _workDaysLabel(String? w) => switch (w) {
        'daily' => 'admin_staff_schedule_days_daily'.tr(),
        'weekdays' => 'admin_staff_schedule_days_weekdays'.tr(),
        'part_time' => 'admin_staff_schedule_days_part'.tr(),
        _ => 'admin_staff_schedule_days_daily'.tr(),
      };

  (String, Color) _dutyInfo(String? duty) => switch (duty) {
        'available' => (
            'admin_staff_schedule_duty_online'.tr(),
            const Color(0xFF10B981)
          ),
        'busy' => (
            'admin_staff_schedule_duty_busy'.tr(),
            const Color(0xFFF59E0B)
          ),
        _ => (
            'admin_staff_schedule_duty_offline'.tr(),
            const Color(0xFF94A3B8)
          ),
      };

  Future<void> _loadDrivers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await ApiClient.get('/admin/schedules/providers?type=driver');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = (decoded['data'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        setState(() {
          _allDrivers = list;
          if (!_daySelectedManually) {
            _selectedDay = StaffScheduleHelper.resolveTodayDayOfWeek(list);
          }
          _ensureValidSelectedShift();
          _isLoading = false;
        });

        if (!_openedInitial && widget.initialDriverId != null) {
          final match = list.where(
            (d) => (d['id'] as num?)?.toInt() == widget.initialDriverId,
          );
          if (match.isNotEmpty) {
            _openedInitial = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _openDriverSheet(match.first);
            });
          }
        }
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _isLoading = false;
        });
      }
    }
  }

  void _ensureValidSelectedShift() {
    final shifts = StaffScheduleHelper.dynamicShiftsForDay(
      _allDrivers,
      dayOfWeek: _selectedDay,
      roleFilter: _roleFilter,
    );
    if (!shifts.any((s) => s.key == _selectedShift)) {
      _selectedShift = StaffScheduleHelper.shiftAll;
    }
  }

  void _selectRole(String role) {
    setState(() {
      _roleFilter = role;
      _showOffDutyOnEmpty = false;
      _ensureValidSelectedShift();
    });
  }

  void _selectDay(String day) {
    setState(() {
      _selectedDay = day;
      _daySelectedManually = true;
      _selectedShift = StaffScheduleHelper.shiftAll;
      _showOffDutyOnEmpty = false;
    });
  }

  void _selectShift(String shiftKey) {
    setState(() {
      _selectedShift = shiftKey;
      _showOffDutyOnEmpty = false;
    });
  }

  Future<void> _openDriverSheet(Map<String, dynamic> summary) async {
    final userId = (summary['id'] as num).toInt();
    await showAppModalBottomSheet<void>(
      context: context,
      builder: (_) => _DriverScheduleDetailSheet(
        userId: userId,
        summary: summary,
        initialSelectedDay: _selectedDay,
        dayLabel: _dayLabel,
        roleLabel: _roleLabel(summary),
        roleColor: _roleColor(summary),
        shiftLabel: StaffScheduleHelper.shiftTitleKey(
          summary['availability_shift']?.toString(),
        ).tr(),
        workDaysLabel: _workDaysLabel(summary['work_days']?.toString()),
        onSaved: _loadDrivers,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final todayDow = StaffScheduleHelper.resolveTodayDayOfWeek(_allDrivers);
    final shiftTabs = StaffScheduleHelper.dynamicShiftsForDay(
      _allDrivers,
      dayOfWeek: _selectedDay,
      roleFilter: _roleFilter,
    );

    final rows = StaffScheduleHelper.filterDrivers(
      _allDrivers,
      roleFilter: _roleFilter,
      selectedDay: _selectedDay,
      selectedShift: _selectedShift,
      attendanceFilter: _attendanceFilter,
      query: _searchCtrl.text,
      includeOffDuty: _showOffDutyOnEmpty,
    );

    final offDutyRoleCount = _allDrivers
        .where(
          (d) =>
              StaffScheduleHelper.matchesRoleFilter(d, _roleFilter) &&
              !StaffScheduleHelper.isWorkingOnDay(d, _selectedDay),
        )
        .length;

    final onShiftCount = StaffScheduleHelper.countForAttendance(
      _allDrivers,
      StaffScheduleHelper.attendanceOnShift,
    );
    final onlineCount = StaffScheduleHelper.countForAttendance(
      _allDrivers,
      StaffScheduleHelper.attendanceOnline,
    );
    final leaveCount = StaffScheduleHelper.countForAttendance(
      _allDrivers,
      StaffScheduleHelper.attendanceLeave,
    );
    final absentCount = StaffScheduleHelper.countForAttendance(
      _allDrivers,
      StaffScheduleHelper.attendanceAbsent,
    );

    final body = _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: AdminUi.subtitle),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _loadDrivers,
                      child: Text(
                        'admin_staff_schedule_retry'.tr(),
                        style: const TextStyle(fontFamily: 'Rabar'),
                      ),
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadDrivers,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    _buildHeaderBanner(),
                    const SizedBox(height: 10),
                    _buildKpiRow(
                      onShiftCount,
                      onlineCount,
                      leaveCount,
                      absentCount,
                    ),
                    const SizedBox(height: 12),
                    _buildSearchField(),
                    const SizedBox(height: 10),
                    _buildRoleFilterBar(),
                    const SizedBox(height: 12),
                    _buildAttendanceFilterBar(),
                    const SizedBox(height: 14),
                    _buildWeekDaysSelector(todayDow),
                    const SizedBox(height: 12),
                    _buildDynamicShiftsSelector(shiftTabs),
                    const SizedBox(height: 12),
                    if (rows.isEmpty)
                      _buildEmptyState(offDutyRoleCount)
                    else
                      ...rows.map((d) => _buildStaffCard(d, todayDow)),
                  ],
                ),
              );

    if (widget.embedded) {
      return Material(type: MaterialType.transparency, child: body);
    }

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'admin_staff_schedule_title'.tr(),
        subtitle: 'admin_staff_schedule_screen_sub'.tr(),
        icon: Iconsax.truck_fast,
        iconColor: _accent,
        iconBackgroundColor: _accent.withValues(alpha: 0.1),
        showBackButton: true,
        actions: [
          AdminPdfActions(
            enabled: !_isLoading,
            accentColor: _accent,
            buildPayload: () => _buildSchedulePdfPayload(
              rows,
              onShiftCount,
              onlineCount,
              leaveCount,
              absentCount,
            ),
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildHeaderBanner() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Iconsax.calendar_tick,
            color: _accent,
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'admin_staff_schedule_header_title'.tr(),
                style: AdminUi.title.copyWith(fontSize: 14),
              ),
              Text(
                'admin_staff_schedule_header_sub'.tr(),
                style: AdminUi.subtitle.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
        if (widget.embedded)
          AdminPdfActions(
            compact: true,
            enabled: !_isLoading,
            accentColor: _accent,
            buildPayload: () {
              final rows = StaffScheduleHelper.filterDrivers(
                _allDrivers,
                roleFilter: _roleFilter,
                selectedDay: _selectedDay,
                selectedShift: _selectedShift,
                attendanceFilter: _attendanceFilter,
                query: _searchCtrl.text,
                includeOffDuty: _showOffDutyOnEmpty,
              );
              final onShift = StaffScheduleHelper.countForAttendance(
                _allDrivers,
                StaffScheduleHelper.attendanceOnShift,
              );
              final online = StaffScheduleHelper.countForAttendance(
                _allDrivers,
                StaffScheduleHelper.attendanceOnline,
              );
              final leave = StaffScheduleHelper.countForAttendance(
                _allDrivers,
                StaffScheduleHelper.attendanceLeave,
              );
              final absent = StaffScheduleHelper.countForAttendance(
                _allDrivers,
                StaffScheduleHelper.attendanceAbsent,
              );
              return _buildSchedulePdfPayload(
                rows,
                onShift,
                online,
                leave,
                absent,
              );
            },
          ),
        IconButton(
          tooltip: 'admin_staff_schedule_refresh'.tr(),
          onPressed: _loadDrivers,
          icon: const Icon(
            Icons.refresh_rounded,
            size: 20,
            color: _accent,
          ),
        ),
      ],
    );
  }

  AdminReportPayload _buildSchedulePdfPayload(
    List<Map<String, dynamic>> rows,
    int onShiftCount,
    int onlineCount,
    int leaveCount,
    int absentCount,
  ) {
    final locale = _localeCode;
    return AdminReportPayload(
      reportTitle: 'خشتەی شەفت و کارمەندان',
      reportSubtitle: 'ڕۆژ: ${_dayLabel(_selectedDay)}',
      fileNamePrefix: 'StaffSchedule_$_selectedDay',
      accentColor: AdminReportPdfService.blue,
      badgeLabel: _dayLabel(_selectedDay),
      localeCode: locale,
      filterNotes: [
        if (_roleFilter != StaffScheduleHelper.roleAll) 'بەش: $_roleFilter',
        if (_attendanceFilter != StaffScheduleHelper.attendanceAll)
          'ئامادەبوون: ${StaffScheduleHelper.attendanceTranslationKey(_attendanceFilter).tr()}',
        if (_selectedShift != StaffScheduleHelper.shiftAll)
          'شەفت: ${StaffScheduleHelper.shiftTitleKey(_selectedShift).tr()}',
        if (_searchCtrl.text.trim().isNotEmpty) 'گەڕان: ${_searchCtrl.text.trim()}',
      ],
      kpis: [
        AdminPdfKpi(
          label: 'admin_staff_schedule_kpi_total'.tr(),
          value: '${_allDrivers.length}',
          color: AdminReportPdfService.blue,
        ),
        AdminPdfKpi(
          label: 'admin_staff_schedule_kpi_on_shift'.tr(),
          value: '$onShiftCount',
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'admin_staff_schedule_kpi_online'.tr(),
          value: '$onlineCount',
          color: AdminReportPdfService.teal,
        ),
        AdminPdfKpi(
          label: 'admin_staff_schedule_kpi_leave'.tr(),
          value: '$leaveCount',
          color: AdminReportPdfService.amber,
        ),
        AdminPdfKpi(
          label: 'admin_staff_schedule_kpi_absent'.tr(),
          value: '$absentCount',
          color: AdminReportPdfService.red,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'خشتەی ستاف بۆ ڕۆژی ${_dayLabel(_selectedDay)}',
          emptyMessage: 'هیچ ستافێک بۆ ئەم ڕۆژ و شەفتە نەدۆزرایەوە',
          columns: const [
            AdminPdfColumn(header: 'ناو', flex: 1.9),
            AdminPdfColumn(header: 'مۆبایل', flex: 1.3),
            AdminPdfColumn(header: 'بەش', flex: 1.2),
            AdminPdfColumn(header: 'شەفت', flex: 1.1),
            AdminPdfColumn(header: 'کات (١٢ سەعاتی)', flex: 1.7),
            AdminPdfColumn(header: 'دۆخ', flex: 1.2),
          ],
          rows: rows.map((d) {
            final dayInfo = StaffScheduleHelper.dayScheduleFor(d, _selectedDay);
            final dayIsOpen = dayInfo['is_available'] == true;
            final range12 = dayIsOpen
                ? TimeFormatUtils.format12Range(
                    dayInfo['start_time'].toString(),
                    dayInfo['end_time'].toString(),
                    localeCode: locale,
                  )
                : 'پشوو / نەکارە';
            final shiftTitle = StaffScheduleHelper.shiftTitleKey(
              dayInfo['shift_key'].toString(),
            ).tr();
            final (statusLabel, _) = _attendanceBadgeFor(d);
            return [
              AdminPdfCell(AdminReportPdfService.clean(d['name']), bold: true),
              AdminPdfCell(AdminReportPdfService.clean(d['phone'])),
              AdminPdfCell(_roleLabel(d)),
              AdminPdfCell(dayIsOpen ? shiftTitle : 'پشوو'),
              AdminPdfCell(range12),
              AdminPdfCell(
                statusLabel,
                bold: true,
                color: StaffScheduleHelper.isAbsent(d)
                    ? AdminReportPdfService.red
                    : (StaffScheduleHelper.isOnLeaveOrPending(d)
                        ? AdminReportPdfService.amber
                        : (StaffScheduleHelper.isOnline(d)
                            ? AdminReportPdfService.emerald
                            : AdminReportPdfService.slate)),
              ),
            ];
          }).toList(),
        ),
      ],
    );
  }

  (String, Color) _attendanceBadgeFor(Map<String, dynamic> d) {
    if (StaffScheduleHelper.isOnLeaveToday(d)) {
      return (
        'admin_staff_schedule_badge_on_leave'.tr(),
        const Color(0xFF7C3AED),
      );
    }
    if (StaffScheduleHelper.isAbsent(d)) {
      return (
        'admin_staff_schedule_badge_absent'.tr(),
        const Color(0xFFEF4444),
      );
    }
    if (StaffScheduleHelper.hasPendingLeave(d)) {
      return (
        'admin_staff_schedule_badge_pending_leave'.tr(),
        const Color(0xFFD97706),
      );
    }
    return _dutyInfo(d['duty_status']?.toString());
  }

  Widget _buildKpiRow(
    int onShiftCount,
    int onlineCount,
    int leaveCount,
    int absentCount,
  ) {
    return SingleChildScrollView(
      key: const Key('staff_schedule_kpi_scroll'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _kpiTile(
            label: 'admin_staff_schedule_kpi_total'.tr(),
            value: '${_allDrivers.length}',
            icon: Iconsax.people,
            color: _accent,
            selected: _attendanceFilter == StaffScheduleHelper.attendanceAll,
            onTap: () => setState(() {
              _attendanceFilter = StaffScheduleHelper.attendanceAll;
              _showOffDutyOnEmpty = false;
            }),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_staff_schedule_kpi_online'.tr(),
            value: '$onlineCount',
            icon: Iconsax.wifi,
            color: const Color(0xFF0EA5E9),
            selected:
                _attendanceFilter == StaffScheduleHelper.attendanceOnline,
            onTap: () => setState(() {
              _attendanceFilter =
                  _attendanceFilter == StaffScheduleHelper.attendanceOnline
                      ? StaffScheduleHelper.attendanceAll
                      : StaffScheduleHelper.attendanceOnline;
              _showOffDutyOnEmpty = false;
            }),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_staff_schedule_kpi_on_shift'.tr(),
            value: '$onShiftCount',
            icon: Iconsax.clock,
            color: const Color(0xFF10B981),
            selected:
                _attendanceFilter == StaffScheduleHelper.attendanceOnShift,
            onTap: () => setState(() {
              _attendanceFilter =
                  _attendanceFilter == StaffScheduleHelper.attendanceOnShift
                      ? StaffScheduleHelper.attendanceAll
                      : StaffScheduleHelper.attendanceOnShift;
              _showOffDutyOnEmpty = false;
            }),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_staff_schedule_kpi_leave'.tr(),
            value: '$leaveCount',
            icon: Iconsax.calendar_tick,
            color: const Color(0xFFD97706),
            selected:
                _attendanceFilter == StaffScheduleHelper.attendanceLeave,
            onTap: () => setState(() {
              _attendanceFilter =
                  _attendanceFilter == StaffScheduleHelper.attendanceLeave
                      ? StaffScheduleHelper.attendanceAll
                      : StaffScheduleHelper.attendanceLeave;
              _showOffDutyOnEmpty = false;
            }),
          ),
          const SizedBox(width: 8),
          _kpiTile(
            label: 'admin_staff_schedule_kpi_absent'.tr(),
            value: '$absentCount',
            icon: Iconsax.user_remove,
            color: const Color(0xFFEF4444),
            selected:
                _attendanceFilter == StaffScheduleHelper.attendanceAbsent,
            onTap: () => setState(() {
              _attendanceFilter =
                  _attendanceFilter == StaffScheduleHelper.attendanceAbsent
                      ? StaffScheduleHelper.attendanceAll
                      : StaffScheduleHelper.attendanceAbsent;
              _showOffDutyOnEmpty = false;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 46,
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
            size: 20,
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
                hintText: 'admin_staff_schedule_search_hint'.tr(),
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
                size: 18,
                color: AppColors.getTextSubtitle(context),
              ),
            ),
        ],
      ),
    );
  }

  /// Only 3 clean role filter pills: All | Lab | Nurse.
  Widget _buildRoleFilterBar() {
    return Row(
      children: StaffScheduleHelper.roleFilters.map((roleKey) {
        final selected = _roleFilter == roleKey;
        final count = StaffScheduleHelper.countForRole(_allDrivers, roleKey);
        final label = StaffScheduleHelper.roleTranslationKey(roleKey).tr();

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: GestureDetector(
              onTap: () => _selectRole(roleKey),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: selected ? _accent : AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected ? _accent : AppColors.getBorder(context),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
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
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? Colors.white.withValues(alpha: 0.22)
                            : _accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$count',
                        style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: selected ? Colors.white : _accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAttendanceFilterBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Iconsax.user_tick, size: 15, color: Color(0xFFD97706)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'admin_staff_schedule_attendance_section'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AdminUi.title.copyWith(fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          key: const Key('staff_schedule_attendance_list'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: StaffScheduleHelper.attendanceFilters.map((attKey) {
              final selected = _attendanceFilter == attKey;
              final count = StaffScheduleHelper.countForAttendance(
                _allDrivers,
                attKey,
                roleFilter: _roleFilter,
              );
              final label =
                  StaffScheduleHelper.attendanceTranslationKey(attKey).tr();
              final chipColor = switch (attKey) {
                StaffScheduleHelper.attendanceOnline =>
                  const Color(0xFF0EA5E9),
                StaffScheduleHelper.attendanceOnShift =>
                  const Color(0xFF10B981),
                StaffScheduleHelper.attendanceLeave =>
                  const Color(0xFFD97706),
                StaffScheduleHelper.attendanceAbsent =>
                  const Color(0xFFEF4444),
                _ => _accent,
              };
              final chipIcon = switch (attKey) {
                StaffScheduleHelper.attendanceOnline => Iconsax.wifi,
                StaffScheduleHelper.attendanceOnShift => Iconsax.clock,
                StaffScheduleHelper.attendanceLeave => Iconsax.calendar_tick,
                StaffScheduleHelper.attendanceAbsent => Iconsax.user_remove,
                _ => Iconsax.people,
              };

              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: GestureDetector(
                  onTap: () => setState(() {
                    _attendanceFilter = attKey;
                    _showOffDutyOnEmpty = false;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? chipColor
                          : AppColors.getSurface(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? chipColor
                            : AppColors.getBorder(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          chipIcon,
                          size: 14,
                          color: selected ? Colors.white : chipColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: selected
                                ? Colors.white
                                : AppColors.getTextTitle(context),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.white.withValues(alpha: 0.22)
                                : chipColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$count',
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: selected ? Colors.white : chipColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildWeekDaysSelector(String todayDow) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Iconsax.calendar_1, size: 15, color: _accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'admin_staff_schedule_days_section'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AdminUi.title.copyWith(fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _dayLabel(_selectedDay),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: _accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          key: const Key('staff_schedule_days_list'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: StaffScheduleHelper.saturdayToFridayDays.map((day) {
              final isSelected = _selectedDay == day;
              final isToday = todayDow == day;
              final count = StaffScheduleHelper.countWorkingOnDay(
                _allDrivers,
                dayOfWeek: day,
                roleFilter: _roleFilter,
              );

              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 7),
                child: GestureDetector(
                  onTap: () => _selectDay(day),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    constraints: const BoxConstraints(minWidth: 78, minHeight: 58),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? _accent
                          : AppColors.getSurface(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? _accent
                            : (isToday
                                ? _accent.withValues(alpha: 0.45)
                                : AppColors.getBorder(context)),
                        width: isToday && !isSelected ? 1.3 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _dayLabel(day),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.getTextTitle(context),
                              ),
                            ),
                            if (isToday) ...[
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.white.withValues(alpha: 0.22)
                                      : _accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'admin_staff_schedule_today'.tr(),
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? Colors.white : _accent,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$count',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.9)
                                : (count > 0
                                    ? const Color(0xFF059669)
                                    : AppColors.getTextSubtitle(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicShiftsSelector(List<ShiftTabInfo> shiftTabs) {
    final locale = _localeCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Iconsax.clock, size: 15, color: Color(0xFF0D9488)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'admin_staff_schedule_shifts_section'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AdminUi.title.copyWith(fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          key: const Key('staff_schedule_shifts_list'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: shiftTabs.map((tab) {
              final selected = _selectedShift == tab.key;
              final title = StaffScheduleHelper.shiftTitleKey(tab.key).tr();
              final hasRange =
                  tab.key != StaffScheduleHelper.shiftAll &&
                  tab.key != StaffScheduleHelper.shiftCustom &&
                  tab.startTime != null &&
                  tab.endTime != null;
              final range12 = hasRange
                  ? TimeFormatUtils.format12Range(
                      tab.startTime,
                      tab.endTime,
                      localeCode: locale,
                    )
                  : null;

              const chipColor = Color(0xFF0D9488);

              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: GestureDetector(
                  onTap: () => _selectShift(tab.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? chipColor
                          : AppColors.getSurface(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? chipColor
                            : AppColors.getBorder(context),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: selected
                                    ? Colors.white
                                    : AppColors.getTextTitle(context),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.22)
                                    : chipColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                '${tab.count}',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: selected ? Colors.white : chipColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (range12 != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            range12,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 10,
                              color: selected
                                  ? Colors.white.withValues(alpha: 0.88)
                                  : AppColors.getTextSubtitle(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(int offDutyRoleCount) {
    return Container(
      decoration: AdminUi.cardDecoration,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(
            Iconsax.calendar_remove,
            size: 32,
            color: AppColors.getTextSubtitle(context),
          ),
          const SizedBox(height: 10),
          Text(
            _allDrivers.isEmpty
                ? 'admin_staff_schedule_no_providers'.tr(
                    args: ['admin_staff_schedule_section_driver_single'.tr()],
                  )
                : 'admin_staff_schedule_no_match'.tr(),
            textAlign: TextAlign.center,
            style: AdminUi.subtitle,
          ),
          if (!_showOffDutyOnEmpty &&
              _attendanceFilter == StaffScheduleHelper.attendanceAll &&
              offDutyRoleCount > 0 &&
              _searchCtrl.text.trim().isEmpty) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => setState(() => _showOffDutyOnEmpty = true),
              child: Text(
                'admin_staff_schedule_show_off_staff'
                    .tr(args: ['$offDutyRoleCount']),
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontWeight: FontWeight.bold,
                  color: _accent,
                ),
              ),
            ),
          ],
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
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 124,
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
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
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

  Widget _buildStaffAvatar(
    Map<String, dynamic> d,
    Color roleColor,
    Color dutyColor, {
    double size = 46,
  }) {
    final avatarRaw = (d['avatar_url'] ?? '').toString().trim();
    final name = (d['name'] ?? '').toString().trim();
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : '?';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: roleColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: roleColor.withValues(alpha: 0.25),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: avatarRaw.isNotEmpty
              ? Image.network(
                  ApiClient.getImageUrl(avatarRaw),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Center(
                    child: Text(
                      initial,
                      style: GoogleFonts.poppins(
                        fontSize: size * 0.38,
                        fontWeight: FontWeight.bold,
                        color: roleColor,
                      ),
                    ),
                  ),
                )
              : Center(
                  child: Text(
                    initial,
                    style: GoogleFonts.poppins(
                      fontSize: size * 0.38,
                      fontWeight: FontWeight.bold,
                      color: roleColor,
                    ),
                  ),
                ),
        ),
        Positioned(
          bottom: -2,
          right: -2,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: dutyColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.getSurface(context),
                width: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStaffCard(Map<String, dynamic> d, String todayDow) {
    final roleColor = _roleColor(d);
    final roleText = _roleLabel(d);
    final (dutyLabel, dutyColor) = _dutyInfo(d['duty_status']?.toString());
    final locale = _localeCode;

    final dayInfo = StaffScheduleHelper.dayScheduleFor(d, _selectedDay);
    final dayIsOpen = dayInfo['is_available'] == true;
    final dayStart = dayInfo['start_time'].toString();
    final dayEnd = dayInfo['end_time'].toString();
    final dayShiftKey = dayInfo['shift_key'].toString();
    final daySlotMinutes = (dayInfo['slot_minutes'] as num?)?.toInt() ?? 60;
    final daySlotCapacity = (dayInfo['slot_capacity'] as num?)?.toInt() ?? 2;

    final dayRange12 = TimeFormatUtils.format12Range(
      dayStart,
      dayEnd,
      localeCode: locale,
    );

    final isViewingToday = _selectedDay == todayDow;
    final isOnShiftNow = d['is_on_shift_now'] == true;
    final shiftBadgeLabel = !dayIsOpen
        ? (isViewingToday
            ? 'admin_staff_schedule_off_today'.tr()
            : 'admin_staff_schedule_off'.tr())
        : (isViewingToday
            ? (isOnShiftNow
                ? 'admin_staff_schedule_on_shift_now'.tr()
                : 'admin_staff_schedule_outside_hours'.tr())
            : StaffScheduleHelper.shiftTitleKey(dayShiftKey).tr());
    final shiftBadgeColor = !dayIsOpen
        ? const Color(0xFFEF4444)
        : (isViewingToday
            ? (isOnShiftNow
                ? const Color(0xFF059669)
                : const Color(0xFF64748B))
            : const Color(0xFF0D9488));

    final dayShiftTitle = StaffScheduleHelper.shiftTitleKey(dayShiftKey).tr();
    final workDaysStr = _workDaysLabel(d['work_days']?.toString());

    final upcoming = (d['upcoming_count'] as num?)?.toInt() ?? 0;
    final upcomingOrders = (d['upcoming_orders'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final name = (d['name'] ?? '').toString().trim();
    final phone = (d['phone'] ?? '').toString().trim();
    final city = (d['work_city'] ?? d['city'] ?? '').toString().trim();
    final neighborhood = (d['neighborhood'] ?? '').toString().trim();
    final areas = (d['service_areas'] ?? '').toString().trim();
    final locationLine = [
      if (city.isNotEmpty) city,
      if (neighborhood.isNotEmpty) neighborhood,
      if (areas.isNotEmpty && areas != neighborhood) areas,
    ].join(' • ');

    final daysMap = <String, bool>{};
    for (final item in (d['days_summary'] as List? ?? [])) {
      if (item is Map) {
        daysMap[item['day_of_week']?.toString() ?? ''] =
            item['is_available'] == true;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (isViewingToday && isOnShiftNow && dayIsOpen)
              ? const Color(0xFF10B981).withValues(alpha: 0.35)
              : AppColors.getBorder(context),
        ),
      ),
      child: InkWell(
        onTap: () => _openDriverSheet(d),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStaffAvatar(d, roleColor, dutyColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isNotEmpty
                              ? name
                              : 'admin_staff_schedule_staff_default'.tr(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AdminUi.title.copyWith(
                            fontSize: 14.5,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _miniTag(roleText, roleColor),
                            _miniTag(dutyLabel, dutyColor),
                            _miniTag(shiftBadgeLabel, shiftBadgeColor),
                            if (StaffScheduleHelper.isOnLeaveToday(d))
                              _miniTag(
                                'admin_staff_schedule_badge_on_leave'.tr(),
                                const Color(0xFF7C3AED),
                              )
                            else if (StaffScheduleHelper.hasPendingLeave(d))
                              _miniTag(
                                'admin_staff_schedule_badge_pending_leave'.tr(),
                                const Color(0xFFD97706),
                              ),
                            if (StaffScheduleHelper.isAbsent(d))
                              _miniTag(
                                'admin_staff_schedule_badge_absent'.tr(),
                                const Color(0xFFEF4444),
                              ),
                          ],
                        ),
                        if (phone.isNotEmpty || locationLine.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              if (phone.isNotEmpty) ...[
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
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.getTextSubtitle(context),
                                    ),
                                  ),
                                ),
                              ],
                              if (phone.isNotEmpty && locationLine.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  child: Text(
                                    '•',
                                    style: TextStyle(
                                      color: AppColors.getTextSubtitle(context),
                                    ),
                                  ),
                                ),
                              if (locationLine.isNotEmpty)
                                Expanded(
                                  child: Text(
                                    locationLine,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 11,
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
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: (upcoming > 0
                              ? const Color(0xFF10B981)
                              : _accent)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          upcoming > 0
                              ? 'admin_staff_schedule_slot_count'
                                  .tr(args: ['$upcoming'])
                              : 'admin_staff_schedule_view_times'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: upcoming > 0
                                ? const Color(0xFF059669)
                                : _accent,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          Icons.chevron_left_rounded,
                          size: 16,
                          color: upcoming > 0
                              ? const Color(0xFF059669)
                              : _accent,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 11),

              // 12-Hour Schedule Highlight Box for the Selected Day
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.getBackground(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.getBorder(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          dayIsOpen ? Iconsax.clock : Iconsax.moon,
                          size: 16,
                          color: dayIsOpen ? _accent : const Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            dayIsOpen
                                ? dayRange12
                                : 'admin_staff_schedule_off_day_note'
                                    .tr(args: [dayRange12]),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: dayIsOpen
                                  ? _accent
                                  : const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$dayShiftTitle · $workDaysStr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              color: AppColors.getTextSubtitle(context),
                            ),
                          ),
                        ),
                        Text(
                          'admin_staff_schedule_slot_meta'
                              .tr(args: ['$daySlotMinutes', '$daySlotCapacity']),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.getTextSubtitle(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 7-Day Availability Strip (highlights Selected Day & Today)
              Row(
                children: StaffScheduleHelper.orderedWeekShort.map((pair) {
                  final isOpen = daysMap[pair.$1] ?? true;
                  final isSelectedCol = _selectedDay == pair.$1;
                  final isTodayCol = todayDow == pair.$1;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: (isOpen ? const Color(0xFF10B981) : Colors.grey)
                            .withValues(alpha: isOpen ? 0.13 : 0.1),
                        borderRadius: BorderRadius.circular(7),
                        border: isSelectedCol
                            ? Border.all(
                                color: isOpen
                                    ? const Color(0xFF059669)
                                    : const Color(0xFF64748B),
                                width: 1.4,
                              )
                            : (isTodayCol
                                ? Border.all(
                                    color: _accent.withValues(alpha: 0.45),
                                  )
                                : null),
                      ),
                      child: Text(
                        pair.$2.tr(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: isOpen ? const Color(0xFF059669) : Colors.grey,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              if (upcomingOrders.isNotEmpty) ...[
                const SizedBox(height: 10),
                _buildUpcomingOrdersBox(upcomingOrders, upcoming, locale),
              ],
              _buildLeaveRequestsSection(d),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: InkWell(
                  onTap: () => _openRecordLeaveSheet(d),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFFD97706).withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Iconsax.calendar_add,
                          size: 13,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'admin_staff_schedule_record_leave_btn'.tr(),
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFD97706),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeaveRequestsSection(Map<String, dynamic> d) {
    final leaves = (d['leave_requests'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (leaves.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFD97706).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFD97706).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Iconsax.calendar_tick,
                size: 14,
                color: Color(0xFFD97706),
              ),
              const SizedBox(width: 6),
              Text(
                'admin_staff_schedule_leave_requests_title'.tr(),
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFD97706),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...leaves.take(3).map((l) {
            final leaveId = (l['id'] as num?)?.toInt();
            final leaveType = (l['leave_type'] ?? 'leave').toString();
            final leaveCat = (l['leave_category'] ?? 'regular').toString();
            final status = (l['status'] ?? 'pending').toString();
            final start = (l['leave_date'] ?? '').toString();
            final end = (l['end_date'] ?? '').toString();
            final sTime = (l['start_time'] ?? '').toString();
            final eTime = (l['end_time'] ?? '').toString();
            final reason = (l['reason'] ?? '').toString().trim();
            final attachmentUrl = (l['attachment_url'] ?? '').toString().trim();
            final isPaid = l['is_paid'] != false;
            final dateLabel = (end.isNotEmpty && end != start)
                ? '$start $sTime → $end $eTime'
                : (sTime.isNotEmpty ? '$start ($sTime - $eTime)' : start);

            final typeLabel = leaveType == 'absent'
                ? 'admin_staff_schedule_leave_type_absent'.tr()
                : switch (leaveCat) {
                    'sick' => 'leave_cat_sick'.tr(),
                    'emergency' => 'leave_cat_emergency'.tr(),
                    'shift_swap' => 'leave_cat_shift_swap'.tr(),
                    _ => 'leave_cat_regular'.tr(),
                  };
            final statusColor = switch (status) {
              'approved' => const Color(0xFF059669),
              'rejected' => const Color(0xFFEF4444),
              _ => const Color(0xFFD97706),
            };
            final statusLabel = switch (status) {
              'approved' => 'admin_staff_schedule_leave_status_approved'.tr(),
              'rejected' => 'admin_staff_schedule_leave_status_rejected'.tr(),
              _ => 'admin_staff_schedule_leave_status_pending'.tr(),
            };

            return Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _miniTag(
                              typeLabel,
                              leaveType == 'absent'
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF7C3AED),
                            ),
                            _miniTag(statusLabel, statusColor),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Directionality(
                          textDirection: ui.TextDirection.ltr,
                          child: Text(
                            dateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.getTextSubtitle(context),
                            ),
                          ),
                        ),
                      ),
                      if (leaveId != null) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => _deleteLeave(leaveId),
                          borderRadius: BorderRadius.circular(6),
                          child: const Padding(
                            padding: EdgeInsets.all(3),
                            child: Icon(
                              Iconsax.trash,
                              size: 13,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (reason.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      reason,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 11,
                        color: AppColors.getTextTitle(context),
                      ),
                    ),
                  ],
                  if (status == 'approved') ...[
                    const SizedBox(height: 4),
                    _miniTag(
                      isPaid ? 'leave_paid_badge'.tr() : 'leave_unpaid_badge'.tr(),
                      isPaid ? const Color(0xFF059669) : const Color(0xFFEF4444),
                    ),
                  ],
                  if (attachmentUrl.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        ApiClient.getImageUrl(attachmentUrl),
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                  if (status == 'pending' && leaveId != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _approveLeave(leaveId),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF059669)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: Color(0xFF059669),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'admin_staff_schedule_leave_approve'.tr(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _rejectLeave(leaveId),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFEF4444)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: Color(0xFFEF4444),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'admin_staff_schedule_leave_reject'.tr(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFEF4444),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _approveLeave(int leaveId) async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'admin_staff_schedule_leave_approve'.tr(),
          style: const TextStyle(fontFamily: 'Rabar', fontWeight: FontWeight.bold),
        ),
        content: Text(
          'leave_paid_toggle'.tr(),
          style: const TextStyle(fontFamily: 'Rabar', fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(
              'leave_unpaid_badge'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', color: Color(0xFFEF4444)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: Text(
              'leave_paid_badge'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    try {
      final res = await ApiClient.patch(
        '/admin/schedules/leaves/$leaveId/approve',
        body: {'is_paid': choice},
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        AdminUi.toast(context, 'admin_staff_schedule_leave_saved'.tr());
        await _loadDrivers();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _rejectLeave(int leaveId) async {
    try {
      final res = await ApiClient.patch('/admin/schedules/leaves/$leaveId/reject');
      if (!mounted) return;
      if (res.statusCode == 200) {
        AdminUi.toast(context, 'admin_staff_schedule_leave_saved'.tr());
        await _loadDrivers();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _deleteLeave(int leaveId) async {
    try {
      final res = await ApiClient.delete('/admin/schedules/leaves/$leaveId');
      if (!mounted) return;
      if (res.statusCode == 200) {
        await _loadDrivers();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _openRecordLeaveSheet(Map<String, dynamic> d) async {
    final userId = (d['id'] as num?)?.toInt();
    if (userId == null) return;

    var leaveType = 'leave';
    var fromDate = DateTime.now();
    var toDate = DateTime.now();
    final reasonCtrl = TextEditingController();
    var saving = false;

    String fmtDate(DateTime dt) => DateFormat('yyyy-MM-dd', 'en').format(dt);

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
                  '${'admin_staff_schedule_record_leave_btn'.tr()} • ${d['name'] ?? ''}',
                  style: AdminUi.title.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setModalState(() => leaveType = 'leave'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: leaveType == 'leave'
                                ? const Color(0xFF7C3AED)
                                : AppColors.getSurface(ctx),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: leaveType == 'leave'
                                  ? const Color(0xFF7C3AED)
                                  : AppColors.getBorder(ctx),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'admin_staff_schedule_leave_type_leave'.tr(),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontWeight: FontWeight.bold,
                              color: leaveType == 'leave'
                                  ? Colors.white
                                  : AppColors.getTextTitle(ctx),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setModalState(() => leaveType = 'absent'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: leaveType == 'absent'
                                ? const Color(0xFFEF4444)
                                : AppColors.getSurface(ctx),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: leaveType == 'absent'
                                  ? const Color(0xFFEF4444)
                                  : AppColors.getBorder(ctx),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'admin_staff_schedule_leave_type_absent'.tr(),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontWeight: FontWeight.bold,
                              color: leaveType == 'absent'
                                  ? Colors.white
                                  : AppColors.getTextTitle(ctx),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: fromDate,
                            firstDate: DateTime(2025),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) {
                            setModalState(() {
                              fromDate = picked;
                              if (toDate.isBefore(fromDate)) toDate = fromDate;
                            });
                          }
                        },
                        icon: const Icon(Iconsax.calendar_1, size: 15),
                        label: Text(
                          '${'admin_staff_schedule_leave_from'.tr()}: ${fmtDate(fromDate)}',
                          style: const TextStyle(fontFamily: 'Rabar', fontSize: 11),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: toDate,
                            firstDate: fromDate,
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) {
                            setModalState(() => toDate = picked);
                          }
                        },
                        icon: const Icon(Iconsax.calendar_1, size: 15),
                        label: Text(
                          '${'admin_staff_schedule_leave_to'.tr()}: ${fmtDate(toDate)}',
                          style: const TextStyle(fontFamily: 'Rabar', fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    color: AppColors.getTextTitle(ctx),
                  ),
                  decoration: InputDecoration(
                    labelText: 'admin_staff_schedule_leave_reason'.tr(),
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
                              '/admin/schedules/leaves',
                              body: {
                                'user_id': userId,
                                'provider_type': 'driver',
                                'leave_type': leaveType,
                                'leave_date': fmtDate(fromDate),
                                'end_date': fmtDate(toDate),
                                'reason': reasonCtrl.text.trim(),
                              },
                            );
                            if (!ctx.mounted) return;
                            if (res.statusCode == 201 || res.statusCode == 200) {
                              Navigator.pop(ctx);
                              if (mounted) {
                                AdminUi.toast(
                                  context,
                                  'admin_staff_schedule_leave_saved'.tr(),
                                );
                                await _loadDrivers();
                              }
                            } else {
                              setModalState(() => saving = false);
                              AdminUi.toast(
                                ctx,
                                AdminUi.readError(res),
                                isError: true,
                              );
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
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'admin_staff_schedule_record_leave_btn'.tr(),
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
    reasonCtrl.dispose();
  }

  Widget _buildUpcomingOrdersBox(
    List<Map<String, dynamic>> upcomingOrders,
    int upcoming,
    String locale,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF10B981).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Iconsax.user_tick,
                size: 14,
                color: Color(0xFF059669),
              ),
              const SizedBox(width: 6),
              Text(
                'admin_staff_schedule_upcoming_orders_count'
                    .tr(args: ['$upcoming']),
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF059669),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...upcomingOrders.take(3).map((o) {
                final pName = (o['patient_name'] ??
                        'admin_staff_schedule_patient_default'.tr())
                    .toString();
                final t12 = TimeFormatUtils.extract12TimeFromDateTime(
                  o['scheduled_at']?.toString(),
                  localeCode: locale,
                );
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.getSurface(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    t12.isNotEmpty ? '$pName • $t12' : pName,
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.getTextTitle(context),
                    ),
                  ),
                );
              }),
              if (upcoming > 3)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'admin_staff_schedule_more_people'
                        .tr(args: ['${upcoming - 3}']),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF059669),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

class _DriverScheduleDetailSheet extends StatefulWidget {
  final int userId;
  final Map<String, dynamic> summary;
  final String initialSelectedDay;
  final String Function(dynamic) dayLabel;
  final String roleLabel;
  final Color roleColor;
  final String shiftLabel;
  final String workDaysLabel;
  final Future<void> Function() onSaved;

  const _DriverScheduleDetailSheet({
    required this.userId,
    required this.summary,
    required this.initialSelectedDay,
    required this.dayLabel,
    required this.roleLabel,
    required this.roleColor,
    required this.shiftLabel,
    required this.workDaysLabel,
    required this.onSaved,
  });

  @override
  State<_DriverScheduleDetailSheet> createState() =>
      _DriverScheduleDetailSheetState();
}

class _DriverScheduleDetailSheetState
    extends State<_DriverScheduleDetailSheet> {
  bool _loading = true;
  String? _error;
  int _selectedDayIdx = 0;
  List<Map<String, dynamic>> _week = [];
  List<Map<String, dynamic>> _availability = [];
  List<Map<String, dynamic>> _upcoming = [];

  bool get _isDark => ThemeProvider().isDarkMode;

  String get _localeCode => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await ApiClient.get('/admin/schedules/driver/${widget.userId}');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] as Map<String, dynamic>? ?? {};
        final orderedWeek = StaffScheduleHelper.orderWeekRows(
          (data['week'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(),
        );
        final avail = (data['availability'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final matchedIdx = avail.indexWhere(
          (a) => a['day_of_week']?.toString() == widget.initialSelectedDay,
        );
        setState(() {
          _week = orderedWeek;
          _availability = avail;
          _upcoming = (data['upcoming'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _selectedDayIdx = matchedIdx >= 0 ? matchedIdx : 0;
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

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.trim();
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  TimeOfDay _parseTime(String? raw, TimeOfDay fallback) {
    if (raw == null || !raw.contains(':')) return fallback;
    final parts = raw.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  String _formatTimeApi(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _editDay(Map<String, dynamic> dayRow) async {
    TimeOfDay start = _parseTime(
      dayRow['start_time']?.toString(),
      const TimeOfDay(hour: 8, minute: 0),
    );
    TimeOfDay end = _parseTime(
      dayRow['end_time']?.toString(),
      const TimeOfDay(hour: 22, minute: 0),
    );
    bool isAvail = dayRow['is_available'] == true || dayRow['is_available'] == 1;
    int slotMinutes = (dayRow['slot_minutes'] as num?)?.toInt() ?? 60;
    int slotCapacity = (dayRow['slot_capacity'] as num?)?.toInt() ?? 2;
    final maxDailyCtrl = TextEditingController(
      text: ((dayRow['max_daily_orders'] ?? 20)).toString(),
    );
    bool applyToAll = false;
    final accent = widget.roleColor;
    final locale = _localeCode;

    const presets = [
      StaffScheduleHelper.shiftMorning,
      StaffScheduleHelper.shiftEvening,
      StaffScheduleHelper.shiftNight,
      StaffScheduleHelper.shiftFullFlex,
    ];

    await AdminUi.formSheet(
      context: context,
      title: 'admin_staff_schedule_sheet_title'
          .tr(args: [widget.dayLabel(dayRow['day_of_week'])]),
      subtitle: 'admin_staff_schedule_sheet_sub'.tr(),
      submitLabel: 'admin_staff_schedule_save'.tr(),
      builder: (setSheetState, setError) {
        final activePreset = StaffScheduleHelper.classifyShift(
          _formatTimeApi(start),
          _formatTimeApi(end),
        );

        Widget timeBox(
          String label,
          TimeOfDay value,
          ValueChanged<TimeOfDay> onPick,
        ) {
          return Expanded(
            child: InkWell(
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: value,
                  builder: (ctx, child) => MediaQuery(
                    data:
                        MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: false),
                    child: child ?? const SizedBox.shrink(),
                  ),
                );
                if (picked != null) setSheetState(() => onPick(picked));
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: _isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AdminUi.subtitle.copyWith(fontSize: 11)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Iconsax.clock, size: 16, color: accent),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            TimeFormatUtils.formatTimeOfDay12(
                              value,
                              localeCode: locale,
                            ),
                            style: AdminUi.title.copyWith(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color:
                  _isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Icon(Iconsax.calendar_tick, size: 20, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'admin_staff_schedule_is_available'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Switch.adaptive(
                  value: isAvail,
                  activeTrackColor: accent,
                  onChanged: (v) => setSheetState(() => isAvail = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text('admin_staff_schedule_quick_shift'.tr(), style: AdminUi.subtitle),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presets.map((presetKey) {
              final selected = activePreset == presetKey;
              final bounds = StaffScheduleHelper.shiftPresetBounds(presetKey)!;
              return ChoiceChip(
                label: Text(
                  StaffScheduleHelper.shiftTitleKey(presetKey).tr(),
                  style: const TextStyle(fontFamily: 'Rabar', fontSize: 12),
                ),
                selected: selected,
                selectedColor: accent.withValues(alpha: 0.16),
                labelStyle: TextStyle(
                  color: selected ? accent : AdminUi.title.color,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
                onSelected: (_) {
                  setSheetState(() {
                    start = _parseTime(bounds.$1, start);
                    end = _parseTime(bounds.$2, end);
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              timeBox(
                'admin_staff_schedule_start_time'.tr(),
                start,
                (v) => start = v,
              ),
              const SizedBox(width: 10),
              timeBox(
                'admin_staff_schedule_end_time'.tr(),
                end,
                (v) => end = v,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'admin_staff_schedule_slot_duration'.tr(),
            style: AdminUi.subtitle,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [15, 30, 45, 60, 90, 120].map((m) {
              final selected = slotMinutes == m;
              return ChoiceChip(
                label: Text(
                  '$m ${'admin_staff_schedule_minutes'.tr()}',
                  style: const TextStyle(fontFamily: 'Rabar', fontSize: 12),
                ),
                selected: selected,
                selectedColor: accent.withValues(alpha: 0.16),
                labelStyle: TextStyle(
                  color: selected ? accent : AdminUi.title.color,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
                onSelected: (_) => setSheetState(() => slotMinutes = m),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color:
                  _isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'admin_staff_schedule_orders_per_slot'.tr(),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'admin_staff_schedule_orders_per_slot_sub'.tr(),
                        style: AdminUi.subtitle.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: slotCapacity > 1
                      ? () => setSheetState(() => slotCapacity--)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  '$slotCapacity',
                  style: AdminUi.title.copyWith(fontSize: 16),
                ),
                IconButton(
                  onPressed: slotCapacity < 20
                      ? () => setSheetState(() => slotCapacity++)
                      : null,
                  icon: Icon(Icons.add_circle_outline, color: accent),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: maxDailyCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'admin_staff_schedule_max_daily'.tr(),
            ),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: applyToAll,
            activeColor: accent,
            onChanged: (v) => setSheetState(() => applyToAll = v ?? false),
            title: Text(
              'admin_staff_schedule_apply_all'.tr(),
              style: const TextStyle(fontFamily: 'Rabar', fontSize: 12.5),
            ),
          ),
        ];
      },
      onSubmit: (setError) async {
        final maxDaily = int.tryParse(maxDailyCtrl.text.trim()) ?? 20;
        if (maxDaily < 1) {
          setError('admin_staff_schedule_max_daily_err'.tr());
          return false;
        }
        final updatedStart = _formatTimeApi(start);
        final updatedEnd = _formatTimeApi(end);
        for (final row in _week) {
          if (applyToAll || row['day_of_week'] == dayRow['day_of_week']) {
            row['start_time'] = updatedStart;
            row['end_time'] = updatedEnd;
            row['is_available'] = isAvail;
            row['slot_minutes'] = slotMinutes;
            row['slot_capacity'] = slotCapacity;
            row['max_daily_orders'] = maxDaily;
          }
        }
        try {
          final res = await ApiClient.post(
            '/admin/schedules/driver/${widget.userId}',
            body: {'schedules': _week},
          );
          if (!mounted) return true;
          if (res.statusCode == 200) {
            final data =
                jsonDecode(res.body)['data'] as Map<String, dynamic>? ?? {};
            setState(() {
              _week = StaffScheduleHelper.orderWeekRows(
                (data['week'] as List? ?? _week)
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .toList(),
              );
              _availability = (data['availability'] as List? ?? _availability)
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .toList();
            });
            AdminUi.toast(context, 'admin_staff_schedule_saved'.tr());
            await widget.onSaved();
            return true;
          }
          setError(AdminUi.readError(res));
          return false;
        } catch (e) {
          setError('$e');
          return false;
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.roleColor;
    final locale = _localeCode;
    final areas = (widget.summary['service_areas'] ?? '').toString().trim();
    final city = (widget.summary['city'] ?? '').toString().trim();
    final phone = (widget.summary['phone'] ?? '').toString().trim();
    final avatarRaw = (widget.summary['avatar_url'] ?? '').toString().trim();
    final name = (widget.summary['name'] ?? '').toString().trim();
    final todayDow = (widget.summary['today_day_of_week'] ?? '').toString();
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : '?';

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: AppColors.getBackground(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: avatarRaw.isNotEmpty
                        ? Image.network(
                            ApiClient.getImageUrl(avatarRaw),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Text(
                                initial,
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: accent,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Text(
                              initial,
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: accent,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isNotEmpty
                              ? name
                              : 'admin_staff_schedule_staff_default'.tr(),
                          style: AdminUi.title.copyWith(fontSize: 15.5),
                        ),
                        Text(
                          '${widget.roleLabel}${city.isNotEmpty ? ' • $city' : ''}',
                          style: AdminUi.subtitle.copyWith(color: accent),
                        ),
                      ],
                    ),
                  ),
                  if (phone.isNotEmpty)
                    IconButton(
                      tooltip: phone,
                      onPressed: () => _callPhone(phone),
                      icon: Icon(Iconsax.call, color: accent, size: 20),
                    ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!, style: AdminUi.subtitle))
                      : ListView(
                          controller: scrollCtrl,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            16,
                            16,
                            AppInsets.scrollableBottomClearance(
                              context,
                              extra: 24,
                            ),
                          ),
                          children: [
                            Container(
                              decoration: AdminUi.cardDecoration,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Iconsax.global,
                                        size: 16,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'admin_staff_schedule_website_info'.tr(),
                                        style: AdminUi.title
                                            .copyWith(fontSize: 13),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${'admin_staff_schedule_col_shift'.tr()}: ${widget.shiftLabel}',
                                    style:
                                        AdminUi.subtitle.copyWith(fontSize: 12),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${'admin_staff_schedule_col_days'.tr()}: ${widget.workDaysLabel}',
                                    style:
                                        AdminUi.subtitle.copyWith(fontSize: 12),
                                  ),
                                  if (areas.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      '${'admin_staff_schedule_areas'.tr()}: $areas',
                                      style: AdminUi.subtitle
                                          .copyWith(fontSize: 12),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            if (_availability.isNotEmpty) ...[
                              Text(
                                'admin_staff_schedule_booked_tab'.tr(),
                                style: AdminUi.title,
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 64,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _availability.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (_, i) {
                                    final d = _availability[i];
                                    final active = i == _selectedDayIdx;
                                    final dateStr =
                                        (d['date'] ?? '').toString();
                                    final shortDate = dateStr.length >= 10
                                        ? dateStr.substring(5)
                                        : dateStr;
                                    final closed = d['closed'] == true;
                                    return GestureDetector(
                                      onTap: () =>
                                          setState(() => _selectedDayIdx = i),
                                      child: Container(
                                        width: 86,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: active
                                              ? accent
                                              : (_isDark
                                                  ? const Color(0xFF1E293B)
                                                  : Colors.white),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: active
                                                ? accent
                                                : (_isDark
                                                    ? const Color(0xFF334155)
                                                    : const Color(0xFFE2E8F0)),
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              i == 0
                                                  ? 'admin_staff_schedule_today'
                                                      .tr()
                                                  : widget.dayLabel(
                                                      d['day_of_week'],
                                                    ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Rabar',
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: active
                                                    ? Colors.white
                                                    : AdminUi.title.color,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              closed
                                                  ? 'admin_staff_schedule_off'
                                                      .tr()
                                                  : shortDate,
                                              style: TextStyle(
                                                fontFamily: 'Rabar',
                                                fontSize: 10.5,
                                                color: active
                                                    ? Colors.white70
                                                    : (closed
                                                        ? const Color(
                                                            0xFFEF4444)
                                                        : AdminUi
                                                            .subtitle.color),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 10),
                              _buildDaySlotsCard(accent, locale),
                              const SizedBox(height: 16),
                            ],

                            Text(
                              '${'admin_staff_schedule_upcoming_title'.tr()} (${_upcoming.length})',
                              style: AdminUi.title,
                            ),
                            const SizedBox(height: 8),
                            if (_upcoming.isEmpty)
                              Container(
                                decoration: AdminUi.cardDecoration,
                                padding: const EdgeInsets.all(16),
                                child: Center(
                                  child: Text(
                                    'admin_staff_schedule_no_upcoming'.tr(),
                                    style: AdminUi.subtitle,
                                  ),
                                ),
                              )
                            else
                              ..._upcoming.map((o) {
                                final pName = (o['patient_name'] ??
                                        'admin_staff_schedule_patient_default'
                                            .tr())
                                    .toString();
                                final pPhone =
                                    (o['patient_phone'] ?? '').toString().trim();
                                final addr =
                                    (o['address'] ?? '').toString().trim();
                                final isLab = o['is_lab'] == true;
                                final isNursing = o['is_nursing'] == true;
                                final typeBadge = isLab
                                    ? 'admin_staff_schedule_role_lab'.tr()
                                    : (isNursing
                                        ? 'admin_staff_schedule_order_type_nursing'
                                            .tr()
                                        : 'admin_staff_schedule_order_type_pharmacy'
                                            .tr());
                                final dt12 = TimeFormatUtils.format12DateTime(
                                  o['scheduled_at']?.toString(),
                                  localeCode: locale,
                                );

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: AdminUi.cardDecoration,
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(9),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(11),
                                        ),
                                        child: Icon(
                                          Iconsax.user_tick,
                                          color: accent,
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    '$pName  •  #${o['id']}',
                                                    style: AdminUi.title
                                                        .copyWith(fontSize: 13.5),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: accent.withValues(
                                                      alpha: 0.1,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    typeBadge,
                                                    style: TextStyle(
                                                      fontFamily: 'Rabar',
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: accent,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              dt12,
                                              style: AdminUi.subtitle.copyWith(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.bold,
                                                color: accent,
                                              ),
                                            ),
                                            if (addr.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                addr,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AdminUi.subtitle
                                                    .copyWith(fontSize: 11),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (pPhone.isNotEmpty)
                                        IconButton(
                                          tooltip: pPhone,
                                          onPressed: () => _callPhone(pPhone),
                                          icon: Icon(
                                            Iconsax.call,
                                            size: 18,
                                            color: accent,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              }),
                            const SizedBox(height: 16),

                            Text(
                              'admin_staff_schedule_weekly_tab'.tr(),
                              style: AdminUi.title,
                            ),
                            const SizedBox(height: 8),
                            ..._week.map((row) {
                              final isAvail = row['is_available'] == true ||
                                  row['is_available'] == 1;
                              final isTodayRow =
                                  row['day_of_week']?.toString() == todayDow;
                              final range12 = TimeFormatUtils.format12Range(
                                row['start_time']?.toString(),
                                row['end_time']?.toString(),
                                localeCode: locale,
                              );
                              final sMin =
                                  (row['slot_minutes'] as num?)?.toInt() ?? 60;
                              final sCap =
                                  (row['slot_capacity'] as num?)?.toInt() ?? 2;
                              final rowShiftKey =
                                  StaffScheduleHelper.classifyShift(
                                row['start_time'],
                                row['end_time'],
                              );
                              final rowShiftTitle =
                                  StaffScheduleHelper.shiftTitleKey(rowShiftKey)
                                      .tr();

                              return InkWell(
                                onTap: () => _editDay(row),
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: AppColors.getSurface(context),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isTodayRow
                                          ? accent.withValues(alpha: 0.45)
                                          : AppColors.getBorder(context),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isAvail
                                            ? Iconsax.clock
                                            : Iconsax.close_circle,
                                        size: 18,
                                        color: isAvail ? accent : Colors.grey,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  widget.dayLabel(
                                                    row['day_of_week'],
                                                  ),
                                                  style: AdminUi.title
                                                      .copyWith(fontSize: 13),
                                                ),
                                                if (isTodayRow) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 1.5,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: accent.withValues(
                                                        alpha: 0.12,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      'admin_staff_schedule_today'
                                                          .tr(),
                                                      style: TextStyle(
                                                        fontFamily: 'Rabar',
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: accent,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (isAvail)
                                              Text(
                                                '$rowShiftTitle · ${'admin_staff_schedule_slot_meta'.tr(args: ['$sMin', '$sCap'])}',
                                                style: AdminUi.subtitle
                                                    .copyWith(fontSize: 10.5),
                                              ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        isAvail
                                            ? range12
                                            : 'admin_staff_schedule_off_inactive'
                                                .tr(),
                                        style: AdminUi.subtitle.copyWith(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: isAvail ? accent : Colors.grey,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        Iconsax.edit,
                                        size: 16,
                                        color: accent,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDaySlotsCard(Color accent, String locale) {
    final day = _availability[_selectedDayIdx];
    final slots = (day['slots'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return Container(
      decoration: AdminUi.cardDecoration,
      padding: const EdgeInsets.all(12),
      child: slots.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'admin_staff_schedule_no_slots_day'.tr(),
                  style: AdminUi.subtitle,
                ),
              ),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: slots.map((s) {
                final past = s['past'] == true;
                final taken = s['taken'] == true;
                final booked = (s['booked'] as num?)?.toInt() ?? 0;
                final cap = (s['capacity'] as num?)?.toInt() ?? 1;
                final bg = past
                    ? Colors.grey.withValues(alpha: 0.12)
                    : (taken
                        ? const Color(0xFFEF4444).withValues(alpha: 0.12)
                        : accent.withValues(alpha: 0.12));
                final fg = past
                    ? Colors.grey
                    : (taken ? const Color(0xFFDC2626) : accent);
                final tag = past
                    ? 'admin_staff_schedule_past'.tr()
                    : (taken
                        ? 'admin_staff_schedule_taken'.tr()
                        : '$booked/$cap');
                final time12 = TimeFormatUtils.format12TimeString(
                  s['time']?.toString(),
                  localeCode: locale,
                );

                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$time12 • $tag',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: fg,
                      decoration:
                          (!past && taken) ? TextDecoration.lineThrough : null,
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}
