import 'dart:convert';
import 'package:easy_localization/easy_localization.dart' hide TextDirection, DateFormat, NumberFormat;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/commission_helper.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/time_format_utils.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/commission_pdf_service.dart';

class AdminCommissionScreen extends StatefulWidget {
  const AdminCommissionScreen({super.key});

  @override
  State<AdminCommissionScreen> createState() => _AdminCommissionScreenState();
}

class _AdminCommissionScreenState extends State<AdminCommissionScreen> {
  static const _green = Color(0xFF10B981);

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isExporting = false;
  Map<String, dynamic> _summary = {};
  String? _error;

  String _periodMode = 'month'; // month | day | range
  late DateTime _period = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _selectedDay = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  late DateTimeRange _dateRange = DateTimeRange(
    start: DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)
        .subtract(const Duration(days: 6)),
    end: DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day),
  );

  int _totalOrders = 0;
  double _totalRevenue = 0;
  double _totalCommission = 0;
  double _totalProviderPayout = 0;
  bool _isCustomMonth = false;
  List<dynamic> _breakdown = [];
  List<Map<String, dynamic>> _providers = [];
  String _providerFilter = 'all';
  String _providerSearch = '';

  final _nursingRateCtrl = TextEditingController();
  final _labRateCtrl = TextEditingController();
  final _providerSearchCtrl = TextEditingController();

  bool get _isDark => ThemeProvider().isDarkMode;
  DateTime get _activeSettingsMonth => switch (_periodMode) {
        'day' => DateTime(_selectedDay.year, _selectedDay.month),
        'range' => DateTime(_dateRange.start.year, _dateRange.start.month),
        _ => _period,
      };
  String _isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
  String get _settingsQuery => 'year=${_activeSettingsMonth.year}&month=${_activeSettingsMonth.month}';
  String get _summaryQuery {
    if (_periodMode == 'day') {
      final d = _isoDay(_selectedDay);
      return '$_settingsQuery&from=$d&to=$d';
    }
    if (_periodMode == 'range') {
      return '$_settingsQuery&from=${_isoDay(_dateRange.start)}&to=${_isoDay(_dateRange.end)}';
    }
    return _settingsQuery;
  }

  String get _rateMonthLabel =>
      '${_activeSettingsMonth.month.toString().padLeft(2, '0')} / ${_activeSettingsMonth.year}';

  String get _periodLabel => switch (_periodMode) {
        'day' => DateFormat('yyyy/MM/dd').format(_selectedDay),
        'range' =>
          '${DateFormat('yyyy/MM/dd').format(_dateRange.start)} - ${DateFormat('yyyy/MM/dd').format(_dateRange.end)}',
        _ => DateFormatUtils.formatMonthYear(
            _period,
            localeCode: context.locale.languageCode,
          ),
      };

  String get _periodContextLabel => switch (_periodMode) {
        'day' => 'period_day_prefix'.tr(args: [_periodLabel]),
        'range' => 'period_range_prefix'.tr(args: [_periodLabel]),
        _ => 'period_month_prefix'.tr(args: [_periodLabel]),
      };

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _period.year == now.year && _period.month == now.month;
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDay.year == now.year &&
        _selectedDay.month == now.month &&
        _selectedDay.day == now.day;
  }

  bool get _isYesterday {
    final y = DateTime.now().subtract(const Duration(days: 1));
    return _selectedDay.year == y.year &&
        _selectedDay.month == y.month &&
        _selectedDay.day == y.day;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nursingRateCtrl.dispose();
    _labRateCtrl.dispose();
    _providerSearchCtrl.dispose();
    super.dispose();
  }

  double _num(dynamic v) => CommissionHelper.parseNum(v);

  String _fmtRate(dynamic v) => CommissionHelper.formatInputNumber(v);

  String _fmtPerOrder(dynamic v) =>
      'commission_per_order_short'.tr(args: [_formatIqd(_num(v))]);

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        ApiClient.get('/admin/commission/summary?$_summaryQuery'),
        ApiClient.get('/admin/commission/settings?$_settingsQuery'),
      ]);
      if (!mounted) return;

      if (results[0].statusCode == 200 && results[1].statusCode == 200) {
        final s = Map<String, dynamic>.from(jsonDecode(results[0].body)['data'] as Map);
        final r = jsonDecode(results[1].body)['data'];
        final nursingRate = _num(r['nursing_rate'] ?? 2000);
        final labRate = _num(r['lab_rate'] ?? 3000);
        final needsClientDayRangeAggregation =
            _periodMode != 'month' && s['from'] == null;
        final rawProviders = s['providers'];

        if (needsClientDayRangeAggregation || rawProviders is! List) {
          final fallback = await _loadSummaryAndProvidersFallback(
            nursingRate: nursingRate,
            labRate: labRate,
            includeTotals: needsClientDayRangeAggregation,
          );
          if (!mounted) return;

          final summaryMap = needsClientDayRangeAggregation
              ? {
                  ...s,
                  ...fallback,
                  'year': _activeSettingsMonth.year,
                  'month': _activeSettingsMonth.month,
                  'period_mode': _periodMode,
                  'from': _periodMode == 'day' ? _isoDay(_selectedDay) : _isoDay(_dateRange.start),
                  'to': _periodMode == 'day' ? _isoDay(_selectedDay) : _isoDay(_dateRange.end),
                }
              : {
                  ...s,
                  'providers': fallback['providers'],
                };

          setState(() {
            _summary = summaryMap;
            _totalOrders = (summaryMap['total_orders'] as num?)?.toInt() ?? 0;
            _totalRevenue = _num(summaryMap['total_revenue']);
            _totalCommission = _num(summaryMap['total_commission']);
            _totalProviderPayout = _num(summaryMap['total_provider_payout']);
            _breakdown = (summaryMap['breakdown'] as List?) ?? [];
            _providers = List<Map<String, dynamic>>.from(summaryMap['providers'] as List);
            _nursingRateCtrl.text = _fmtRate(nursingRate);
            _labRateCtrl.text = _fmtRate(labRate);
            _isCustomMonth = r['is_custom'] == true;
            _isLoading = false;
          });
        } else {
          final providersList = rawProviders.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          final summaryMap = {
            ...s,
            'providers': providersList,
          };

          setState(() {
            _summary = summaryMap;
            _totalOrders = (s['total_orders'] as num?)?.toInt() ?? 0;
            _totalRevenue = _num(s['total_revenue']);
            _totalCommission = _num(s['total_commission']);
            _totalProviderPayout = _num(s['total_provider_payout']);
            _breakdown = s['breakdown'] ?? [];
            _providers = providersList;
            _nursingRateCtrl.text = _fmtRate(nursingRate);
            _labRateCtrl.text = _fmtRate(labRate);
            _isCustomMonth = r['is_custom'] == true;
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          _error = 'کێشە لە بارکردنی داتای کۆمیشن ڕوویدا';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _isLoading = false; });
    }
  }

  bool _matchesSelectedPeriod(dynamic rawCreatedAt) {
    final parsed = DateTime.tryParse('${rawCreatedAt ?? ''}');
    if (parsed == null) return false;
    if (_periodMode == 'month') {
      final utc = parsed.toUtc();
      return utc.year == _period.year && utc.month == _period.month;
    }
    // Match backend's Asia/Baghdad calendar-day window for day / range filters.
    final baghdad = parsed.toUtc().add(const Duration(hours: 3));
    final day = DateTime(baghdad.year, baghdad.month, baghdad.day);
    if (_periodMode == 'day') {
      return day == _selectedDay;
    }
    final start = DateTime(_dateRange.start.year, _dateRange.start.month, _dateRange.start.day);
    final end = DateTime(_dateRange.end.year, _dateRange.end.month, _dateRange.end.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  /// Builds the per-nurse & per-lab list (and, when running against an older
  /// backend without `from`/`to`, the day/range summary & breakdown) client-side.
  Future<Map<String, dynamic>> _loadSummaryAndProvidersFallback({
    required double nursingRate,
    required double labRate,
    required bool includeTotals,
  }) async {
    try {
      final resList = await Future.wait([
        ApiClient.get('/admin/nurses'),
        ApiClient.get('/admin/labs'),
        ApiClient.get('/admin/orders'),
      ]);

      final providers = <String, Map<String, dynamic>>{};
      final labRecordToUserId = <int, dynamic>{};
      final nurseRecordToUserId = <int, dynamic>{};

      final buckets = <String, Map<String, dynamic>>{
        'nursing': {
          'service_type': 'nursing',
          'label': 'پەرستاری ماڵەوە',
          'rate': nursingRate,
          'total_orders': 0,
          'total_amount': 0.0,
          'total_commission': 0.0,
          'provider_net': 0.0,
        },
        'lab': {
          'service_type': 'lab',
          'label': 'تاقیگەکان',
          'rate': labRate,
          'total_orders': 0,
          'total_amount': 0.0,
          'total_commission': 0.0,
          'provider_net': 0.0,
        },
      };

      void seedList(dynamic decoded, String type, double rate) {
        final list = decoded is List ? decoded : (decoded is Map ? (decoded['data'] as List? ?? []) : []);
        for (final item in list) {
          if (item is! Map) continue;
          final id = item['id'];
          if (id == null) continue;
          if (type == 'lab' && item['lab'] is Map && item['lab']['id'] != null) {
            final recId = int.tryParse('${item['lab']['id']}');
            if (recId != null) labRecordToUserId[recId] = id;
          }
          if (type == 'nursing' && item['nurse'] is Map && item['nurse']['id'] != null) {
            final recId = int.tryParse('${item['nurse']['id']}');
            if (recId != null) nurseRecordToUserId[recId] = id;
          }
          final key = '${type}_$id';
          providers[key] = {
            'id': id,
            'name': (item['name'] ?? (type == 'lab' ? 'تاقیگە' : 'پەرستار')).toString(),
            'phone': (item['phone'] ?? '').toString(),
            'service_type': type,
            'status': (item['status'] ?? 'approved').toString(),
            'rate': rate,
            'total_orders': 0,
            'total_amount': 0.0,
            'total_commission': 0.0,
            'provider_net': 0.0,
            'orders': <Map<String, dynamic>>[],
          };
        }
      }

      if (resList[0].statusCode == 200) {
        seedList(jsonDecode(resList[0].body), 'nursing', nursingRate);
      }
      if (resList[1].statusCode == 200) {
        seedList(jsonDecode(resList[1].body), 'lab', labRate);
      }

      if (resList[2].statusCode == 200) {
        final ordersBody = jsonDecode(resList[2].body);
        final orders = (ordersBody['orders'] as List?) ?? (ordersBody['data'] as List?) ?? [];

        for (final raw in orders) {
          if (raw is! Map) continue;
          final status = (raw['status'] ?? '').toString().toLowerCase().trim();
          if (status != 'completed') continue;

          if (!_matchesSelectedPeriod(raw['created_at'])) {
            continue;
          }

          final st = (raw['service_type'] ?? '').toString().toLowerCase();
          String? cat;
          if (st.contains('lab') || st.contains('تاقیگە')) {
            cat = 'lab';
          } else if (st.contains('nurs') || st.contains('پەرستار')) {
            cat = 'nursing';
          }
          if (cat == null) continue;

          final total = _num(raw['total_price']).clamp(0.0, double.infinity);
          final storedRate = _num(raw['commission_rate']);
          final storedComm = _num(raw['commission_amount']);
          final commType = (raw['commission_type'] ?? 'fixed').toString();
          final rate = cat == 'nursing' ? nursingRate : labRate;
          final comm = CommissionHelper.calculateOrderCommission(
            totalPrice: total,
            storedAmount: storedComm,
            rateOrFee: storedRate,
            fallbackCategoryFee: rate,
            commissionType: commType,
          );
          final net = CommissionHelper.calculateProviderNet(
            totalPrice: total,
            commissionAmount: comm,
          );

          final bucket = buckets[cat]!;
          bucket['total_orders'] = (bucket['total_orders'] as int) + 1;
          bucket['total_amount'] = (bucket['total_amount'] as double) + total;
          bucket['total_commission'] = (bucket['total_commission'] as double) + comm;
          bucket['provider_net'] = (bucket['provider_net'] as double) + net;

          final providerUser = cat == 'nursing' ? raw['assigned_nurse'] : raw['assigned_lab'];
          dynamic providerId = cat == 'nursing' ? raw['assigned_nurse_id'] : raw['assigned_lab_id'];

          if (cat == 'lab' && providerId == null) {
            var items = raw['items'];
            if (items is String) {
              try {
                items = jsonDecode(items);
              } catch (_) {}
            }
            if (items is List && items.isNotEmpty && items.first is Map) {
              var extra = items.first['extra_data'];
              if (extra is String) {
                try {
                  extra = jsonDecode(extra);
                } catch (_) {}
              }
              if (extra is Map && extra['lab_id'] != null) {
                final recId = int.tryParse('${extra['lab_id']}');
                if (recId != null) {
                  providerId = labRecordToUserId[recId] ?? recId;
                }
              }
            }
          } else if (cat == 'nursing' && providerId != null) {
            final rawInt = int.tryParse('$providerId');
            if (rawInt != null && !providers.containsKey('nursing_$rawInt') && nurseRecordToUserId.containsKey(rawInt)) {
              providerId = nurseRecordToUserId[rawInt];
            }
          }

          String key;
          if (providerId != null) {
            key = '${cat}_$providerId';
            if (!providers.containsKey(key)) {
              final pMap = providerUser is Map ? providerUser : const {};
              providers[key] = {
                'id': providerId,
                'name': (pMap['name'] ?? (cat == 'lab' ? 'تاقیگە' : 'پەرستار')).toString(),
                'phone': (pMap['phone'] ?? '').toString(),
                'service_type': cat,
                'status': (pMap['status'] ?? 'approved').toString(),
                'rate': rate,
                'total_orders': 0,
                'total_amount': 0.0,
                'total_commission': 0.0,
                'provider_net': 0.0,
                'orders': <Map<String, dynamic>>[],
              };
            }
          } else {
            key = 'unassigned_$cat';
            providers.putIfAbsent(key, () => {
                  'id': null,
                  'name': cat == 'lab' ? 'تاقیگەی دیارینەکراو' : 'پەرستاری دیارینەکراو',
                  'phone': '',
                  'service_type': cat,
                  'status': 'unassigned',
                  'rate': rate,
                  'total_orders': 0,
                  'total_amount': 0.0,
                  'total_commission': 0.0,
                  'provider_net': 0.0,
                  'orders': <Map<String, dynamic>>[],
                });
          }

          final target = providers[key]!;
          target['total_orders'] = (target['total_orders'] as int) + 1;
          target['total_amount'] = (target['total_amount'] as double) + total;
          target['total_commission'] = (target['total_commission'] as double) + comm;
          target['provider_net'] = (target['provider_net'] as double) + net;

          final patient = raw['patient'] is Map ? raw['patient'] as Map : const {};
          var pDetails = raw['patient_details'];
          if (pDetails is String) {
            try {
              pDetails = jsonDecode(pDetails);
            } catch (_) {}
          }
          final pName = (patient['name'] ?? (pDetails is Map ? pDetails['name'] : null) ?? 'نەخۆش').toString();
          (target['orders'] as List<Map<String, dynamic>>).add({
            'id': raw['id'],
            'patient_name': pName,
            'total_price': total,
            'commission_rate': storedRate > 0 ? storedRate : rate,
            'commission_type': commType,
            'commission_amount': comm,
            'provider_net': net,
            'created_at': raw['created_at'],
          });
        }
      }

      final result = providers.values.toList()
        ..sort((a, b) {
          final amtCmp = (b['total_amount'] as double).compareTo(a['total_amount'] as double);
          if (amtCmp != 0) return amtCmp;
          final ordCmp = (b['total_orders'] as int).compareTo(a['total_orders'] as int);
          if (ordCmp != 0) return ordCmp;
          return (a['name'] as String).compareTo(b['name'] as String);
        });

      final totalRev = (buckets['nursing']!['total_amount'] as double) + (buckets['lab']!['total_amount'] as double);
      final totalComm = (buckets['nursing']!['total_commission'] as double) + (buckets['lab']!['total_commission'] as double);
      final totalOrders = (buckets['nursing']!['total_orders'] as int) + (buckets['lab']!['total_orders'] as int);

      return {
        'providers': result,
        if (includeTotals) ...{
          'total_orders': totalOrders,
          'total_revenue': totalRev,
          'total_commission': totalComm,
          'total_provider_payout': totalRev - totalComm,
          'breakdown': [buckets['nursing'], buckets['lab']],
        },
      };
    } catch (_) {
      return {'providers': <Map<String, dynamic>>[]};
    }
  }

  Future<void> _saveSettings() async {
    final nursing = double.tryParse(_nursingRateCtrl.text.trim());
    final lab = double.tryParse(_labRateCtrl.text.trim());
    if (nursing == null ||
        lab == null ||
        nursing < 0 ||
        nursing > 10000000 ||
        lab < 0 ||
        lab > 10000000) {
      AdminUi.toast(context, 'commission_invalid_amount'.tr(), isError: true);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      final res = await ApiClient.post('/admin/commission/settings', body: {
        'year': _activeSettingsMonth.year,
        'month': _activeSettingsMonth.month,
        'nursing_rate': nursing,
        'lab_rate': lab,
      });
      if (!mounted) return;
      if (res.statusCode == 200) {
        final count = jsonDecode(res.body)['data']?['recalculated_orders'] ?? 0;
        AdminUi.toast(
          context,
          'commission_saved_recalc'.tr(args: [_rateMonthLabel, '$count']),
        );
        await _load();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveProviderRate({
    required Map<String, dynamic> provider,
    required double rate,
  }) async {
    final id = provider['id'];
    if (id == null) return;
    final res = await ApiClient.post(
      '/admin/commission/providers/$id/rate',
      body: {
        'service_type': provider['service_type'] ?? 'nursing',
        'rate': rate,
        'year': _activeSettingsMonth.year,
        'month': _activeSettingsMonth.month,
      },
    );
    if (!mounted) return;
    if (res.statusCode == 200) {
      final count = jsonDecode(res.body)['data']?['recalculated_orders'] ?? 0;
      AdminUi.toast(
        context,
        'commission_provider_saved'.tr(
          args: ['${provider['name']}', _formatIqd(rate), '$count'],
        ),
      );
      await _load();
    } else {
      throw Exception(AdminUi.readError(res));
    }
  }

  Future<void> _deleteProviderRate(Map<String, dynamic> provider) async {
    final id = provider['id'];
    if (id == null) return;
    final type = (provider['service_type'] ?? 'nursing').toString();
    try {
      final res = await ApiClient.delete(
        '/admin/commission/providers/$id/rate?service_type=$type&year=${_activeSettingsMonth.year}&month=${_activeSettingsMonth.month}',
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        final count = jsonDecode(res.body)['data']?['recalculated_orders'] ?? 0;
        AdminUi.toast(
          context,
          'commission_provider_removed'.tr(
            args: ['${provider['name']}', '$count'],
          ),
        );
        await _load();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _confirmAndDeleteProviderRate(Map<String, dynamic> provider) async {
    final fallbackFee = _formatIqd(_num(provider['category_rate'] ??
        (provider['service_type'] == 'lab' ? _labRateCtrl.text : _nursingRateCtrl.text)));
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'commission_remove_dialog_title'.tr(),
          style: const TextStyle(fontFamily: 'Rabar', fontWeight: FontWeight.bold),
        ),
        content: Text(
          'commission_remove_dialog_body'.tr(args: ['${provider['name']}', fallbackFee]),
          style: const TextStyle(fontFamily: 'Rabar', fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('پاشگەزبوونەوە', style: TextStyle(fontFamily: 'Rabar')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('بەڵێ، لایببە', style: TextStyle(fontFamily: 'Rabar', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _deleteProviderRate(provider);
    }
  }

  Future<void> _openProviderRateSheet({Map<String, dynamic>? initialProvider}) async {
    final selectableProviders = _providers.where((p) => p['id'] != null).toList();
    if (selectableProviders.isEmpty) {
      AdminUi.toast(context, 'هیچ پەرستار یان تاقیگەیەک بەردەست نییە', isError: true);
      return;
    }

    Map<String, dynamic>? selected = initialProvider ?? selectableProviders.first;
    final rateCtrl = TextEditingController(
      text: selected['rate'] != null ? _fmtRate(selected['rate']) : '',
    );
    final searchCtrl = TextEditingController();
    String typeFilter = 'all'; // all | nursing | lab
    bool saving = false;
    String? errText;

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isEditingExisting = initialProvider != null;
          final filteredList = selectableProviders.where((p) {
            if (typeFilter != 'all' && p['service_type'] != typeFilter) return false;
            final q = searchCtrl.text.trim().toLowerCase();
            if (q.isNotEmpty) {
              final name = (p['name'] ?? '').toString().toLowerCase();
              final phone = (p['phone'] ?? '').toString().toLowerCase();
              if (!name.contains(q) && !phone.contains(q)) return false;
            }
            return true;
          }).toList();

          final typedFee = double.tryParse(rateCtrl.text.trim()) ?? 0.0;
          final validPreviewFee = typedFee < 0 ? 0.0 : typedFee;
          final sampleComm1 = validPreviewFee;
          final sampleComm3 = validPreviewFee * 3;

          final isLab = selected?['service_type'] == 'lab';
          final accentColor = isLab ? const Color(0xFF8B5CF6) : const Color(0xFFEC4899);

          Widget typeChip(String id, String label) {
            final active = typeFilter == id;
            return GestureDetector(
              onTap: () => setSheetState(() => typeFilter = id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: active ? _green : AppColors.getBackground(ctx),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: active ? _green : AppColors.getBorder(ctx)),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: active ? Colors.white : AdminUi.subtitle.color,
                  ),
                ),
              ),
            );
          }

          return Container(
            constraints: BoxConstraints(
              maxHeight: AppInsets.sheetMaxHeight(ctx, ratio: 0.9),
            ),
            decoration: BoxDecoration(
              color: AppColors.getSurface(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              18,
              12,
              18,
              AppInsets.bottomBarClearance(ctx, extra: 18),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.getBorder(ctx),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: _green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Iconsax.wallet_money, color: _green, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isEditingExisting
                                  ? 'commission_sheet_edit_title'.tr()
                                  : 'commission_sheet_add_title'.tr(),
                              style: AdminUi.title.copyWith(fontSize: 15),
                            ),
                            Text(
                              'بۆ مانگی $_rateMonthLabel و مانگەکانی داهاتوو',
                              style: AdminUi.subtitle.copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (!isEditingExisting) ...[
                    Row(
                      children: [
                        typeChip('all', 'هەمووی'),
                        const SizedBox(width: 6),
                        typeChip('nursing', 'پەرستار'),
                        const SizedBox(width: 6),
                        typeChip('lab', 'تاقیگە'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: searchCtrl,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: 'گەڕان بە ناوی پەرستار یان تاقیگە...',
                        hintStyle: AdminUi.subtitle.copyWith(fontSize: 11.5),
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.getBackground(ctx),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.getBorder(ctx)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.getBorder(ctx)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 170),
                      decoration: BoxDecoration(
                        color: AppColors.getBackground(ctx),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.getBorder(ctx)),
                      ),
                      child: filteredList.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: Text('هیچ کەسێک نەدۆزرایەوە', style: AdminUi.subtitle),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: filteredList.length,
                              separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.getBorder(ctx)),
                              itemBuilder: (_, idx) {
                                final item = filteredList[idx];
                                final isSelected = selected != null &&
                                    selected!['id'] == item['id'] &&
                                    selected!['service_type'] == item['service_type'];
                                final itemIsLab = item['service_type'] == 'lab';
                                final itemCustom = item['has_custom_rate'] == true;
                                return ListTile(
                                  dense: true,
                                  selected: isSelected,
                                  selectedTileColor: _green.withValues(alpha: 0.1),
                                  leading: Icon(
                                    itemIsLab ? Iconsax.microscope : Iconsax.health,
                                    size: 18,
                                    color: itemIsLab ? const Color(0xFF8B5CF6) : const Color(0xFFEC4899),
                                  ),
                                  title: Text(
                                    item['name']?.toString() ?? '',
                                    style: AdminUi.title.copyWith(fontSize: 12.5),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    '${itemIsLab ? 'تاقیگە' : 'پەرستار'}${itemCustom ? ' • ${'commission_custom_badge'.tr(args: [_formatIqd(_num(item['rate']))])}' : ''}',
                                    style: AdminUi.subtitle.copyWith(fontSize: 10.5),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _formatIqd(_num(item['rate'])),
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: itemCustom ? _green : AdminUi.subtitle.color,
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(width: 6),
                                        const Icon(Iconsax.tick_circle, color: _green, size: 17),
                                      ],
                                    ],
                                  ),
                                  onTap: () {
                                    setSheetState(() {
                                      selected = item;
                                      rateCtrl.text = _fmtRate(item['rate']);
                                      errText = null;
                                    });
                                  },
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (selected != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isLab ? Iconsax.microscope : Iconsax.health,
                            color: accentColor,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selected!['name']?.toString() ?? '',
                                  style: AdminUi.title.copyWith(fontSize: 13.5),
                                ),
                                Text(
                                  '${isLab ? 'تاقیگە' : 'پەرستاری ماڵەوە'} • ${'commission_default_badge'.tr(args: [_fmtPerOrder(selected!['category_rate'] ?? selected!['rate'])])}',
                                  style: AdminUi.subtitle.copyWith(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  Text('commission_sheet_input_label'.tr(), style: AdminUi.title.copyWith(fontSize: 13)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: rateCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,8}(\.\d{0,2})?'))],
                    textAlign: TextAlign.center,
                    onChanged: (_) => setSheetState(() => errText = null),
                    style: AdminUi.title.copyWith(fontSize: 20, color: _green),
                    decoration: InputDecoration(
                      suffixText: 'currency_iqd'.tr(),
                      suffixStyle: AdminUi.title.copyWith(color: _green),
                      filled: true,
                      fillColor: AppColors.getBackground(ctx),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: AppColors.getBorder(ctx)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _green, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [1000, 2000, 3000, 5000, 7500, 10000, 15000].map((v) {
                      final active = typedFee == v.toDouble();
                      return GestureDetector(
                        onTap: () => setSheetState(() {
                          rateCtrl.text = '$v';
                          errText = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: active ? _green : AppColors.getBackground(ctx),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: active ? _green : AppColors.getBorder(ctx)),
                          ),
                          child: Text(
                            _formatIqd(v.toDouble()),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: active ? Colors.white : AdminUi.title.color,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'commission_sheet_preview_orders'.tr(
                        args: [_formatIqd(sampleComm1), _formatIqd(sampleComm3)],
                      ),
                      style: AdminUi.subtitle.copyWith(fontSize: 11, color: _green, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  if (errText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errText!,
                      style: const TextStyle(fontFamily: 'Rabar', fontSize: 12, color: Color(0xFFEF4444)),
                      textAlign: TextAlign.center,
                    ),
                  ],

                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: saving || selected == null
                        ? null
                        : () async {
                            final parsed = double.tryParse(rateCtrl.text.trim());
                            if (parsed == null || parsed < 0 || parsed > 10000000) {
                              setSheetState(() => errText = 'commission_sheet_invalid_single'.tr());
                              return;
                            }
                            setSheetState(() {
                              saving = true;
                              errText = null;
                            });
                            try {
                              await _saveProviderRate(provider: selected!, rate: parsed);
                              if (ctx.mounted) Navigator.pop(ctx);
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(() {
                                  saving = false;
                                  errText = e.toString().replaceFirst('Exception: ', '');
                                });
                              }
                            }
                          },
                    icon: saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Iconsax.tick_circle, size: 18),
                    label: Text(
                      'commission_sheet_save_btn'.tr(),
                      style: const TextStyle(fontFamily: 'Rabar', fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  if (selected != null && selected!['has_custom_rate'] == true) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              final target = selected!;
                              Navigator.pop(ctx);
                              await _confirmAndDeleteProviderRate(target);
                            },
                      icon: const Icon(Iconsax.trash, size: 17),
                      label: Text(
                        'commission_sheet_remove_btn'.tr(),
                        style: const TextStyle(fontFamily: 'Rabar', fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFEF4444)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportPdf({required bool share}) async {
    if (_summary.isEmpty || _isExporting) return;
    setState(() => _isExporting = true);
    try {
      if (share) {
        await CommissionPdfService.share(_summary);
      } else {
        await CommissionPdfService.preview(_summary);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, 'کێشە لە دروستکردنی PDF: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Widget _buildPdfCard() {
    Widget action(String label, IconData icon, Color color, VoidCallback onTap) => Expanded(
          child: Material(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _isExporting ? null : onTap,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label,
                          style: TextStyle(fontFamily: 'Rabar', fontSize: 14, height: 1.5, color: color)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Container(
      decoration: AdminUi.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Iconsax.document_download, color: Color(0xFFEF4444), size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text('ڕاپۆرتی PDF ی $_periodContextLabel', style: AdminUi.title)),
              if (_isExporting)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              action('پاشەکەوت / هاوبەشکردن', Iconsax.document_download, const Color(0xFFEF4444),
                  () => _exportPdf(share: true)),
              const SizedBox(width: 10),
              action('پیشاندان / چاپ', Iconsax.printer, const Color(0xFF6366F1), () => _exportPdf(share: false)),
            ],
          ),
        ],
      ),
    );
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_period.year, _period.month + delta);
    final now = DateTime.now();
    if (next.isAfter(DateTime(now.year, now.month))) return;
    setState(() => _period = next);
    _load();
  }

  void _shiftDay(int delta) {
    final next = _selectedDay.add(Duration(days: delta));
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    if (next.isAfter(today)) return;
    setState(() => _selectedDay = next);
    _load();
  }

  Future<void> _pickSingleDay() async {
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay.isAfter(today) ? today : _selectedDay,
      firstDate: DateTime(2024),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _periodMode = 'day';
      _selectedDay = DateTime(picked.year, picked.month, picked.day);
    });
    _load();
  }

  Future<void> _pickDateRange() async {
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: today,
      initialDateRange: _dateRange,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _periodMode = 'range';
      _dateRange = picked;
    });
    _load();
  }

  String _formatIqd(double val) => '${NumberFormat('#,##0').format(val.round())} د.ع';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'commission_system_title'.tr(),
        subtitle: 'commission_system_subtitle'.tr(),
        icon: Iconsax.wallet_money,
        iconColor: _green,
        iconBackgroundColor: _green.withValues(alpha: 0.1),
        showBackButton: true,
        actions: [
          IconButton(
            tooltip: 'PDF',
            onPressed: _isLoading || _isExporting ? null : () => _exportPdf(share: true),
            icon: const Icon(Iconsax.document_download, color: Color(0xFFEF4444)),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildPeriodSelector(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildError()
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            AppInsets.scrollableBottomClearance(context, extra: 24),
                          ),
                          children: [
                            _buildOverview(),
                            const SizedBox(height: 16),
                            _buildRatesCard(),
                            const SizedBox(height: 20),
                            _buildBreakdown(),
                            const SizedBox(height: 16),
                            _buildProvidersSection(),
                            const SizedBox(height: 16),
                            _buildPdfCard(),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    Widget modeTab(String mode, String label, IconData icon) {
      final selected = _periodMode == mode;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (mode == 'range' && _periodMode != 'range') {
              _pickDateRange();
              return;
            }
            if (_periodMode == mode) {
              if (mode == 'day') _pickSingleDay();
              return;
            }
            setState(() => _periodMode = mode);
            _load();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? _green : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: selected ? Colors.white : AdminUi.subtitle.color),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: selected ? Colors.white : AdminUi.subtitle.color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget quickDayChip(String label, bool active, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? _green.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? _green : AppColors.getBorder(context),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: active ? _green : AdminUi.subtitle.color,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Container(
        decoration: AdminUi.cardDecoration,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  modeTab('month', 'period_monthly'.tr(), Iconsax.calendar_1),
                  modeTab('day', 'period_daily'.tr(), Iconsax.sun_1),
                  modeTab('range', 'period_date'.tr(), Iconsax.calendar_edit),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (_periodMode == 'month')
              Row(
                children: [
                  IconButton(
                    onPressed: _isLoading ? null : () => _shiftMonth(-1),
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: 'period_prev_month'.tr(),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(_periodLabel, style: AdminUi.title),
                        Text(
                          _isCurrentMonth
                              ? 'period_current_month'.tr()
                              : 'period_last_month'.tr(),
                          style: AdminUi.subtitle.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _isLoading || _isCurrentMonth ? null : () => _shiftMonth(1),
                    icon: const Icon(Icons.chevron_left_rounded),
                    tooltip: 'period_next_month'.tr(),
                  ),
                ],
              )
            else if (_periodMode == 'day') ...[
              Row(
                children: [
                  IconButton(
                    onPressed: _isLoading ? null : () => _shiftDay(-1),
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: 'period_prev_day'.tr(),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: _isLoading ? null : _pickSingleDay,
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(_periodLabel, style: AdminUi.title),
                              const SizedBox(width: 6),
                              const Icon(Iconsax.calendar_search, size: 15, color: _green),
                            ],
                          ),
                          Text(
                            _isToday
                                ? 'period_today_tap_change_day'.tr()
                                : (_isYesterday
                                    ? 'period_yesterday_tap_change_day'.tr()
                                    : 'period_tap_change_day'.tr()),
                            style: AdminUi.subtitle.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isLoading || _isToday ? null : () => _shiftDay(1),
                    icon: const Icon(Icons.chevron_left_rounded),
                    tooltip: 'period_next_day'.tr(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  quickDayChip('period_today'.tr(), _isToday, () {
                    final now = DateTime.now();
                    setState(() => _selectedDay = DateTime(now.year, now.month, now.day));
                    _load();
                  }),
                  const SizedBox(width: 8),
                  quickDayChip('period_yesterday'.tr(), _isYesterday, () {
                    final y = DateTime.now().subtract(const Duration(days: 1));
                    setState(() => _selectedDay = DateTime(y.year, y.month, y.day));
                    _load();
                  }),
                  const SizedBox(width: 8),
                  quickDayChip('period_pick_day'.tr(), !_isToday && !_isYesterday, _pickSingleDay),
                ],
              ),
            ] else
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _isLoading ? null : _pickDateRange,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Iconsax.calendar_edit, size: 18, color: _green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_periodLabel, style: AdminUi.title),
                            Text(
                              'period_pick_date_range'.tr(),
                              style: AdminUi.subtitle.copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'period_change'.tr(),
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _green,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Iconsax.warning_2, color: Color(0xFFEF4444), size: 36),
            const SizedBox(height: 10),
            Text(_error!, style: AdminUi.subtitle, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('دووبارە هەوڵبدەرەوە', style: TextStyle(fontFamily: 'Rabar'))),
          ],
        ),
      ),
    );
  }

  Widget _buildOverview() {
    final avgPerOrder = _totalOrders > 0 ? (_totalCommission / _totalOrders) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMetricCard(
          title: 'کۆی گشتی داهاتی داواکارییەکان',
          amount: _formatIqd(_totalRevenue),
          caption: 'commission_completed_orders'.tr(args: ['$_totalOrders']),
          color: const Color(0xFF6366F1),
          icon: Iconsax.moneys,
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildMetricCard(
                  title: 'قازانجی ئەپ (کۆمیشن)',
                  amount: _formatIqd(_totalCommission),
                  caption: 'commission_avg_per_order'.tr(args: [_formatIqd(avgPerOrder)]),
                  color: _green,
                  icon: Iconsax.wallet_check,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  title: 'پشکی پێشکەشکاران',
                  amount: _formatIqd(_totalProviderPayout),
                  caption: 'commission_completed_orders'.tr(args: ['$_totalOrders']),
                  color: const Color(0xFF3B82F6),
                  icon: Iconsax.card_receive,
                ),
              ),
            ],
          ),
        ),
      ],
    ).animate().fadeIn(duration: 250.ms);
  }

  Widget _buildRatesCard() {
    final customProviders =
        _providers.where((p) => p['id'] != null && p['has_custom_rate'] == true).toList();

    return Container(
      decoration: AdminUi.cardDecoration,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: _green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Iconsax.setting_4, color: _green, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('commission_fixed_settings_title'.tr(), style: AdminUi.title),
                    const SizedBox(height: 2),
                    Text(
                      _isCustomMonth
                          ? 'commission_fixed_custom_month'.tr(args: [_rateMonthLabel])
                          : 'commission_fixed_default_month'.tr(args: [_rateMonthLabel]),
                      style: AdminUi.subtitle.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _buildRateRow('پەرستاری ماڵەوە', Iconsax.health, _nursingRateCtrl),
          const SizedBox(height: 12),
          _buildRateRow('تاقیگەکان', Iconsax.microscope, _labRateCtrl),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Iconsax.info_circle, size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'commission_fixed_info'.tr(),
                    style: AdminUi.subtitle.copyWith(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Material(
            color: _isSaving ? _green.withValues(alpha: 0.6) : _green,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _isSaving ? null : _saveSettings,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _isSaving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Iconsax.tick_circle, size: 20, color: Colors.white),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'commission_save_amounts'.tr(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontFamily: 'Rabar', fontSize: 15, height: 1.5, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'commission_custom_providers_title'.tr(),
                      style: AdminUi.title.copyWith(fontSize: 13),
                    ),
                    Text(
                      'commission_custom_providers_sub'.tr(args: ['${customProviders.length}']),
                      style: AdminUi.subtitle.copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _providers.where((p) => p['id'] != null).isEmpty
                    ? null
                    : () => _openProviderRateSheet(),
                icon: const Icon(Iconsax.add_circle, size: 16),
                label: const Text(
                  'زیادکردن',
                  style: TextStyle(fontFamily: 'Rabar', fontSize: 12, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green.withValues(alpha: 0.14),
                  foregroundColor: _green,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (customProviders.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.getBackground(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Text(
                'commission_custom_providers_empty'.tr(),
                style: AdminUi.subtitle.copyWith(fontSize: 11),
              ),
            )
          else
            ...customProviders.map((p) {
              final isLab = p['service_type'] == 'lab';
              final color = isLab ? const Color(0xFF8B5CF6) : const Color(0xFFEC4899);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.getBackground(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _green.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(isLab ? Iconsax.microscope : Iconsax.health, color: color, size: 16),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p['name']?.toString() ?? '',
                            style: AdminUi.title.copyWith(fontSize: 12.5),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${isLab ? 'تاقیگە' : 'پەرستار'} • ${'commission_default_badge'.tr(args: [_fmtPerOrder(p['category_rate'] ?? 0)])}',
                            style: AdminUi.subtitle.copyWith(fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: _green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        _fmtPerOrder(p['rate']),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _green,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'دەسکاریکردن',
                      onPressed: () => _openProviderRateSheet(initialProvider: p),
                      icon: const Icon(Iconsax.edit_2, size: 17, color: Color(0xFF2563EB)),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: 'لادان',
                      onPressed: () => _confirmAndDeleteProviderRate(p),
                      icon: const Icon(Iconsax.trash, size: 17, color: Color(0xFFEF4444)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms);
  }

  Widget _buildBreakdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('پوختەی کۆمیشن بەپێی بەشەکان', style: AdminUi.title),
        const SizedBox(height: 10),
        ..._breakdown.map((b) {
          final isLab = b['service_type'] == 'lab';
          final color = isLab ? const Color(0xFF8B5CF6) : const Color(0xFFEC4899);
          final total = _num(b['total_amount']);
          final comm = _num(b['total_commission']);
          final net = _num(b['provider_net']);
          final orders = (b['total_orders'] as num?)?.toInt() ?? 0;

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: AdminUi.cardDecoration,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                      child: Icon(isLab ? Iconsax.microscope : Iconsax.health, color: color, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b['label']?.toString() ?? '', style: AdminUi.title),
                          Text('$orders داواکاری', style: AdminUi.subtitle.copyWith(fontSize: 11)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: _green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                      child: Text(_fmtPerOrder(b['rate']),
                          style: const TextStyle(fontFamily: 'Rabar', fontSize: 11.5, fontWeight: FontWeight.bold, color: _green)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _breakdownCell('کۆی داهات', total, AdminUi.title.color!),
                    _breakdownCell('کۆمیشن', comm, _green),
                    _breakdownCell('پشکی پێشکەشکار', net, const Color(0xFF3B82F6)),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildProvidersSection() {
    final nursingCount = _providers.where((p) => p['service_type'] == 'nursing').length;
    final labCount = _providers.where((p) => p['service_type'] == 'lab').length;
    final customCount = _providers.where((p) => p['id'] != null && p['has_custom_rate'] == true).length;

    final filtered = _providers.where((p) {
      if (_providerFilter == 'custom') {
        if (p['has_custom_rate'] != true) return false;
      } else if (_providerFilter != 'all' && p['service_type'] != _providerFilter) {
        return false;
      }
      if (_providerSearch.trim().isNotEmpty) {
        final q = _providerSearch.trim().toLowerCase();
        final name = (p['name'] ?? '').toString().toLowerCase();
        final phone = (p['phone'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !phone.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    Widget filterPill(String key, String label) {
      final selected = _providerFilter == key;
      return GestureDetector(
        onTap: () => setState(() => _providerFilter = key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? _green : AppColors.getSurface(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? _green : AppColors.getBorder(context),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: selected ? Colors.white : AdminUi.subtitle.color,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('پەرستارەکان و تاقیگەکان (${filtered.length})', style: AdminUi.title),
            Text(
              _periodContextLabel,
              style: AdminUi.subtitle.copyWith(fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              filterPill('all', 'هەمووی (${_providers.length})'),
              const SizedBox(width: 8),
              filterPill('custom', 'commission_filter_custom'.tr(args: ['$customCount'])),
              const SizedBox(width: 8),
              filterPill('nursing', 'پەرستاری ماڵەوە ($nursingCount)'),
              const SizedBox(width: 8),
              filterPill('lab', 'تاقیگەکان ($labCount)'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _providerSearchCtrl,
          onChanged: (v) => setState(() => _providerSearch = v),
          decoration: InputDecoration(
            hintText: 'گەڕان بەپێی ناوی پەرستار یان تاقیگە یان مۆبایل...',
            hintStyle: AdminUi.subtitle.copyWith(fontSize: 11.5),
            prefixIcon: const Icon(Iconsax.search_normal_1, size: 17),
            suffixIcon: _providerSearch.isNotEmpty
                ? IconButton(
                    onPressed: () {
                      _providerSearchCtrl.clear();
                      setState(() => _providerSearch = '');
                    },
                    icon: const Icon(Icons.close, size: 17),
                  )
                : null,
            filled: true,
            fillColor: AppColors.getSurface(context),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.getBorder(context)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.getBorder(context)),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          Container(
            decoration: AdminUi.cardDecoration,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            child: Column(
              children: [
                const Icon(Iconsax.profile_2user, size: 36, color: Color(0xFF94A3B8)),
                const SizedBox(height: 8),
                Text(
                  'هیچ پەرستار یان تاقیگەیەک نەدۆزرایەوە',
                  style: AdminUi.subtitle,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          ...filtered.map((p) {
            final isLab = p['service_type'] == 'lab';
            final color = isLab ? const Color(0xFF8B5CF6) : const Color(0xFFEC4899);
            final total = _num(p['total_amount']);
            final comm = _num(p['total_commission']);
            final net = _num(p['provider_net']);
            final orders = (p['total_orders'] as num?)?.toInt() ?? 0;
            final phone = (p['phone'] ?? '').toString().trim();

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: AdminUi.cardDecoration,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _showProviderOrdersSheet(p),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isLab ? Iconsax.microscope : Iconsax.health,
                                color: color,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p['name']?.toString() ?? '',
                                    style: AdminUi.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    phone.isNotEmpty
                                        ? '${isLab ? 'تاقیگە' : 'پەرستاری'} • $phone • $orders داواکاری'
                                        : '${isLab ? 'تاقیگە' : 'پەرستاری'} • $orders داواکاری',
                                    style: AdminUi.subtitle.copyWith(fontSize: 11),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: (p['has_custom_rate'] == true
                                        ? const Color(0xFF4F46E5)
                                        : _green)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                                child: Text(
                                  p['has_custom_rate'] == true
                                      ? 'commission_custom_badge'.tr(args: [_fmtPerOrder(p['rate'])])
                                      : _fmtPerOrder(p['rate']),
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: p['has_custom_rate'] == true
                                        ? const Color(0xFF4F46E5)
                                        : _green,
                                  ),
                                ),
                              ),
                              if (p['id'] != null) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: 'commission_edit_tooltip'.tr(),
                                  onPressed: () => _openProviderRateSheet(initialProvider: p),
                                  icon: const Icon(Iconsax.edit_2, size: 17, color: Color(0xFF2563EB)),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _breakdownCell('کۆی داهات', total, AdminUi.title.color!),
                              _breakdownCell('کۆمیشن', comm, _green),
                              _breakdownCell('پشکی پێشکەشکار', net, const Color(0xFF3B82F6)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.getBackground(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.getBorder(context)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    'commission_work_formula'.tr(
                                      args: ['$orders', _formatIqd(_num(p['rate']))],
                                    ),
                                    style: AdminUi.subtitle.copyWith(fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  _formatIqd(comm),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: _green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  void _showProviderOrdersSheet(Map<String, dynamic> provider) {
    final isLab = provider['service_type'] == 'lab';
    final color = isLab ? const Color(0xFF8B5CF6) : const Color(0xFFEC4899);
    final orders = ((provider['orders'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    showAppModalBottomSheet(
      context: context,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: AppInsets.sheetMaxHeight(ctx, ratio: 0.8),
        ),
        decoration: BoxDecoration(
          color: AppColors.getSurface(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          AppInsets.bottomBarClearance(ctx, extra: 20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.getBorder(ctx),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(isLab ? Iconsax.microscope : Iconsax.health, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(provider['name']?.toString() ?? '', style: AdminUi.title),
                      Text(
                        '${isLab ? 'تاقیگە' : 'پەرستاری ماڵەوە'} • ${_fmtPerOrder(provider['rate'])}${provider['has_custom_rate'] == true ? ' (${'commission_filter_custom'.tr(args: ['']).replaceAll(' ()', '')})' : ''} • ${'commission_work_count'.tr(args: ['${orders.length}'])}',
                        style: AdminUi.subtitle.copyWith(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (provider['id'] != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openProviderRateSheet(initialProvider: provider);
                      },
                      icon: const Icon(Iconsax.edit_2, size: 16),
                      label: Text(
                        provider['has_custom_rate'] == true
                            ? 'commission_edit_custom_btn'.tr(args: [_formatIqd(_num(provider['rate']))])
                            : 'commission_set_custom_btn'.tr(),
                        style: const TextStyle(fontFamily: 'Rabar', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF2563EB),
                        side: const BorderSide(color: Color(0xFF2563EB)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  if (provider['has_custom_rate'] == true) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _confirmAndDeleteProviderRate(provider);
                      },
                      icon: const Icon(Iconsax.trash, size: 16),
                      label: const Text(
                        'لادان',
                        style: TextStyle(fontFamily: 'Rabar', fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFEF4444)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.getBackground(ctx),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.getBorder(ctx)),
              ),
              child: Row(
                children: [
                  _breakdownCell('کۆی داهات', _num(provider['total_amount']), AdminUi.title.color!),
                  _breakdownCell('کۆمیشن', _num(provider['total_commission']), _green),
                  _breakdownCell('پشکی پێشکەشکار', _num(provider['provider_net']), const Color(0xFF3B82F6)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (orders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  'لەم مانگەدا هیچ داواکارییەکی تەواوکراو تۆمار نەکراوە',
                  style: AdminUi.subtitle,
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final o = orders[idx];
                    final dt = DateTime.tryParse('${o['created_at'] ?? ''}')?.toLocal();
                    final dateStr = dt != null
                        ? TimeFormatUtils.format12DateTime(dt.toIso8601String())
                        : '-';
                    final orderFee = _num(o['commission_rate'] ?? provider['rate']);
                    final isLegacyPercent = (o['commission_type']?.toString() ?? 'fixed') == 'percent';
                    final orderCommLabel = isLegacyPercent
                        ? 'commission_order_fee_label'.tr(args: ['${_fmtRate(orderFee)}%'])
                        : 'commission_order_fee_label'.tr(args: [_formatIqd(orderFee)]);
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.getBackground(ctx),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.getBorder(ctx)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text('#${o['id']} • ${o['patient_name'] ?? 'نەخۆش'}',
                                    style: AdminUi.title.copyWith(fontSize: 13),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              Text(dateStr, style: AdminUi.subtitle.copyWith(fontSize: 10.5)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _breakdownCell('نرخ', _num(o['total_price']), AdminUi.title.color!),
                              _breakdownCell(orderCommLabel, _num(o['commission_amount']), _green),
                              _breakdownCell('پشکی پێشکەشکار', _num(o['provider_net']), const Color(0xFF3B82F6)),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _breakdownCell(String label, double value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: AdminUi.subtitle.copyWith(fontSize: 10.5), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_formatIqd(value),
                style: TextStyle(fontFamily: 'Rabar', fontSize: 13, fontWeight: FontWeight.bold, color: color)),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String amount,
    required String caption,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      decoration: AdminUi.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 10),
          Text(title, style: AdminUi.subtitle, maxLines: 2),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(amount, style: AdminUi.title.copyWith(fontSize: 17, color: color)),
          ),
          const SizedBox(height: 2),
          Text(caption, style: AdminUi.subtitle.copyWith(fontSize: 10.5)),
        ],
      ),
    );
  }

  Widget _buildRateRow(String title, IconData icon, TextEditingController ctrl) {
    final fill = _isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    return Row(
      children: [
        Icon(icon, size: 18, color: AdminUi.subtitle.color),
        const SizedBox(width: 8),
        Expanded(child: Text(title, style: AdminUi.title.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600))),
        SizedBox(
          width: 132,
          child: TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,8}(\.\d{0,2})?'))],
            textAlign: TextAlign.center,
            style: AdminUi.title.copyWith(fontSize: 15),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: fill,
              suffixText: 'currency_iqd'.tr(),
              suffixStyle: AdminUi.subtitle.copyWith(fontSize: 11),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _green, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
