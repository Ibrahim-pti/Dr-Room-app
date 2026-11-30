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
import 'admin_app_bar.dart';
import 'admin_ui.dart';

class AdminStaffScheduleScreen extends StatefulWidget {
  final bool embedded;
  final int? initialDriverId;

  const AdminStaffScheduleScreen({
    super.key,
    this.embedded = false,
    this.initialDriverId,
  });

  @override
  State<AdminStaffScheduleScreen> createState() =>
      _AdminStaffScheduleScreenState();
}

class _AdminStaffScheduleScreenState extends State<AdminStaffScheduleScreen> {
  static const _accent = Color(0xFF2563EB);

  static const _dayTranslationKeys = {
    'Sunday': 'admin_staff_schedule_day_sunday',
    'Monday': 'admin_staff_schedule_day_monday',
    'Tuesday': 'admin_staff_schedule_day_tuesday',
    'Wednesday': 'admin_staff_schedule_day_wednesday',
    'Thursday': 'admin_staff_schedule_day_thursday',
    'Friday': 'admin_staff_schedule_day_friday',
    'Saturday': 'admin_staff_schedule_day_saturday',
  };

  static const _orderedWeekShort = [
    ('Saturday', 'admin_staff_schedule_day_short_sat'),
    ('Sunday', 'admin_staff_schedule_day_short_sun'),
    ('Monday', 'admin_staff_schedule_day_short_mon'),
    ('Tuesday', 'admin_staff_schedule_day_short_tue'),
    ('Wednesday', 'admin_staff_schedule_day_short_wed'),
    ('Thursday', 'admin_staff_schedule_day_short_thu'),
    ('Friday', 'admin_staff_schedule_day_short_fri'),
  ];

  final _searchCtrl = TextEditingController();
  String _filterMode = 'all'; // all | on_shift | online | booked | lab | nurse

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _allDrivers = [];
  bool _openedInitial = false;

  bool get _isDark => ThemeProvider().isDarkMode;

