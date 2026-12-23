import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../orders/widgets/visit_report_summary_card.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminVisitReportsScreen extends StatefulWidget {
  final Map<String, dynamic>? initialPayload;

  const AdminVisitReportsScreen({super.key, this.initialPayload});

  @override
  State<AdminVisitReportsScreen> createState() =>
      _AdminVisitReportsScreenState();
}

class _AdminVisitReportsScreenState extends State<AdminVisitReportsScreen> {
  static const _accent = Color(0xFF0D9488);

  final _searchCtrl = TextEditingController();
  String _statusFilter = 'all';
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _reports = [];

  @override
  void initState() {
    super.initState();
    final pre = widget.initialPayload;
    if (pre != null) {
      _summary = Map<String, dynamic>.from((pre['summary'] as Map?) ?? const {});
      _reports = (pre['data'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await ApiClient.get('/admin/visit-reports');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        setState(() {
          _summary = Map<String, dynamic>.from(
            (decoded['summary'] as Map?) ?? const {},
          );
          _reports = (decoded['data'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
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

  List<Map<String, dynamic>> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _reports.where((r) {
      if (_statusFilter != 'all' &&
          (r['execution_status'] ?? '').toString() != _statusFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final staff = (r['staff_name'] ?? '').toString().toLowerCase();
      final patient = (r['patient_name'] ?? '').toString().toLowerCase();
      final service = (r['service_performed'] ?? '').toString().toLowerCase();
      final notes = (r['nurse_notes'] ?? '').toString().toLowerCase();
      final orderNum = (r['order_number'] ?? '').toString().toLowerCase();
      return staff.contains(q) ||
          patient.contains(q) ||
          service.contains(q) ||
          notes.contains(q) ||
          orderNum.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'visit_report_title'.tr(),
        subtitle: 'visit_report_admin_sub'.tr(),
        icon: Iconsax.clipboard_tick,
        iconColor: _accent,
        iconBackgroundColor: _accent.withValues(alpha: 0.1),
        showBackButton: true,
        actions: [
          AdminPdfActions(
            enabled: !_loading,
            accentColor: _accent,
            buildPayload: () => _buildPdfPayload(rows),
          ),
        ],
      ),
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
                        onPressed: _load,
                        child: Text('admin_staff_schedule_retry'.tr()),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      _buildKpiRow(),
                      const SizedBox(height: 12),
                      _buildSearchField(),
                      const SizedBox(height: 10),
                      _buildFilterBar(),
                      const SizedBox(height: 12),
                      if (rows.isEmpty)
                        Container(
                          decoration: AdminUi.cardDecoration,
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Icon(
                                Iconsax.clipboard_close,
                                size: 34,
                                color: AppColors.getTextSubtitle(context),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'visit_report_empty'.tr(),
                                style: AdminUi.subtitle,
                              ),
                            ],
                          ),
                        )
                      else
                        ...rows.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: VisitReportSummaryCard(
                              report: r,
                              showStaffHeader: true,
                              showPatientName: true,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildKpiRow() {
    final total = '${_summary['total'] ?? _reports.length}';
    final success = '${_summary['success_count'] ?? 0}';
    final partial = '${_summary['partial_count'] ?? 0}';
    final notDone = '${_summary['not_completed_count'] ?? 0}';

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _kpi('admin_staff_schedule_att_all'.tr(), total, _accent, 'all'),
          const SizedBox(width: 8),
          _kpi(
            'visit_report_filter_success'.tr(),
            success,
            const Color(0xFF059669),
            'success',
          ),
          const SizedBox(width: 8),
          _kpi(
            'visit_report_filter_partial'.tr(),
            partial,
            const Color(0xFFD97706),
            'partial',
          ),
          const SizedBox(width: 8),
          _kpi(
            'visit_report_filter_not_completed'.tr(),
            notDone,
            const Color(0xFFEF4444),
            'not_completed',
          ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String val, Color color, String key) {
    final selected = _statusFilter == key;
    return GestureDetector(
      onTap: () => setState(() => _statusFilter = key),
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(10),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              val,
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 10.5,
                color: AppColors.getTextSubtitle(context),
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
              decoration: InputDecoration(
                hintText: 'visit_report_search_hint'.tr(),
                hintStyle: AdminUi.subtitle.copyWith(fontSize: 12),
                isDense: true,
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    final filters = [
      ('all', 'admin_staff_schedule_att_all'.tr(), _accent),
      ('success', 'visit_report_filter_success'.tr(), const Color(0xFF059669)),
      ('partial', 'visit_report_filter_partial'.tr(), const Color(0xFFD97706)),
      (
        'not_completed',
        'visit_report_filter_not_completed'.tr(),
        const Color(0xFFEF4444),
      ),
    ];

    return SingleChildScrollView(
      key: const Key('visit_report_filter_list'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((f) {
          final selected = _statusFilter == f.$1;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: GestureDetector(
              onTap: () => setState(() => _statusFilter = f.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: selected ? f.$3 : AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? f.$3 : AppColors.getBorder(context),
                  ),
                ),
                child: Text(
                  f.$2,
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

  AdminReportPayload _buildPdfPayload(List<Map<String, dynamic>> rows) {
    return AdminReportPayload(
      reportTitle: 'visit_report_title'.tr(),
      reportSubtitle: 'visit_report_admin_sub'.tr(),
      fileNamePrefix: 'VisitReports',
      accentColor: AdminReportPdfService.teal,
      localeCode: Localizations.localeOf(context).languageCode,
      kpis: [
        AdminPdfKpi(
          label: 'admin_staff_schedule_att_all'.tr(),
          value: '${rows.length}',
          color: AdminReportPdfService.teal,
        ),
        AdminPdfKpi(
          label: 'visit_report_filter_success'.tr(),
          value: '${_summary['success_count'] ?? 0}',
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'visit_report_filter_partial'.tr(),
          value: '${_summary['partial_count'] ?? 0}',
          color: AdminReportPdfService.amber,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'visit_report_title'.tr(),
          emptyMessage: 'visit_report_empty'.tr(),
          columns: [
            AdminPdfColumn(header: '#', flex: 0.7),
            AdminPdfColumn(header: 'visit_report_staff_col'.tr(), flex: 1.5),
            AdminPdfColumn(header: 'visit_report_patient_col'.tr(), flex: 1.5),
            AdminPdfColumn(header: 'visit_report_service_performed'.tr(), flex: 1.8),
            AdminPdfColumn(header: 'visit_report_execution_status'.tr(), flex: 1.4),
          ],
          rows: rows.map((r) {
            return [
              AdminPdfCell(AdminReportPdfService.clean(r['order_number'])),
              AdminPdfCell(AdminReportPdfService.clean(r['staff_name']), bold: true),
              AdminPdfCell(AdminReportPdfService.clean(r['patient_name'])),
              AdminPdfCell(AdminReportPdfService.clean(r['service_performed'])),
              AdminPdfCell(AdminReportPdfService.clean(r['execution_status_label'])),
            ];
          }).toList(),
        ),
      ],
    );
  }
}
