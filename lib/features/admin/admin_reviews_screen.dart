import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../core/utils/api_client.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

/// One merged feed of reviews left on a lab or nurse,
/// so a moderator does not have to check separate places.
class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  static const _typeFilterKeys = [
    (value: '', key: 'admin_reviews_type_all'),
    (value: 'nurse', key: 'admin_reviews_type_nurse'),
    (value: 'lab', key: 'admin_reviews_type_lab'),
    (value: 'doctor', key: 'admin_reviews_type_doctor'),
    (value: 'pharmacy', key: 'admin_reviews_type_pharmacy'),
  ];

  static const _statusFilterKeys = [
    (value: '', key: 'admin_reviews_status_all'),
    (value: 'visible', key: 'admin_reviews_status_visible'),
    (value: 'hidden', key: 'admin_reviews_status_hidden'),
  ];

  List<dynamic> _reviews = [];
  String _type = '';
  String _status = '';
  bool _lowRatingOnly = false;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final params = <String>[
      if (_type.isNotEmpty) 'type=$_type',
      if (_status.isNotEmpty) 'status=$_status',
      if (_lowRatingOnly) 'min_rating=2',
    ];
    final query = params.isEmpty ? '' : '?${params.join('&')}';

    try {
      final res = await ApiClient.get('/admin/reviews$query');
      if (!mounted) return;

      final List<dynamic> decoded = res.statusCode == 200 ? jsonDecode(res.body) : [];
      setState(() {
        _reviews = decoded.whereType<Map>().toList();
        _error = res.statusCode == 200 ? null : AdminUi.readError(res);
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _isLoading = false; });
    }
  }

  Future<void> _hide(dynamic review) async {
    final reasonCtrl = TextEditingController();

    try {
      await AdminUi.formSheet(
        context: context,
        title: 'admin_reviews_hide_title'.tr(),
        subtitle: 'admin_reviews_hide_sub'.tr(),
        submitLabel: 'admin_reviews_hide_btn'.tr(),
        builder: (setSheetState, setError) => [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0)),
            ),
            child: Text(
              (review['comment'] ?? '').toString().trim().isEmpty
                  ? 'admin_reviews_no_comment'.tr()
                  : review['comment'].toString(),
              style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 12.5,
                  height: 1.5,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white70
                      : const Color(0xFF0F172A)),
            ),
          ),
          const SizedBox(height: 14),
          AdminUi.label('admin_reviews_reason_label'.tr()),
          const SizedBox(height: 6),
          AdminUi.input(
            controller: reasonCtrl,
            hint: 'admin_reviews_reason_hint'.tr(),
            maxLines: 2,
          ),
        ],
        onSubmit: (setError) async {
          final res = await ApiClient.patch(
            '/admin/reviews/${review['type']}/${review['id']}/hide',
            body: {'reason': reasonCtrl.text.trim()},
          );

          if (res.statusCode == 200) {
            _load();
            return true;
          }

          setError(AdminUi.readError(res));
          return false;
        },
      );
    } finally {
      Future.delayed(const Duration(milliseconds: 350), reasonCtrl.dispose);
    }
  }

  Future<void> _restore(dynamic review) async {
    final res = await ApiClient.patch('/admin/reviews/${review['type']}/${review['id']}/restore');
    if (!mounted) return;

    if (res.statusCode == 200) {
      AdminUi.toast(context, 'admin_reviews_restored_toast'.tr());
      _load();
    } else {
      AdminUi.toast(context, AdminUi.readError(res), isError: true);
    }
  }

  Future<void> _delete(dynamic review) async {
    final ok = await AdminUi.confirm(
      context,
      title: 'admin_reviews_delete_title'.tr(),
      message: 'admin_reviews_delete_confirm'.tr(),
    );
    if (!ok) return;

    final res = await ApiClient.delete('/admin/reviews/${review['type']}/${review['id']}');
    if (!mounted) return;

    if (res.statusCode == 204 || res.statusCode == 200) {
      AdminUi.toast(context, 'admin_reviews_deleted_toast'.tr());
      _load();
    } else {
      AdminUi.toast(context, AdminUi.readError(res), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hiddenCount = _reviews.where((r) => r['is_hidden'] == true).length;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AdminAppBar(
        title: 'admin_reviews_title'.tr(),
        subtitle: 'admin_reviews_subtitle'.tr(args: ['${_reviews.length}', '$hiddenCount']),
        icon: Iconsax.star,
        iconColor: const Color(0xFFD97706),
        iconBackgroundColor: isDark
            ? const Color(0xFFD97706).withValues(alpha: 0.16)
            : const Color(0xFFFFFBEB),
        showBackButton: true,
        actions: [
          AdminPdfActions(
            enabled: !_isLoading,
            accentColor: const Color(0xFFD97706),
            buildPayload: _buildReviewsPdfPayload,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Column(
              children: [
                _filterRow(
                  _typeFilterKeys
                      .map((o) => (value: o.value, label: o.key.tr()))
                      .toList(),
                  _type,
                  (v) { setState(() => _type = v); _load(); },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _filterRow(
                        _statusFilterKeys
                            .map((o) => (value: o.value, label: o.key.tr()))
                            .toList(),
                        _status,
                        (v) { setState(() => _status = v); _load(); },
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        setState(() => _lowRatingOnly = !_lowRatingOnly);
                        _load();
                      },
                      child: AdminUi.selectChip('admin_reviews_low_rating'.tr(), _lowRatingOnly),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: AdminUi.body(
              isLoading: _isLoading,
              error: _error,
              isEmpty: _reviews.isEmpty,
              emptyIcon: Iconsax.star,
              emptyText: 'admin_reviews_empty'.tr(),
              onRetry: _load,
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _reviews.length,
                  itemBuilder: (context, i) => _buildCard(_reviews[i], i),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterRow(
    List<({String value, String label})> options,
    String selected,
    ValueChanged<String> onSelect,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options
            .map((o) => Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: GestureDetector(
                    onTap: () => onSelect(o.value),
                    child: AdminUi.selectChip(o.label, selected == o.value),
                  ),
                ))
            .toList(),
      ),
    );
  }

  /// Laravel serialises a `decimal:1` cast as a string and an `integer` cast
  /// as a number, so ratings arrive in both shapes.
  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('$value') ?? 0;
  }

  Widget _buildCard(dynamic review, int index) {
    final isHidden = review['is_hidden'] == true;
    final rating = _toDouble(review['rating']);
    final ratingColor = rating <= 2
        ? const Color(0xFFEF4444)
        : rating <= 3.5
            ? const Color(0xFFD97706)
            : const Color(0xFF10B981);

    return Opacity(
      opacity: isHidden ? 0.6 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: AdminUi.cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AdminUi.chip(review['type_label'] ?? '', const Color(0xFF2563EB), small: true),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    review['provider_name'] ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AdminUi.title,
                  ),
                ),
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_rounded, size: 16, color: ratingColor),
                    const SizedBox(width: 2),
                    Text(
                      rating.toStringAsFixed(1),
                      style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: ratingColor),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              (review['comment'] ?? '').toString().trim().isEmpty
                  ? 'admin_reviews_no_comment'.tr()
                  : review['comment'].toString(),
              style: AdminUi.title.copyWith(fontSize: 12.5, fontWeight: FontWeight.normal, height: 1.5),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Iconsax.user, size: 13, color: Color(0xFF94A3B8)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    review['patient_name'] ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AdminUi.subtitle,
                  ),
                ),
                if (isHidden) AdminUi.chip('admin_reviews_status_hidden'.tr(), const Color(0xFFEF4444), small: true),
              ],
            ),
            if (isHidden && (review['hidden_reason'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('admin_reviews_reason_prefix'.tr(args: ['${review['hidden_reason']}']),
                  style: const TextStyle(
                      fontFamily: 'Rabar', fontSize: 11, color: Color(0xFFB91C1C))),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: isHidden
                      ? AdminUi.smallButton(
                          label: 'admin_reviews_restore_btn'.tr(),
                          icon: Iconsax.eye,
                          color: const Color(0xFF10B981),
                          onTap: () => _restore(review),
                        )
                      : AdminUi.smallButton(
                          label: 'admin_reviews_hide_btn'.tr(),
                          icon: Iconsax.eye_slash,
                          color: const Color(0xFFD97706),
                          onTap: () => _hide(review),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AdminUi.smallButton(
                    label: 'admin_reviews_delete_btn'.tr(),
                    icon: Iconsax.trash,
                    color: const Color(0xFFEF4444),
                    onTap: () => _delete(review),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: (index * 40).ms);
  }

  AdminReportPayload _buildReviewsPdfPayload() {
    final visibleCnt = _reviews.where((r) => r['is_hidden'] != true).length;
    final hiddenCnt = _reviews.where((r) => r['is_hidden'] == true).length;
    final avgRating = _reviews.isEmpty
        ? 0.0
        : _reviews.fold<double>(0, (s, r) => s + _toDouble(r['rating'])) / _reviews.length;
    final lang = Localizations.localeOf(context).languageCode;

    return AdminReportPayload(
      reportTitle: 'admin_reviews_title'.tr(),
      reportSubtitle: 'admin_reviews_subtitle'.tr(args: ['${_reviews.length}', '$hiddenCnt']),
      fileNamePrefix: 'Reviews',
      accentColor: AdminReportPdfService.amber,
      badgeLabel: 'هەڵسەنگاندنەکان',
      localeCode: lang,
      kpis: [
        AdminPdfKpi(label: 'کۆی گشتی', value: '${_reviews.length}', color: AdminReportPdfService.amber),
        AdminPdfKpi(label: 'بینراو', value: '$visibleCnt', color: AdminReportPdfService.emerald),
        AdminPdfKpi(label: 'شاردراوە', value: '$hiddenCnt', color: AdminReportPdfService.red),
        AdminPdfKpi(label: 'تێکڕای ئەستێرە', value: '${avgRating.toStringAsFixed(1)} ★', color: AdminReportPdfService.blue),
      ],
      sections: [
        AdminPdfSection(
          title: 'لیستی هەڵسەنگاندن و کۆمێنتەکان',
          emptyMessage: 'هیچ هەڵسەنگاندنێک نەدۆزرایەوە',
          columns: const [
            AdminPdfColumn(header: 'جۆر', flex: 1.0),
            AdminPdfColumn(header: 'ناوەند / تاقیگە', flex: 1.6),
            AdminPdfColumn(header: 'نەخۆش', flex: 1.3),
            AdminPdfColumn(header: 'ئەستێرە', flex: 0.8),
            AdminPdfColumn(header: 'تێبینی', flex: 2.0),
            AdminPdfColumn(header: 'دۆخ', flex: 1.0),
          ],
          rows: _reviews.map((r) {
            final isHidden = r['is_hidden'] == true;
            final rating = _toDouble(r['rating']);
            return [
              AdminPdfCell(AdminReportPdfService.clean(r['type_label'])),
              AdminPdfCell(AdminReportPdfService.clean(r['provider_name']), bold: true),
              AdminPdfCell(AdminReportPdfService.clean(r['patient_name'])),
              AdminPdfCell('${rating.toStringAsFixed(1)} ★'),
              AdminPdfCell(AdminReportPdfService.clean(r['comment'])),
              AdminPdfCell(
                isHidden ? 'شاردراوە' : 'بینراو',
                bold: true,
                color: isHidden ? AdminReportPdfService.red : AdminReportPdfService.emerald,
              ),
            ];
          }).toList(),
        ),
      ],
    );
  }
}