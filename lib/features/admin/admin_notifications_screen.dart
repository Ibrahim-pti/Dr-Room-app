import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/localization_extensions.dart';
import '../../core/utils/translation_helper.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminNotificationsScreen extends StatefulWidget {
  final List<dynamic>? initialNotificationsOverride;
  final int initialTabIndex;

  const AdminNotificationsScreen({
    super.key,
    this.initialNotificationsOverride,
    this.initialTabIndex = 0,
  });

  @override
  State<AdminNotificationsScreen> createState() =>
      _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen>
    with SingleTickerProviderStateMixin {
  static const Color _accentBlue = Color(0xFF3B82F6);
  static const Color _accentRed = Color(0xFFEF4444);
  static const Color _accentGreen = Color(0xFF10B981);

  late TabController _tabController;
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();

  File? _selectedImage;
  String _selectedType = 'general';
  DateTime _notificationDate = DateTime.now();
  DateTime? _endDate;
  bool _isSubmitting = false;

  List<dynamic> _notifications = [];
  bool _isLoadingHistory = true;

  DateTime? _filterDate;
  DateTimeRange? _filterDateRange;
  int? _filterWeekday;

  static const List<int> _kurdishWeekOrder = [
    DateTime.saturday,
    DateTime.sunday,
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  ];

  static const List<Map<String, dynamic>> _types = [
    {
      'key': 'general',
      'labelKey': 'admin_notifications_type_general',
      'color': Color(0xFF3B82F6),
    },
    {
      'key': 'promo',
      'labelKey': 'admin_notifications_type_promo',
      'color': Color(0xFFEC4899),
    },
    {
      'key': 'alert',
      'labelKey': 'admin_notifications_type_alert',
      'color': Color(0xFFF59E0B),
    },
    {
      'key': 'system',
      'labelKey': 'admin_notifications_type_system',
      'color': Color(0xFF10B981),
    },
  ];

  @override
  void initState() {
    super.initState();
    final safeIdx = widget.initialTabIndex.clamp(0, 2);
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: safeIdx,
    );
    if (widget.initialNotificationsOverride != null) {
      _notifications = List<dynamic>.from(widget.initialNotificationsOverride!);
      _isLoadingHistory = false;
    } else {
      _fetchNotifications();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime? _effectiveDate(dynamic item) {
    return DateFormatUtils.parseFlexibleDate(
      item['notification_date'] ?? item['created_at'],
    );
  }

  bool _isArchivedItem(dynamic item) {
    if (item['is_effectively_archived'] == true ||
        item['is_archived'] == true ||
        item['is_archived'] == 1) {
      return true;
    }
    final endDt = DateFormatUtils.parseFlexibleDate(item['end_date']);
    if (endDt != null && _dayOnly(endDt).isBefore(_dayOnly(DateTime.now()))) {
      return true;
    }
    return false;
  }

  bool get _hasActiveFilter =>
      _filterDate != null ||
      _filterDateRange != null ||
      _filterWeekday != null;

  List<dynamic> _applyFilter(List<dynamic> source) {
    if (!_hasActiveFilter) return source;
    return source.where((n) {
      final dt = _effectiveDate(n);
      if (dt == null) return false;
      final d = _dayOnly(dt);
      if (_filterDate != null && d != _dayOnly(_filterDate!)) return false;
      if (_filterDateRange != null) {
        final s = _dayOnly(_filterDateRange!.start);
        final e = _dayOnly(_filterDateRange!.end);
        if (d.isBefore(s) || d.isAfter(e)) return false;
      }
      if (_filterWeekday != null && dt.weekday != _filterWeekday) return false;
      return true;
    }).toList();
  }

  Future<void> _fetchNotifications() async {
    if (widget.initialNotificationsOverride != null) return;
    if (mounted) setState(() => _isLoadingHistory = true);
    try {
      final res = await ApiClient.get('/admin/notifications?scope=admin');
      if (!mounted) return;
      setState(() {
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          _notifications = decoded is List
              ? decoded
              : (decoded is Map && decoded['data'] is List
                  ? decoded['data'] as List
                  : []);
        }
        _isLoadingHistory = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  Future<void> _pickComposeDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _notificationDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _notificationDate = picked;
      if (_endDate != null && _dayOnly(_endDate!).isBefore(_dayOnly(picked))) {
        _endDate = picked;
      }
    });
  }

  Future<void> _pickComposeEndDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _notificationDate,
      firstDate: _dayOnly(_notificationDate),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _endDate = picked);
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (picked != null && mounted) {
      setState(() => _selectedImage = File(picked.path));
    }
  }

  Future<void> _pickFilterDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterDate ?? now,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _filterDate = picked;
      _filterDateRange = null;
    });
  }

  Future<void> _pickFilterRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: _filterDateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 7)),
            end: now,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _filterDateRange = picked;
      _filterDate = null;
    });
  }

  void _toggleTodayFilter() {
    final today = _dayOnly(DateTime.now());
    setState(() {
      if (_filterDate != null && _dayOnly(_filterDate!) == today) {
        _filterDate = null;
      } else {
        _filterDate = today;
        _filterDateRange = null;
      }
    });
  }

  void _clearFilters() {
    setState(() {
      _filterDate = null;
      _filterDateRange = null;
      _filterWeekday = null;
    });
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _sendNotification() async {
    final title = _titleController.text.trim();
    final message = _messageController.text.trim();

    if (title.isEmpty) {
      AdminUi.toast(
        context,
        'admin_notifications_title_required'.tr(),
        isError: true,
      );
      return;
    }

    if (message.isEmpty) {
      AdminUi.toast(
        context,
        'admin_notifications_msg_required'.tr(),
        isError: true,
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiClient.baseUrl}/admin/notifications'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['Accept'] = 'application/json';
      request.headers['Accept-Language'] = ApiClient.activeLocale;
      request.fields['title'] = title;
      request.fields['message'] = message;
      request.fields['type'] = _selectedType;
      request.fields['notification_date'] = _isoDate(_notificationDate);
      if (_endDate != null) {
        request.fields['end_date'] = _isoDate(_endDate!);
      }

      try {
        final trFields = await TranslationHelper.translateFields({
          'title': title,
          'message': message,
        }).timeout(const Duration(seconds: 3));

        if (trFields.isNotEmpty) {
          request.fields['title_en'] = trFields['title']?['en'] ?? '';
          request.fields['title_ar'] = trFields['title']?['ar'] ?? '';
          request.fields['title_kmr'] = trFields['title']?['kmr'] ?? '';
          request.fields['message_en'] = trFields['message']?['en'] ?? '';
          request.fields['message_ar'] = trFields['message']?['ar'] ?? '';
          request.fields['message_kmr'] = trFields['message']?['kmr'] ?? '';
        }
      } catch (e) {
        debugPrint('Translation skipped: $e');
      }

      if (_selectedImage != null) {
        request.files.add(
          await http.MultipartFile.fromPath('image', _selectedImage!.path),
        );
      }

      final streamedRes =
          await request.send().timeout(const Duration(seconds: 15));
      final res = await http.Response.fromStream(streamedRes);

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (res.statusCode >= 200 && res.statusCode < 300) {
        _titleController.clear();
        _messageController.clear();
        setState(() {
          _selectedImage = null;
          _selectedType = 'general';
          _notificationDate = DateTime.now();
          _endDate = null;
        });

        AdminUi.toast(context, 'admin_notifications_sent_ok'.tr());
        _fetchNotifications();
      } else {
        AdminUi.toast(
          context,
          '${'admin_notifications_send_fail'.tr()} (${res.statusCode})',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        AdminUi.toast(
          context,
          '${'error_occurred'.tr()}: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _toggleArchive(dynamic item, bool toArchive) async {
    final id = item['id'];
    if (id == null) return;
    try {
      final endpoint = toArchive
          ? '/admin/notifications/$id/archive'
          : '/admin/notifications/$id/restore';
      final response = await ApiClient.post(endpoint);
      if (!mounted) return;
      if (response.statusCode == 200) {
        AdminUi.toast(
          context,
          toArchive
              ? 'admin_notifications_archived_ok'.tr()
              : 'admin_notifications_restored_ok'.tr(),
        );
        _fetchNotifications();
      } else {
        AdminUi.toast(
          context,
          '${'error_occurred'.tr()} (${response.statusCode})',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _deleteNotification(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'admin_notifications_delete_title'.tr(),
          style: const TextStyle(
            fontFamily: 'Rabar',
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'admin_notifications_delete_msg'.tr(),
          style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text('cancel'.tr(), style: const TextStyle(fontFamily: 'Rabar')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(
              'delete'.tr(),
              style: const TextStyle(
                color: _accentRed,
                fontFamily: 'Rabar',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final res = await ApiClient.delete('/admin/notifications/$id');
      if (!mounted) return;
      if (res.statusCode == 200 || res.statusCode == 204) {
        AdminUi.toast(context, 'admin_notifications_deleted_ok'.tr());
        _fetchNotifications();
      } else {
        AdminUi.toast(
          context,
          '${'error_occurred'.tr()} (${res.statusCode})',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Map<String, dynamic> _typeMeta(String? key) {
    final normalized = (key ?? 'general').toLowerCase().trim();
    return _types.firstWhere(
      (t) => t['key'] == normalized,
      orElse: () => _types.first,
    );
  }

  String _formatDateWithWeekday(dynamic item, String localeCode) {
    final eff = _effectiveDate(item);
    if (eff == null) return '—';
    final createdDt = DateFormatUtils.parseFlexibleDate(item['created_at']);
    if (createdDt != null) {
      final combined = DateTime(
        eff.year,
        eff.month,
        eff.day,
        createdDt.hour,
        createdDt.minute,
        createdDt.second,
      );
      return DateFormatUtils.formatLocalizedDateTimeWithWeekday12(
        combined,
        localeCode: localeCode,
        includeTimeIfPresent: true,
      );
    }
    final weekday = DateFormatUtils.weekdayName(
      eff.weekday,
      localeCode: localeCode,
    );
    final shortDate =
        DateFormatUtils.formatShortDate(eff, localeCode: localeCode);
    return '$weekday · $shortDate';
  }

  AdminReportPayload _buildPdfPayload() {
    final localeCode = context.locale.languageCode;
    final filteredAll = _applyFilter(_notifications);
    final activeItems = filteredAll.where((n) => !_isArchivedItem(n)).toList();
    final archivedItems = filteredAll.where(_isArchivedItem).toList();

    final filterNotes = <String>[];
    if (_filterDate != null) {
      final day = DateFormatUtils.weekdayName(
        _filterDate!.weekday,
        localeCode: localeCode,
      );
      filterNotes.add(
        'admin_orders_filter_date_note'.tr(
          args: ['$day · ${DateFormatUtils.formatShortDate(_filterDate!, localeCode: localeCode)}'],
        ),
      );
    } else if (_filterDateRange != null) {
      final start = DateFormatUtils.formatShortDate(
        _filterDateRange!.start,
        localeCode: localeCode,
      );
      final end = DateFormatUtils.formatShortDate(
        _filterDateRange!.end,
        localeCode: localeCode,
      );
      filterNotes.add(
        'admin_orders_filter_date_note'.tr(args: ['$start → $end']),
      );
    }
    if (_filterWeekday != null) {
      final dayName = DateFormatUtils.weekdayName(
        _filterWeekday!,
        localeCode: localeCode,
      );
      filterNotes.add(
        'admin_orders_filter_day_note'.tr(args: [dayName]),
      );
    }

    return AdminReportPayload(
      reportTitle: 'admin_notifications_pdf_title'.tr(),
      reportSubtitle: 'admin_notifications_pdf_sub'.tr(),
      fileNamePrefix: 'admin_notifications_report',
      accentColor: PdfColor.fromInt(_accentBlue.toARGB32()),
      badgeLabel: '${filteredAll.length}',
      filterNotes: filterNotes,
      kpis: [
        AdminPdfKpi(
          label: 'admin_notifications_tab_active'.tr(),
          value: '${activeItems.length}',
        ),
        AdminPdfKpi(
          label: 'admin_notifications_tab_archive'.tr(),
          value: '${archivedItems.length}',
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'admin_notifications_pdf_title'.tr(),
          columns: [
            AdminPdfColumn(header: '#', flex: 0.6),
            AdminPdfColumn(
              header: 'admin_notifications_date_label'.tr(),
              flex: 1.8,
            ),
            AdminPdfColumn(
              header: 'admin_notifications_type_label'.tr(),
              flex: 1.1,
            ),
            AdminPdfColumn(
              header: 'admin_notifications_title_label'.tr(),
              flex: 1.8,
            ),
            AdminPdfColumn(
              header: 'admin_notifications_msg_label'.tr(),
              flex: 2.3,
            ),
            AdminPdfColumn(
              header: 'status'.tr(),
              flex: 1.0,
            ),
          ],
          rows: filteredAll.asMap().entries.map((entry) {
            final idx = entry.key + 1;
            final item = entry.value;
            final isArch = _isArchivedItem(item);
            final typeInfo = _typeMeta(item['type']?.toString());
            final title = context.localizedField(item, 'title', fallback: '—');
            final msg = context.localizedField(item, 'message', fallback: '—');
            final eff = _effectiveDate(item);
            final dateCell = eff == null
                ? '—'
                : '${DateFormatUtils.weekdayName(eff.weekday, localeCode: localeCode)} · ${DateFormatUtils.formatShortDate(eff, localeCode: localeCode)}';
            return [
              AdminPdfCell('$idx'),
              AdminPdfCell(dateCell),
              AdminPdfCell((typeInfo['labelKey'] as String).tr()),
              AdminPdfCell(title, bold: true),
              AdminPdfCell(msg),
              AdminPdfCell(
                isArch
                    ? 'admin_banners_status_archived'.tr()
                    : 'admin_banners_status_active'.tr(),
              ),
            ];
          }).toList(),
          emptyMessage: 'admin_notifications_empty_active'.tr(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filteredAll = _applyFilter(_notifications);
    final activeList = filteredAll.where((n) => !_isArchivedItem(n)).toList();
    final archivedList = filteredAll.where(_isArchivedItem).toList();

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AppBar(
        backgroundColor: AppColors.getSurface(context),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_rounded,
            size: 20,
            color: AppColors.getTextTitle(context),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'admin_notifications_title'.tr(),
          style: TextStyle(
            color: AppColors.getTextTitle(context),
            fontFamily: 'Rabar',
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          AdminPdfActions(
            buildPayload: _buildPdfPayload,
            enabled: _notifications.isNotEmpty,
            accentColor: _accentBlue,
            compact: true,
          ),
          const SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: _accentBlue,
                borderRadius: BorderRadius.circular(10),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: Colors.white,
              unselectedLabelColor: AppColors.getTextSubtitle(context),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              labelStyle: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelStyle: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                Tab(
                  child: Text(
                    'admin_notifications_tab_send'.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Tab(
                  child: Text(
                    '${'admin_notifications_tab_active'.tr()} (${activeList.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Tab(
                  child: Text(
                    '${'admin_notifications_tab_archive'.tr()} (${archivedList.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildComposeTab(context, isDark),
          _buildHistoryTab(
            context,
            items: activeList,
            isArchiveTab: false,
            isDark: isDark,
          ),
          _buildHistoryTab(
            context,
            items: archivedList,
            isArchiveTab: true,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildComposeTab(BuildContext context, bool isDark) {
    final localeCode = context.locale.languageCode;
    final composeWeekday = DateFormatUtils.weekdayName(
      _notificationDate.weekday,
      localeCode: localeCode,
    );
    final composeDateStr = DateFormatUtils.formatShortDate(
      _notificationDate,
      localeCode: localeCode,
    );
    final endDateStr = _endDate == null
        ? null
        : '${DateFormatUtils.weekdayName(_endDate!.weekday, localeCode: localeCode)} · ${DateFormatUtils.formatShortDate(_endDate!, localeCode: localeCode)}';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hero Card (flat gradient, no shadow)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Iconsax.notification_bing,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'admin_notifications_hero_title'.tr(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'Rabar',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'admin_notifications_hero_sub'.tr(),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontFamily: 'Rabar',
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ).animate().fadeIn().slideY(begin: -0.06, end: 0),

          const SizedBox(height: 20),

          // Date & Weekday + Optional Archive/End Date
          Text(
            'admin_notifications_date_label'.tr(),
            style: TextStyle(
              color: AppColors.getTextTitle(context),
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: _pickComposeDate,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _accentBlue.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _accentBlue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Iconsax.calendar_1,
                      color: _accentBlue,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '$composeWeekday · $composeDateStr',
                      style: TextStyle(
                        color: AppColors.getTextTitle(context),
                        fontFamily: 'Rabar',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.edit_calendar_rounded,
                    size: 18,
                    color: AppColors.getTextSubtitle(context),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),
          Text(
            'admin_notifications_end_date_label'.tr(),
            style: TextStyle(
              color: AppColors.getTextSubtitle(context),
              fontFamily: 'Rabar',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: _pickComposeEndDate,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Iconsax.archive_1,
                    color: Color(0xFFF59E0B),
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      endDateStr ?? 'admin_notifications_pick_end_date'.tr(),
                      style: TextStyle(
                        color: endDateStr != null
                            ? AppColors.getTextTitle(context)
                            : AppColors.getTextSubtitle(context),
                        fontFamily: 'Rabar',
                        fontSize: 13,
                        fontWeight:
                            endDateStr != null ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (_endDate != null)
                    GestureDetector(
                      onTap: () => setState(() => _endDate = null),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.getTextSubtitle(context),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Type Selector
          Text(
            'admin_notifications_type_label'.tr(),
            style: TextStyle(
              color: AppColors.getTextTitle(context),
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _types.map((type) {
                final isSelected = _selectedType == type['key'];
                final Color typeColor = type['color'] as Color;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _selectedType = type['key']),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? typeColor
                            : AppColors.getSurface(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? typeColor
                              : AppColors.getBorder(context),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        (type['labelKey'] as String).tr(),
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppColors.getTextTitle(context),
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 20),

          // Title Field
          Text(
            'admin_notifications_title_label'.tr(),
            style: TextStyle(
              color: AppColors.getTextTitle(context),
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.getSurface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: TextField(
              controller: _titleController,
              style: TextStyle(
                color: AppColors.getTextTitle(context),
                fontFamily: 'Rabar',
                fontSize: 14,
              ),
              decoration: InputDecoration(
                hintText: 'admin_notifications_title_hint'.tr(),
                hintStyle: TextStyle(
                  color: AppColors.getTextSubtitle(context),
                  fontFamily: 'Rabar',
                  fontSize: 13,
                ),
                prefixIcon: const Icon(
                  Iconsax.edit_2,
                  color: Color(0xFF3B82F6),
                  size: 20,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),

          const SizedBox(height: 18),

          // Message Field
          Text(
            'admin_notifications_msg_label'.tr(),
            style: TextStyle(
              color: AppColors.getTextTitle(context),
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.getSurface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: TextField(
              controller: _messageController,
              maxLines: 4,
              style: TextStyle(
                color: AppColors.getTextTitle(context),
                fontFamily: 'Rabar',
                fontSize: 14,
              ),
              decoration: InputDecoration(
                hintText: 'admin_notifications_msg_hint'.tr(),
                hintStyle: TextStyle(
                  color: AppColors.getTextSubtitle(context),
                  fontFamily: 'Rabar',
                  fontSize: 13,
                ),
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(bottom: 54),
                  child: Icon(
                    Iconsax.message_text,
                    color: Color(0xFF3B82F6),
                    size: 20,
                  ),
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),

          const SizedBox(height: 18),

          // Image Upload Section
          Text(
            'admin_notifications_image_label'.tr(),
            style: TextStyle(
              color: AppColors.getTextTitle(context),
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _pickImage,
            child: Container(
              width: double.infinity,
              height: _selectedImage != null ? 180 : 100,
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: _selectedImage != null
                  ? Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: Image.file(
                            _selectedImage!,
                            width: double.infinity,
                            height: 180,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedImage = null),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Iconsax.image,
                          color: Color(0xFF3B82F6),
                          size: 32,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'admin_notifications_pick_image'.tr(),
                          style: TextStyle(
                            color: AppColors.getTextSubtitle(context),
                            fontFamily: 'Rabar',
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 22),

          // Live Preview Card (zero shadow)
          if (_titleController.text.isNotEmpty ||
              _messageController.text.isNotEmpty) ...[
            Text(
              'admin_notifications_preview_label'.tr(),
              style: TextStyle(
                color: AppColors.getTextTitle(context),
                fontFamily: 'Rabar',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.45),
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/app_icon.png',
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => const Icon(
                          Icons.notifications_active_rounded,
                          color: Color(0xFF3B82F6),
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _titleController.text.isEmpty
                                    ? 'admin_notifications_title_label'.tr()
                                    : _titleController.text,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Rabar',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const Text(
                              'Dr-Room',
                              style: TextStyle(
                                color: Color(0xFF60A5FA),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$composeWeekday · $composeDateStr',
                          style: const TextStyle(
                            color: Color(0xFF93C5FD),
                            fontFamily: 'Rabar',
                            fontSize: 11,
                          ),
                        ),
                        if (_messageController.text.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            _messageController.text,
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontFamily: 'Rabar',
                              fontSize: 12,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ).animate().fadeIn().slideY(begin: 0.08, end: 0),
            const SizedBox(height: 22),
          ],

          // Submit Button
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _sendNotification,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
                disabledBackgroundColor:
                    const Color(0xFF3B82F6).withValues(alpha: 0.6),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'admin_notifications_send_btn'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontFamily: 'Rabar',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(
    BuildContext context, {
    required List<dynamic> items,
    required bool isArchiveTab,
    required bool isDark,
  }) {
    if (_isLoadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        _buildDateDayFilterBar(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _fetchNotifications,
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 60),
                      Icon(
                        isArchiveTab
                            ? Iconsax.archive_1
                            : Iconsax.notification_bing,
                        size: 52,
                        color: AppColors.getTextSubtitle(context)
                            .withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          isArchiveTab
                              ? 'admin_notifications_empty_archive'.tr()
                              : 'admin_notifications_empty_active'.tr(),
                          style: TextStyle(
                            color: AppColors.getTextSubtitle(context),
                            fontFamily: 'Rabar',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, idx) => _buildNotificationCard(
                      context,
                      items[idx],
                      isArchiveTab: isArchiveTab,
                      isDark: isDark,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateDayFilterBar(BuildContext context) {
    final localeCode = context.locale.languageCode;
    final today = _dayOnly(DateTime.now());
    final isTodaySelected =
        _filterDate != null && _dayOnly(_filterDate!) == today;
    final isAllDates = _filterDate == null && _filterDateRange == null;

    String? singleDateLabel;
    if (_filterDate != null && !isTodaySelected) {
      singleDateLabel = DateFormatUtils.formatShortDate(
        _filterDate!,
        localeCode: localeCode,
      );
    }

    String? rangeLabel;
    if (_filterDateRange != null) {
      final s = DateFormatUtils.formatShortDate(
        _filterDateRange!.start,
        localeCode: localeCode,
      );
      final e = DateFormatUtils.formatShortDate(
        _filterDateRange!.end,
        localeCode: localeCode,
      );
      rangeLabel = '$s → $e';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        border: Border(
          bottom: BorderSide(color: AppColors.getBorder(context)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipBtn(
                  label: 'admin_orders_all_dates'.tr(),
                  icon: Iconsax.calendar,
                  selected: isAllDates,
                  onTap: () => setState(() {
                    _filterDate = null;
                    _filterDateRange = null;
                  }),
                ),
                const SizedBox(width: 8),
                _FilterChipBtn(
                  label: 'admin_orders_today'.tr(),
                  icon: Iconsax.calendar_1,
                  selected: isTodaySelected,
                  onTap: _toggleTodayFilter,
                ),
                const SizedBox(width: 8),
                _FilterChipBtn(
                  label: singleDateLabel ?? 'admin_orders_pick_date'.tr(),
                  icon: Iconsax.calendar_search,
                  selected: _filterDate != null && !isTodaySelected,
                  onTap: _pickFilterDate,
                ),
                const SizedBox(width: 8),
                _FilterChipBtn(
                  label: rangeLabel ?? 'admin_orders_pick_range'.tr(),
                  icon: Iconsax.calendar_tick,
                  selected: _filterDateRange != null,
                  onTap: _pickFilterRange,
                ),
                if (_hasActiveFilter) ...[
                  const SizedBox(width: 8),
                  _FilterChipBtn(
                    label: 'admin_orders_clear_filter'.tr(),
                    icon: Icons.close_rounded,
                    selected: false,
                    accentColor: _accentRed,
                    onTap: _clearFilters,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipBtn(
                  label: 'admin_orders_all_days'.tr(),
                  selected: _filterWeekday == null,
                  compact: true,
                  onTap: () => setState(() => _filterWeekday = null),
                ),
                for (final iso in _kurdishWeekOrder) ...[
                  const SizedBox(width: 6),
                  _FilterChipBtn(
                    label: DateFormatUtils.weekdayName(
                      iso,
                      localeCode: localeCode,
                    ),
                    selected: _filterWeekday == iso,
                    compact: true,
                    onTap: () => setState(
                      () => _filterWeekday = _filterWeekday == iso ? null : iso,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    dynamic item, {
    required bool isArchiveTab,
    required bool isDark,
  }) {
    final localeCode = context.locale.languageCode;
    final id = item['id'];
    final typeInfo = _typeMeta(item['type']?.toString());
    final Color typeColor = typeInfo['color'] as Color;
    final String typeLabel = (typeInfo['labelKey'] as String).tr();
    final String title = context.localizedField(
      item,
      'title',
      fallback: 'notification_default_title'.tr(),
    );
    final String message = context.localizedField(item, 'message', fallback: '');
    final String dateText = _formatDateWithWeekday(item, localeCode);
    final String? endDateRaw = item['end_date']?.toString();
    final endDt = endDateRaw != null && endDateRaw.isNotEmpty
        ? DateFormatUtils.parseFlexibleDate(endDateRaw)
        : null;
    final String? imageUrl = item['image_url']?.toString() ??
        (item['image_path'] != null && item['image_path'].toString().isNotEmpty
            ? ApiClient.getImageUrl(item['image_path'].toString())
            : null);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isArchiveTab
              ? (isDark
                  ? const Color(0xFF475569)
                  : const Color(0xFFCBD5E1))
              : AppColors.getBorder(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: typeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        typeLabel,
                        style: TextStyle(
                          color: typeColor,
                          fontFamily: 'Rabar',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (isArchiveTab
                                ? const Color(0xFF64748B)
                                : _accentGreen)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        isArchiveTab
                            ? 'admin_banners_status_archived'.tr()
                            : 'admin_banners_status_active'.tr(),
                        style: TextStyle(
                          color: isArchiveTab
                              ? const Color(0xFF64748B)
                              : _accentGreen,
                          fontFamily: 'Rabar',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (id is int) ...[
                const SizedBox(width: 8),
                Text(
                  '#$id',
                  style: TextStyle(
                    color: AppColors.getTextSubtitle(context),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // Weekday + Date + 12h Time badge
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _accentBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Iconsax.calendar_1,
                      size: 13,
                      color: _accentBlue,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        dateText,
                        style: const TextStyle(
                          color: _accentBlue,
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (endDt != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'admin_banners_ends_on'.tr(
                      args: [
                        DateFormatUtils.formatShortDate(
                          endDt,
                          localeCode: localeCode,
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      color: Color(0xFFD97706),
                      fontFamily: 'Rabar',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: AppColors.getTextTitle(context),
              fontFamily: 'Rabar',
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              message,
              style: TextStyle(
                color: AppColors.getTextSubtitle(context),
                fontFamily: 'Rabar',
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
          if (imageUrl != null && imageUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                imageUrl,
                height: 120,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _toggleArchive(item, !isArchiveTab),
                  icon: Icon(
                    isArchiveTab
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                    size: 16,
                  ),
                  label: Text(
                    isArchiveTab
                        ? 'admin_banners_restore_btn'.tr()
                        : 'admin_banners_archive_btn'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isArchiveTab
                        ? _accentGreen
                        : const Color(0xFFD97706),
                    side: BorderSide(
                      color: (isArchiveTab
                              ? _accentGreen
                              : const Color(0xFFF59E0B))
                          .withValues(alpha: 0.45),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () {
                  if (id != null) _deleteNotification(int.parse('$id'));
                },
                icon: const Icon(Iconsax.trash, color: _accentRed, size: 19),
                tooltip: 'delete'.tr(),
                style: IconButton.styleFrom(
                  backgroundColor: _accentRed.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterChipBtn extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool compact;
  final Color? accentColor;
  final VoidCallback onTap;

  const _FilterChipBtn({
    required this.label,
    this.icon,
    required this.selected,
    this.compact = false,
    this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = accentColor ?? const Color(0xFF3B82F6);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(compact ? 10 : 12),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 6 : 7,
        ),
        decoration: BoxDecoration(
          color: selected ? active : Colors.transparent,
          borderRadius: BorderRadius.circular(compact ? 10 : 12),
          border: Border.all(
            color: selected ? active : AppColors.getBorder(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13.5,
                color: selected ? Colors.white : (accentColor ?? active),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? Colors.white
                    : (accentColor ?? AppColors.getTextTitle(context)),
                fontFamily: 'Rabar',
                fontSize: compact ? 11.5 : 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
