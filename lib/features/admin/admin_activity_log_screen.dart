import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:intl/intl.dart' as intl;

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/time_format_utils.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/activity_log_pdf_service.dart';

/// Who changed what, and when. Written automatically by the LogsActivity
/// trait on the backend — nothing here needs the staff to remember to log.
///
/// Supports period filters (today / 7 days / this month / last month / custom
/// range), action + text filters, a live summary and PDF export of exactly what
/// is being filtered. Talks to the v2 endpoints (`summary`, `from`/`to`,
/// `/export`) and degrades gracefully to client-side filtering when running
/// against an older backend.
class AdminActivityLogScreen extends StatefulWidget {
  const AdminActivityLogScreen({super.key});

  @override
  State<AdminActivityLogScreen> createState() => _AdminActivityLogScreenState();
}

class _AdminActivityLogScreenState extends State<AdminActivityLogScreen> {
  static const _slate = Color(0xFF475569);
  static const _green = Color(0xFF10B981);
  static const _blue = Color(0xFF2563EB);
  static const _red = Color(0xFFEF4444);
  static const _amber = Color(0xFFD97706);

  final _searchController = TextEditingController();

  List<dynamic> _logs = [];
  Map<String, dynamic>? _serverSummary;
  bool _serverFiltering = false; // true once the backend answered with `summary`

  String _action = '';
  String _period = 'all'; // all | today | 7d | month | last_month | custom
  DateTimeRange? _customRange;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isExporting = false;
  int _currentPage = 1;
  int _lastPage = 1;
  String? _error;

  static const _actionFilterKeys = [
    (value: '', key: 'activity_filter_all'),
    (value: 'created', key: 'activity_filter_created'),
    (value: 'updated', key: 'activity_filter_updated'),
    (value: 'deleted', key: 'activity_filter_deleted'),
    (value: 'hid_review', key: 'activity_filter_hid_review'),
    (value: 'restored_review', key: 'activity_filter_restored_review'),
    (value: 'deleted_review', key: 'activity_filter_deleted_review'),
  ];

  static const _periodFilterKeys = [
    (value: 'all', key: 'period_all_time'),
    (value: 'today', key: 'period_today'),
    (value: '7d', key: 'period_7_days_short'),
    (value: 'month', key: 'period_this_month'),
    (value: 'last_month', key: 'period_last_month'),
    (value: 'custom', key: 'period_custom_date'),
  ];

  /// Model class → Kurdish noun, so a row says *what kind* of thing changed.
  static const _subjectNames = {
    'Order': 'داواکاری',
    'Driver': 'شۆفێر',
    'User': 'بەکارهێنەر',
    'AppNotification': 'ئاگادارکردنەوە',
    'RecruitmentOption': 'بژاردەی دامەزراندن',
    'Coupon': 'کۆپۆن',
    'Article': 'وتار',
    'Banner': 'بانەر',
    'Lab': 'تاقیگە',
    'Nurse': 'پەرستار',
    'Pharmacy': 'دەرمانخانە',
    'Doctor': 'پزیشک',
    'Expense': 'خەرجی',
    'Appointment': 'نۆرە',
    'Transaction': 'مامەڵە',
    'SupportTicket': 'تیکێت',
    'LabResult': 'ئەنجامی تاقیگە',
  };