  String get _localeCode => context.locale.languageCode;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filteredDrivers {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _allDrivers.where((d) {
      final role = (d['applicant_role'] ?? '').toString().toLowerCase();
      final duty = (d['duty_status'] ?? '').toString().toLowerCase();
      final onShift = d['is_on_shift_now'] == true;
      final upcoming = (d['upcoming_count'] as num?)?.toInt() ?? 0;

      if (_filterMode == 'lab' && role != 'phlebotomist' && role != 'both') {
        return false;
      }
      if (_filterMode == 'nurse' && role != 'mobile_nurse' && role != 'both') {
        return false;
      }
      if (_filterMode == 'on_shift' && !onShift) {
        return false;
      }
      if (_filterMode == 'online' && duty != 'available') {
        return false;
      }
      if (_filterMode == 'booked' && upcoming <= 0) {
        return false;
      }

      if (q.isNotEmpty) {
        final name = (d['name'] ?? '').toString().toLowerCase();
        final phone = (d['phone'] ?? '').toString().toLowerCase();
        final city = (d['city'] ?? '').toString().toLowerCase();
        final neighborhood = (d['neighborhood'] ?? '').toString().toLowerCase();
        final areas = (d['service_areas'] ?? '').toString().toLowerCase();
        final upcomingOrders = (d['upcoming_orders'] as List? ?? [])
            .whereType<Map>()
            .map((o) => '${o['patient_name'] ?? ''} ${o['patient_phone'] ?? ''}')
            .join(' ')
            .toLowerCase();
        if (!name.contains(q) &&
            !phone.contains(q) &&
            !city.contains(q) &&
            !neighborhood.contains(q) &&
            !areas.contains(q) &&
            !upcomingOrders.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  String _roleLabel(Map<String, dynamic> d) {
    final role = (d['applicant_role'] ?? 'phlebotomist').toString().toLowerCase();
    return switch (role) {
      'mobile_nurse' => 'admin_staff_schedule_role_nurse'.tr(),
      'phlebotomist' => 'admin_staff_schedule_role_lab'.tr(),
      'both' => 'admin_staff_schedule_role_both'.tr(),
      'courier' => 'admin_staff_schedule_role_courier'.tr(),
      _ => 'admin_staff_schedule_delivery_badge'.tr(),
    };
  }

  Color _roleColor(Map<String, dynamic> d) {
    final role = (d['applicant_role'] ?? 'phlebotomist').toString().toLowerCase();
    return switch (role) {
      'mobile_nurse' => const Color(0xFF0D9488),
      'phlebotomist' => const Color(0xFF8B5CF6),
      'both' => const Color(0xFF2563EB),
      _ => const Color(0xFF64748B),
    };
  }

  String _shiftTitleOnly(String? s) => switch (s) {
        'night' => 'شەفتی شەو',
        'morning' => 'شەفتی بەیانی',
        'evening' => 'شەفتی ئێوارە',
        'full_flex' => 'تەواوی ڕۆژ',
        _ => 'admin_staff_schedule_shift_custom'.tr(),
      };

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

  String _dayLabel(dynamic dayOfWeek) {
    final key = _dayTranslationKeys[dayOfWeek?.toString() ?? ''];
    return key != null ? key.tr() : (dayOfWeek?.toString() ?? '');
  }

  @override
  void initState() {
    super.initState();
    _loadDrivers();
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

  Future<void> _openDriverSheet(Map<String, dynamic> summary) async {
    final userId = (summary['id'] as num).toInt();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DriverScheduleDetailSheet(
        userId: userId,
        summary: summary,
        dayLabel: _dayLabel,
        roleLabel: _roleLabel(summary),
        roleColor: _roleColor(summary),
        shiftLabel: _shiftTitleOnly(summary['availability_shift']?.toString()),
        workDaysLabel: _workDaysLabel(summary['work_days']?.toString()),
        onSaved: _loadDrivers,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filteredDrivers;
    final onShiftCount =
        _allDrivers.where((d) => d['is_on_shift_now'] == true).length;
    final onlineCount =
        _allDrivers.where((d) => d['duty_status'] == 'available').length;
    final bookedCount = _allDrivers
        .where((d) => ((d['upcoming_count'] as num?)?.toInt() ?? 0) > 0)
        .length;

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
                    // Header + Refresh
                    Row(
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
                                'خشتەی کاتی کارکردنی ستاف',
                                style: AdminUi.title.copyWith(fontSize: 14),
                              ),
                              Text(
                                'کاتی ١٢ سەعاتی • ناوی ستاف و نۆرەدارەکان',
                                style: AdminUi.subtitle.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'نوێکردنەوە',
                          onPressed: _loadDrivers,
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 20,
                            color: _accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 3 Clean KPI Summary Tiles
                    Row(
                      children: [
                        _kpiTile(
                          label: 'کۆی ستاف',
                          value: '${_allDrivers.length}',
                          icon: Iconsax.people,
                          color: _accent,
                        ),
                        const SizedBox(width: 8),
                        _kpiTile(
                          label: 'لە دەوامدا',
                          value: '$onShiftCount',
                          icon: Iconsax.clock,
                          color: const Color(0xFF10B981),
                        ),
                        const SizedBox(width: 8),
                        _kpiTile(
                          label: 'ئۆنلاین لە ئەپ',
                          value: '$onlineCount',
                          icon: Iconsax.wifi,
                          color: const Color(0xFF0EA5E9),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Clean Search Field (crisp search icon)
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12.5,
                        color: AppColors.getTextTitle(context),
                      ),
                      decoration: InputDecoration(
                        hintText: 'گەڕان بە ناوی ستاف، نەخۆش، ژمارە، یان ناوچە...',
                        hintStyle: AdminUi.subtitle.copyWith(fontSize: 12),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: AppColors.getTextSubtitle(context),
                        ),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () =>
                                    setState(() => _searchCtrl.clear()),
                              )
                            : null,
                        filled: true,
                        fillColor: AppColors.getSurface(context),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              BorderSide(color: AppColors.getBorder(context)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              BorderSide(color: AppColors.getBorder(context)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: _accent, width: 1.4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Filter Chips
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _filterChip('all', 'هەمووی (${_allDrivers.length})'),
                          _filterChip('on_shift', 'لە دەوام ($onShiftCount)'),
                          _filterChip('online', 'ئۆنلاین ($onlineCount)'),
                          _filterChip('booked', 'نۆرەدار ($bookedCount)'),
                          _filterChip('lab', 'تاقیگە'),
                          _filterChip('nurse', 'پەرستار'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (rows.isEmpty)
                      Container(
                        decoration: AdminUi.cardDecoration,
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            _allDrivers.isEmpty
                                ? 'admin_staff_schedule_no_providers'.tr(
                                    args: [
                                      'admin_staff_schedule_section_driver_single'
                                          .tr(),
                                    ],
                                  )
                                : 'هیچ ستافێک بەم فلتەرە نەدۆزرایەوە',
                            style: AdminUi.subtitle,
                          ),
                        ),
                      )
                    else
                      ...rows.map(_buildStaffCard),
                  ],
                ),
              );

    if (widget.embedded) {
      return body;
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
      ),
      body: body,
    );
  }

  Widget _kpiTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.getSurface(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.getBorder(context)),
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

  Widget _filterChip(String id, String label) {
    final selected = _filterMode == id;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: GestureDetector(
        onTap: () => setState(() => _filterMode = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? _accent : AppColors.getSurface(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? _accent : AppColors.getBorder(context),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: selected ? Colors.white : AppColors.getTextTitle(context),
            ),
          ),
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

  Widget _buildStaffCard(Map<String, dynamic> d) {
    final roleColor = _roleColor(d);
    final roleText = _roleLabel(d);
    final (dutyLabel, dutyColor) = _dutyInfo(d['duty_status']?.toString());
    final locale = _localeCode;

    final start = (d['today_start_time'] ?? d['start_time'] ?? '08:00').toString();
    final end = (d['today_end_time'] ?? d['end_time'] ?? '22:00').toString();
    final fallbackStart = (d['start_time'] ?? '08:00').toString();
    final fallbackEnd = (d['end_time'] ?? '22:00').toString();
    final todayIsOpen = d['today_is_available'] != false;
    final todayRange12 = TimeFormatUtils.format12Range(
      todayIsOpen ? start : fallbackStart,
      todayIsOpen ? end : fallbackEnd,
      localeCode: locale,
    );

    final matchesWebsite = d['schedule_matches_website'] != false;
    final activeDaysCount = (d['active_days'] as num?)?.toInt() ?? 7;
    final isOnShiftNow = d['is_on_shift_now'] == true;
    final shiftStr = matchesWebsite
        ? _shiftTitleOnly(d['availability_shift']?.toString())
        : 'خشتەی تایبەت ($activeDaysCount ڕۆژ)';
    final workDaysStr = matchesWebsite
        ? _workDaysLabel(d['work_days']?.toString())
        : '${d['slot_minutes'] ?? 60} خولەک · ${d['slot_capacity'] ?? 2}/کات';

    final slotMinutes = (d['slot_minutes'] as num?)?.toInt() ?? 60;
    final slotCapacity = (d['slot_capacity'] as num?)?.toInt() ?? 2;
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

    final todayDow = (d['today_day_of_week'] ?? '').toString();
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
          color: isOnShiftNow
              ? const Color(0xFF10B981).withValues(alpha: 0.35)
              : AppColors.getBorder(context),
        ),
        boxShadow: _isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: InkWell(
        onTap: () => _openDriverSheet(d),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Row: Avatar + Full Name + Phone + Action Pill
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
                          name.isNotEmpty ? name : 'ستاف',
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
                            _miniTag(
                              !todayIsOpen
                                  ? 'ئەمڕۆ پشوو'
                                  : (isOnShiftNow ? 'لە دەوام' : 'دەرەوەی کات'),
                              !todayIsOpen
                                  ? const Color(0xFFEF4444)
                                  : (isOnShiftNow
                                      ? const Color(0xFF059669)
                                      : const Color(0xFF64748B)),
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
                                      horizontal: 5),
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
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
                ],
              ),
              const SizedBox(height: 11),

              // 12-Hour Schedule Highlight Box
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
                          todayIsOpen ? Iconsax.clock : Iconsax.moon,
                          size: 16,
                          color: todayIsOpen ? _accent : const Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            todayIsOpen
                                ? todayRange12
                                : 'ئەمڕۆ پشووە • کاتی ئاسایی: $todayRange12',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: todayIsOpen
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
                            '$shiftStr · $workDaysStr',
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
                          'نۆرە: $slotMinutes خولەک · $slotCapacity/کات',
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

              // 7-Day Availability Strip (highlights Today)
              Row(
                children: _orderedWeekShort.map((pair) {
                  final isOpen = daysMap[pair.$1] ?? true;
                  final isTodayCol = todayDow == pair.$1;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: (isOpen ? const Color(0xFF10B981) : Colors.grey)
                            .withValues(alpha: isOpen ? 0.13 : 0.1),
                        borderRadius: BorderRadius.circular(7),
                        border: isTodayCol
                            ? Border.all(
                                color: isOpen
                                    ? const Color(0xFF059669)
                                    : const Color(0xFF64748B),
                                width: 1.3,
                              )
                            : null,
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

              // Upcoming Booked People Preview (Shows Patient Names & 12h Times!)
              if (upcomingOrders.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                            'نۆرە گیراوەکان ($upcoming):',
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
                            final pName =
                                (o['patient_name'] ?? 'نەخۆش').toString();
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
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.25),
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
                                color: const Color(0xFF059669)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '+${upcoming - 3} کەسی تر',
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
                ),
              ],
            ],
          ),
        ),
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
  final String Function(dynamic) dayLabel;
  final String roleLabel;
  final Color roleColor;
  final String shiftLabel;
  final String workDaysLabel;
  final Future<void> Function() onSaved;

  const _DriverScheduleDetailSheet({
    required this.userId,
    required this.summary,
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

  String get _localeCode => context.locale.languageCode;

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
      final res = await ApiClient.get('/admin/schedules/driver/${widget.userId}');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] as Map<String, dynamic>? ?? {};
        setState(() {
          _week = (data['week'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _availability = (data['availability'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _upcoming = (data['upcoming'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          if (_selectedDayIdx >= _availability.length) _selectedDayIdx = 0;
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
        dayRow['start_time']?.toString(), const TimeOfDay(hour: 8, minute: 0));
    TimeOfDay end = _parseTime(
        dayRow['end_time']?.toString(), const TimeOfDay(hour: 22, minute: 0));
    bool isAvail = dayRow['is_available'] == true || dayRow['is_available'] == 1;
    int slotMinutes = (dayRow['slot_minutes'] as num?)?.toInt() ?? 60;
    int slotCapacity = (dayRow['slot_capacity'] as num?)?.toInt() ?? 2;
    final maxDailyCtrl = TextEditingController(
      text: ((dayRow['max_daily_orders'] ?? 20)).toString(),
    );
    bool applyToAll = false;
    final accent = widget.roleColor;
    final locale = _localeCode;

    await AdminUi.formSheet(
      context: context,
      title: 'admin_staff_schedule_sheet_title'
          .tr(args: [widget.dayLabel(dayRow['day_of_week'])]),
      subtitle: 'admin_staff_schedule_sheet_sub'.tr(),
      submitLabel: 'admin_staff_schedule_save'.tr(),
      builder: (setSheetState, setError) {
        Widget timeBox(
            String label, TimeOfDay value, ValueChanged<TimeOfDay> onPick) {
          return Expanded(
            child: InkWell(
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: value,
                  builder: (ctx, child) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: false),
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
          Row(
            children: [
              timeBox('admin_staff_schedule_start_time'.tr(), start,
                  (v) => start = v),
              const SizedBox(width: 10),
              timeBox(
                  'admin_staff_schedule_end_time'.tr(), end, (v) => end = v),
            ],
          ),
          const SizedBox(height: 14),
          Text('admin_staff_schedule_slot_duration'.tr(),
              style: AdminUi.subtitle),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [15, 30, 45, 60, 90, 120].map((m) {
              final selected = slotMinutes == m;
              return ChoiceChip(
                label: Text('$m ${'admin_staff_schedule_minutes'.tr()}',
                    style: const TextStyle(fontFamily: 'Rabar', fontSize: 12)),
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
                      Text('admin_staff_schedule_orders_per_slot'.tr(),
                          style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                      Text('admin_staff_schedule_orders_per_slot_sub'.tr(),
                          style: AdminUi.subtitle.copyWith(fontSize: 11)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: slotCapacity > 1
                      ? () => setSheetState(() => slotCapacity--)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$slotCapacity',
                    style: AdminUi.title.copyWith(fontSize: 16)),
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
                labelText: 'admin_staff_schedule_max_daily'.tr()),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: applyToAll,
            activeColor: accent,
            onChanged: (v) => setSheetState(() => applyToAll = v ?? false),
            title: Text('admin_staff_schedule_apply_all'.tr(),
                style: const TextStyle(fontFamily: 'Rabar', fontSize: 12.5)),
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
              _week = (data['week'] as List? ?? _week)
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .toList();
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
                          name.isNotEmpty ? name : 'ستاف',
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
                          padding: const EdgeInsets.all(16),
                          children: [
                            // Website registration summary card
                            Container(
                              decoration: AdminUi.cardDecoration,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Iconsax.global,
                                          size: 16, color: accent),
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

                            // Live slots section (12-hour)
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
                                            horizontal: 6, vertical: 6),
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
                                                      d['day_of_week']),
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

                            // Upcoming scheduled orders (shows full patient name, phone & 12h time!)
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
                                    ? 'تاقیگە'
                                    : (isNursing ? 'پەرستاری' : 'دەرمان');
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
                                        child: Icon(Iconsax.user_tick,
                                            color: accent, size: 18),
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
                                                        alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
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

                            // Weekly editable schedule (12-hour format)
                            Text('admin_staff_schedule_weekly_tab'.tr(),
                                style: AdminUi.title),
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
                                      horizontal: 14, vertical: 11),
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
                                                      row['day_of_week']),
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
                                                          alpha: 0.12),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      'ئەمڕۆ',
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
                                                'نۆرە: $sMin خولەک · $sCap/کات',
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
                                      Icon(Iconsax.edit,
                                          size: 16, color: accent),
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