  static const _translatedSubjectKeys = {
    'LabReview': 'subject_lab_review',
    'NurseReview': 'subject_nurse_review',
    'DoctorReview': 'subject_doctor_review',
    'PharmacyReview': 'subject_pharmacy_review',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── Period handling ────────────────────────────────────────────────────

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Inclusive local-day range for the selected period; null bounds = open.
  (DateTime?, DateTime?) _range() {
    final today = _day(DateTime.now());
    switch (_period) {
      case 'today':
        return (today, today);
      case '7d':
        return (today.subtract(const Duration(days: 6)), today);
      case 'month':
        return (DateTime(today.year, today.month, 1), today);
      case 'last_month':
        final firstThis = DateTime(today.year, today.month, 1);
        final lastPrev = firstThis.subtract(const Duration(days: 1));
        return (DateTime(lastPrev.year, lastPrev.month, 1), lastPrev);
      case 'custom':
        if (_customRange == null) return (null, null);
        return (_day(_customRange!.start), _day(_customRange!.end));
      default:
        return (null, null);
    }
  }

  static String _iso(DateTime d) => intl.DateFormat('yyyy-MM-dd').format(d);

  /// Query fragments shared by the list and the PDF export.
  List<String> _filterParams() {
    final (from, to) = _range();
    return [
      if (_action.isNotEmpty) 'action=$_action',
      if (_searchController.text.trim().isNotEmpty)
        'search=${Uri.encodeQueryComponent(_searchController.text.trim())}',
      if (from != null) 'from=${_iso(from)}',
      if (to != null) 'to=${_iso(to)}',
    ];
  }

  bool _inRange(dynamic raw) {
    final (from, to) = _range();
    if (from == null && to == null) return true;
    final d = DateTime.tryParse('$raw')?.toLocal();
    if (d == null) return false;
    final day = _day(d);
    if (from != null && day.isBefore(from)) return false;
    if (to != null && day.isAfter(to)) return false;
    return true;
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = picked;
      _period = 'custom';
    });
    _load();
  }

  // ── Data ───────────────────────────────────────────────────────────────

  Future<void> _load({bool loadMore = false}) async {
    if (loadMore) {
      if (_isLoadingMore || _currentPage >= _lastPage) return;
      setState(() => _isLoadingMore = true);
    } else {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    final targetPage = loadMore ? _currentPage + 1 : 1;
    final query = '?${['page=$targetPage', ..._filterParams()].join('&')}';

    try {
      final res = await ApiClient.get('/admin/activity-logs$query');
      if (!mounted) return;

      if (res.statusCode == 200) {
        final page = jsonDecode(res.body);
        final items = page is Map ? ((page['data'] as List?) ?? []) : (page as List);
        setState(() {
          _logs = loadMore ? [..._logs, ...items] : items;
          _currentPage = page is Map ? ((page['current_page'] as num?)?.toInt() ?? targetPage) : 1;
          _lastPage = page is Map ? ((page['last_page'] as num?)?.toInt() ?? 1) : 1;
          if (!loadMore) {
            _serverFiltering = page is Map && page['summary'] is Map;
            _serverSummary = _serverFiltering
                ? Map<String, dynamic>.from(page['summary'] as Map)
                : null;
          }
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  /// Rows actually shown. A v2 backend already filtered by date; an older one
  /// ignores `from`/`to`, so the same filter is applied here.
  List<Map<String, dynamic>> get _visible {
    final rows = _logs.whereType<Map>().map((e) => Map<String, dynamic>.from(e));
    return (_serverFiltering ? rows : rows.where((l) => _inRange(l['created_at']))).toList();
  }

  Map<String, dynamic> _summaryOf(List<Map<String, dynamic>> rows) {
    final byAction = <String, int>{};
    final staff = <String>{};
    for (final l in rows) {
      final a = (l['action'] ?? '').toString();
      byAction[a] = (byAction[a] ?? 0) + 1;
      final n = (l['user_name'] ?? '').toString();
      if (n.isNotEmpty) staff.add(n);
    }
    return {'total': rows.length, 'staff': staff.length, 'by_action': byAction};
  }

  /// Data for the PDF: the v2 export endpoint, or — on an older backend — the
  /// same filters replayed through the paged list endpoint.
  Future<Map<String, dynamic>> _exportData() async {
    final params = _filterParams();
    final filters = {
      'action': _action,
      'search': _searchController.text.trim(),
      'from': _range().$1 == null ? '' : _iso(_range().$1!),
      'to': _range().$2 == null ? '' : _iso(_range().$2!),
    };

    final res = await ApiClient.get(
      '/admin/activity-logs/export${params.isEmpty ? '' : '?${params.join('&')}'}',
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body)['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
    } else if (res.statusCode != 404 && res.statusCode != 405) {
      throw Exception(AdminUi.readError(res));
    }

    // Fallback (older backend): collect pages, filter by date locally.
    final collected = <Map<String, dynamic>>[];
    var truncated = false;
    for (var page = 1; page <= 15; page++) {
      final r = await ApiClient.get(
        '/admin/activity-logs?${['page=$page', 'per_page=100', ...params].join('&')}',
      );
      if (r.statusCode != 200) throw Exception(AdminUi.readError(r));
      final body = jsonDecode(r.body);
      final rows = (body is Map ? (body['data'] as List?) : body as List?) ?? [];
      collected.addAll(rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
      final last = body is Map ? ((body['last_page'] as num?)?.toInt() ?? 1) : 1;
      if (page >= last) break;
      if (page == 15) truncated = true;
    }
    final filtered = collected.where((l) => _inRange(l['created_at'])).toList();

    Map<String, dynamic> branding = {};
    try {
      final b = await ApiClient.get('/admin/report-settings');
      if (b.statusCode == 200) {
        final d = jsonDecode(b.body)['data'];
        if (d is Map) branding = Map<String, dynamic>.from(d);
      }
    } catch (_) {}

    return {
      'logs': filtered,
      'summary': _summaryOf(filtered),
      'truncated': truncated,
      'filters': filters,
      'branding': branding,
      'generated_at': intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
    };
  }

  Future<void> _exportPdf({required bool share}) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final data = await _exportData();
      if (share) {
        await ActivityLogPdfService.share(data);
      } else {
        await ActivityLogPdfService.preview(data);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '${'activity_log_pdf_err'.tr()}: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rows = _visible;

    // Day-grouped flat list: String = day header, Map = log row.
    final entries = <Object>[];
    String? lastDay;
    for (final l in rows) {
      final day = _dayLabel(l['created_at']);
      if (day != lastDay) {
        entries.add(day);
        lastDay = day;
      }
      entries.add(l);
    }

    final summary = _serverSummary ?? _summaryOf(rows);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AdminAppBar(
        title: 'activity_log_title'.tr(),
        subtitle: 'activity_log_subtitle'.tr(),
        icon: Iconsax.document_text,
        iconColor: _slate,
        iconBackgroundColor: isDark ? _slate.withValues(alpha: 0.2) : const Color(0xFFF1F5F9),
        showBackButton: true,
        actions: [
          if (_isExporting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            IconButton(
              tooltip: 'activity_log_pdf_send'.tr(),
              onPressed: _isLoading ? null : () => _exportPdf(share: true),
              icon: _barIcon(Iconsax.export_1, _blue, AppColors.getSurface(context)),
            ),
            IconButton(
              tooltip: 'activity_log_pdf_save'.tr(),
              onPressed: _isLoading ? null : () => _exportPdf(share: false),
              icon: _barIcon(Iconsax.document_download, _red, _red.withValues(alpha: 0.1)),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Column(
              children: [
                _buildSearch(isDark),
                const SizedBox(height: 8),
                _chipRow(
                  _periodFilterKeys.map((f) {
                    final label = f.value == 'custom' && _customRange != null && _period == 'custom'
                        ? '${intl.DateFormat('MM/dd').format(_customRange!.start)} - ${intl.DateFormat('MM/dd').format(_customRange!.end)}'
                        : f.key.tr();
                    return (
                      label: label,
                      selected: _period == f.value,
                      onTap: () {
                        if (f.value == 'custom') {
                          _pickCustomRange();
                        } else {
                          setState(() => _period = f.value);
                          _load();
                        }
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                _chipRow(
                  _actionFilterKeys
                      .map((f) => (
                            label: f.key.tr(),
                            selected: _action == f.value,
                            onTap: () {
                              setState(() => _action = f.value);
                              _load();
                            },
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          if (!_isLoading && _error == null) _buildSummary(summary),
          Expanded(
            child: AdminUi.body(
              isLoading: _isLoading,
              error: _error,
              isEmpty: rows.isEmpty,
              emptyIcon: Iconsax.document_text,
              emptyText: 'activity_log_empty'.tr(),
              onRetry: _load,
              child: RefreshIndicator(
                onRefresh: () => _load(),
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    AppInsets.scrollableBottomClearance(context, extra: 24),
                  ),
                  itemCount: entries.length + (_currentPage < _lastPage ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == entries.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: OutlinedButton(
                          onPressed: _isLoadingMore ? null : () => _load(loadMore: true),
                          child: _isLoadingMore
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text('activity_log_show_more'.tr(), style: const TextStyle(fontFamily: 'Rabar')),
                        ),
                      );
                    }
                    final e = entries[i];
                    if (e is String) return _buildDayHeader(e);
                    return _buildRow(e as Map<String, dynamic>, i);
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barIcon(IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }

  Widget _buildSearch(bool isDark) {
    final border = BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0));
    return TextField(
      controller: _searchController,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _load(),
      onChanged: (_) => setState(() {}),
      style: AdminUi.title.copyWith(fontSize: 13.5, fontWeight: FontWeight.normal),
      decoration: InputDecoration(
        hintText: 'activity_log_search_hint'.tr(),
        hintStyle: AdminUi.subtitle,
        filled: true,
        fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        prefixIcon: IconButton(
          icon: const Icon(Iconsax.search_normal, size: 18, color: _blue),
          onPressed: _load,
        ),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close, size: 17),
                onPressed: () {
                  _searchController.clear();
                  _load();
                },
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: border),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: border),
      ),
    );
  }

  Widget _chipRow(List<({String label, bool selected, VoidCallback onTap})> chips) {
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: chips
              .map((c) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: GestureDetector(onTap: c.onTap, child: AdminUi.selectChip(c.label, c.selected)),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _buildSummary(Map<String, dynamic> summary) {
    final by = ((summary['by_action'] as Map?) ?? {});
    int n(String k) => (by[k] as num?)?.toInt() ?? 0;
    final total = (summary['total'] as num?)?.toInt() ?? 0;
    final staff = (summary['staff'] as num?)?.toInt() ?? 0;
    final reviewHidden = n('hid_review');
    final reviewRestored = n('restored_review');
    final reviewDeleted = n('deleted_review');
    final showReviewStrip = _action.endsWith('_review') ||
        (reviewHidden + reviewRestored + reviewDeleted) > 0;

    Widget stat(String label, int value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text('$value',
                    style: TextStyle(fontFamily: 'Rabar', fontSize: 16, fontWeight: FontWeight.w900, color: color)),
                const SizedBox(height: 1),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AdminUi.subtitle.copyWith(fontSize: 10.5)),
              ],
            ),
          ),
        );

    Widget reviewPill(String label, int value, Color color, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 12, color: color),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '$label: $value',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'Rabar', fontSize: 10.5, fontWeight: FontWeight.bold, color: color),
                  ),
                ),
              ],
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: AdminUi.cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Iconsax.calendar_1, size: 14, color: _slate),
                const SizedBox(width: 6),
                Expanded(child: Text(_rangeCaption(), style: AdminUi.subtitle.copyWith(fontSize: 11.5))),
                if (_currentPage < _lastPage && !_serverFiltering)
                  Text('activity_log_partial_loaded'.tr(), style: AdminUi.subtitle.copyWith(fontSize: 10.5, color: _amber)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                stat('activity_log_total'.tr(), total, _slate),
                const SizedBox(width: 6),
                stat('activity_log_staff'.tr(), staff, _blue),
                const SizedBox(width: 6),
                stat('activity_log_created_count'.tr(), n('created'), _green),
                const SizedBox(width: 6),
                stat('activity_log_updated_count'.tr(), n('updated'), _blue),
                const SizedBox(width: 6),
                stat('activity_log_deleted_count'.tr(), n('deleted'), _red),
              ],
            ),
            if (showReviewStrip) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  reviewPill('activity_filter_hid_review'.tr(), reviewHidden, _amber, Iconsax.eye_slash),
                  const SizedBox(width: 6),
                  reviewPill('activity_filter_restored_review'.tr(), reviewRestored, _green, Iconsax.eye),
                  const SizedBox(width: 6),
                  reviewPill('activity_filter_deleted_review'.tr(), reviewDeleted, _red, Iconsax.trash),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _rangeCaption() {
    final (from, to) = _range();
    if (from == null && to == null) return 'period_all_periods'.tr();
    String f(DateTime d) => intl.DateFormat('yyyy/MM/dd').format(d);
    if (from != null && to != null && from == to) return f(from);
    return '${from == null ? '...' : f(from)}  ←  ${to == null ? '...' : f(to)}';
  }

  Widget _buildDayHeader(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _slate.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(label,
                style: const TextStyle(fontFamily: 'Rabar', fontSize: 11.5, fontWeight: FontWeight.bold, color: _slate)),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(height: 1, color: AppColors.getBorder(context))),
        ],
      ),
    );
  }

  (Color, IconData, String) _actionStyle(String action) => switch (action) {
        'created' => (_green, Iconsax.add_circle, 'activity_action_created'.tr()),
        'updated' => (_blue, Iconsax.edit_2, 'activity_action_updated'.tr()),
        'deleted' => (_red, Iconsax.trash, 'activity_action_deleted'.tr()),
        'hid_review' => (_amber, Iconsax.eye_slash, 'activity_action_hid_review'.tr()),
        'restored_review' => (_green, Iconsax.eye, 'activity_action_restored_review'.tr()),
        'deleted_review' => (_red, Iconsax.trash, 'activity_action_deleted_review'.tr()),
        _ => (_slate, Iconsax.info_circle, action),
      };

  String _subjectName(dynamic type) {
    final base = (type ?? '').toString().split('\\').last;
    if (base.isEmpty) return '';
    final translatedKey = _translatedSubjectKeys[base];
    if (translatedKey != null) return translatedKey.tr();
    return _subjectNames[base] ?? base;
  }

  Widget _buildRow(Map<String, dynamic> log, int index) {
    final (color, icon, label) = _actionStyle((log['action'] ?? '').toString());
    final subject = _subjectName(log['subject_type']);

    return GestureDetector(
      onTap: () => _showDetails(log),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: AdminUi.cardDecoration,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          (log['subject_label'] ?? '—').toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AdminUi.title,
                        ),
                      ),
                      const SizedBox(width: 6),
                      AdminUi.chip(label, color, small: true),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(Iconsax.user, size: 12, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          (log['user_name'] ?? 'activity_log_system_actor'.tr()).toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AdminUi.subtitle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Iconsax.clock, size: 12, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 4),
                      Text(_clock(log['created_at']), style: AdminUi.subtitle),
                      if (subject.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        AdminUi.chip(subject, _slate, small: true),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ).animate().fadeIn(delay: (index.clamp(0, 12) * 25).ms),
    );
  }

  void _showDetails(Map<String, dynamic> log) {
    final (color, icon, label) = _actionStyle((log['action'] ?? '').toString());
    final created = DateTime.tryParse('${log['created_at']}')?.toLocal();
    final changes = log['changes'];
    final changed = changes is Map && changes['changed'] is List
        ? (changes['changed'] as List).map((e) => '$e').toList()
        : <String>[];
    final reason = changes is Map ? (changes['reason'] ?? '').toString() : '';

    Widget line(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 96, child: Text(k, style: AdminUi.subtitle)),
              Expanded(child: Text(v.isEmpty ? '—' : v, style: AdminUi.title.copyWith(fontSize: 13))),
            ],
          ),
        );

    showAppModalBottomSheet(
      context: context,
      builder: (ctx) => AppBottomSheetContainer(
        maxHeightRatio: 0.78,
        horizontalPadding: 18,
        topPadding: 14,
        extraBottomPadding: 20,
        backgroundColor: AppColors.getSurface(ctx),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    (log['subject_label'] ?? '—').toString(),
                    style: AdminUi.title.copyWith(fontSize: 15),
                  ),
                ),
                AdminUi.chip(label, color),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            line(
              'activity_log_staff'.tr(),
              (log['user_name'] ?? 'activity_log_system_actor'.tr()).toString(),
            ),
            line('activity_log_role'.tr(), _roleName(log['user_role'])),
            line(
              'period_date'.tr(),
              created == null
                  ? ''
                  : intl.DateFormat('yyyy/MM/dd').format(created),
            ),
            line(
              'period_time'.tr(),
              created == null
                  ? ''
                  : TimeFormatUtils.format12HourMinute(
                      created.hour,
                      created.minute,
                      localeCode: context.locale.languageCode,
                    ),
            ),
            line(
              'activity_log_subject_type'.tr(),
              _subjectName(log['subject_type']),
            ),
            line(
              'activity_log_subject_id'.tr(),
              (log['subject_id'] ?? '').toString(),
            ),
            line('IP', (log['ip_address'] ?? '').toString()),
            if (changed.isNotEmpty)
              line('activity_log_changed_fields'.tr(), changed.join('، ')),
            if (reason.isNotEmpty) line('activity_log_reason'.tr(), reason),
          ],
        ),
      ),
    );
  }

  String _roleName(dynamic role) => switch ((role ?? '').toString()) {
        'admin' => 'بەڕێوەبەر',
        'staff' => 'ستاف',
        'moderator' => 'مۆدێراتۆر',
        final r => r,
      };

  // ── Formatting ─────────────────────────────────────────────────────────

  String _clock(dynamic raw) {
    final d = DateTime.tryParse('$raw')?.toLocal();
    if (d == null) return '';
    return TimeFormatUtils.format12HourMinute(
      d.hour,
      d.minute,
      localeCode: context.locale.languageCode,
    );
  }

  String _dayLabel(dynamic raw) {
    final d = DateTime.tryParse('$raw')?.toLocal();
    if (d == null) return '—';
    final today = _day(DateTime.now());
    final diff = today.difference(_day(d)).inDays;
    final date = intl.DateFormat('yyyy/MM/dd').format(d);
    if (diff == 0) return '${'period_today'.tr()} • $date';
    if (diff == 1) return '${'period_yesterday'.tr()} • $date';
    return date;
  }
}
