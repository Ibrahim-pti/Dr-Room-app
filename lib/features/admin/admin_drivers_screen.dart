import 'dart:async';
import 'dart:convert';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:intl/intl.dart' as intl;
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/driver_earnings_pdf_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/driver_profile_helper.dart';
import '../../core/utils/erbil_map_service.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_app_bar.dart';
import 'admin_recruitment_options_screen.dart';
import 'admin_staff_schedule_screen.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminDriversScreen extends StatefulWidget {
  const AdminDriversScreen({super.key});

  @override
  State<AdminDriversScreen> createState() => _AdminDriversScreenState();
}

class _AdminDriversScreenState extends State<AdminDriversScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  bool _isLoading = true;
  String? _error;
  List<dynamic> _drivers = [];
  List<dynamic> _liveMapDrivers = [];
  Map<String, dynamic> _meta = {};
  Map<String, dynamic>? _selectedMapDriver;
  Map<String, String> _dynamicEducationLabels = {};
  Map<String, String> _dynamicSkillLabels = {};

  String _search = '';
  String _dutyFilter = 'all'; // all, available, busy, offline, blocked
  int? _scheduleDriverId;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  Timer? _liveMapTimer;
  GoogleMapController? _mapCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging && _tabCtrl.index == 0) {
        _loadLiveMap();
      }
    });
    _loadAll();
    _liveMapTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && _tabCtrl.index == 0) {
        _loadLiveMap(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    _debounce?.cancel();
    _liveMapTimer?.cancel();
    _mapCtrl?.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadDrivers(),
      _loadLiveMap(silent: true),
      _loadRecruitmentOptions(),
    ]);
  }

  Future<void> _loadRecruitmentOptions() async {
    try {
      final res = await ApiClient.get('/admin/recruitment-options');
      if (!mounted || res.statusCode != 200) return;
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return;
      final edu = <String, String>{};
      final sk = <String, String>{};
      for (final item in decoded) {
        final key = (item['option_key'] ?? '').toString();
        final label = (item['label_ckb'] ?? '').toString();
        if (key.isEmpty || label.isEmpty) continue;
        if (item['type'] == 'education') {
          edu[key] = label;
        } else if (item['type'] == 'skill') {
          sk[key] = label;
        }
      }
      setState(() {
        _dynamicEducationLabels = edu;
        _dynamicSkillLabels = sk;
      });
    } catch (_) {}
  }

  Future<void> _openRecruitmentOptions() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminRecruitmentOptionsScreen()),
    );
    if (mounted) _loadRecruitmentOptions();
  }

  Future<void> _loadDrivers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final params = <String>[
        if (_search.isNotEmpty) 'search=${Uri.encodeComponent(_search)}',
        if (_dutyFilter == 'blocked') 'status=blocked',
        if (_dutyFilter == 'available' ||
            _dutyFilter == 'busy' ||
            _dutyFilter == 'offline')
          'duty_status=$_dutyFilter',
      ];
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';
      final res = await ApiClient.get('/admin/drivers$query');
      if (!mounted) return;

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        setState(() {
          _drivers = List<dynamic>.from(body['data'] ?? []);
          _meta = body['meta'] is Map
              ? Map<String, dynamic>.from(body['meta'])
              : {};
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted)
        setState(() {
          _error = '$e';
          _isLoading = false;
        });
    }
  }

  Future<void> _loadLiveMap({bool silent = false}) async {
    try {
      final res = await ApiClient.get('/admin/drivers/live-map');
      if (!mounted || res.statusCode != 200) return;
      final list = List<dynamic>.from(jsonDecode(res.body)['data'] ?? []);
      setState(() {
        _liveMapDrivers = list;
        if (_selectedMapDriver != null) {
          final match = list
              .where((d) => d['id'] == _selectedMapDriver!['id'])
              .toList();
          if (match.isNotEmpty) {
            _selectedMapDriver = Map<String, dynamic>.from(match.first);
          }
        }
      });
    } catch (_) {
      if (!silent && mounted) {
        AdminUi.toast(
          context,
          'نەتوانرا نەخشەی زیندوو نوێبکرێتەوە',
          isError: true,
        );
      }
    }
  }

  void _onSearchChanged(String val) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _search = val.trim();
      _loadDrivers();
    });
  }

  Future<void> _approveDriver(dynamic d) async {
    try {
      final res = await ApiClient.patch('/admin/drivers/${d['id']}/approve');
      if (!mounted) return;
      if (res.statusCode == 200) {
        bool smsSent = false;
        try {
          final body = jsonDecode(res.body);
          if (body is Map) smsSent = body['sms_sent'] == true;
        } catch (_) {}
        AdminUi.toast(
          context,
          smsSent
              ? 'کارمەندی گەیاندن پەسەندکرا و نامەی ئاگادارکردنەوە نێردرا'
              : 'کارمەندی گەیاندن پەسەندکرا',
        );
        _loadAll();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _rejectDriver(dynamic d) async {
    try {
      final res = await ApiClient.patch('/admin/drivers/${d['id']}/reject');
      if (!mounted) return;
      if (res.statusCode == 200) {
        AdminUi.toast(context, 'داواکارییەکە ڕەتکرایەوە');
        _loadAll();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _toggleBlock(dynamic d) async {
    try {
      final res = await ApiClient.patch(
        '/admin/drivers/${d['id']}/toggle-block',
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        final msg = jsonDecode(res.body)['message']?.toString() ?? 'دۆخ گۆڕدرا';
        AdminUi.toast(context, msg);
        _loadAll();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  Future<void> _callPhone(String? raw) async {
    final p = (raw ?? '').trim();
    if (p.isEmpty) return;
    final clean = p.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _openWhatsApp(String? raw) async {
    var clean = (raw ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.isEmpty) return;
    if (clean.startsWith('07')) clean = '964${clean.substring(1)}';
    final uri = Uri.parse('https://wa.me/$clean');
    if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _formatIqd(dynamic v) {
    final d = double.tryParse(v?.toString() ?? '0') ?? 0;
    return '${intl.NumberFormat('#,###').format(d)} د.ع';
  }

  String _vehicleLabel(String? v) => switch (v) {
    'car' => 'ئۆتۆمبێل',
    'refrigerated_van' => 'ساردکەرەوە',
    _ => 'ماتۆڕ',
  };

  String _applicantRoleLabel(String? r) =>
      DriverProfileHelper.applicantRoleLabel(r);

  String? _educationLabel(String? e) => DriverProfileHelper.educationLabel(
        e,
        dynamicLabels: _dynamicEducationLabels,
      );

  String? _shiftLabel(String? s) => switch (s) {
    'night' => 'شەفتی شەو (١٢:٠٠ شەو – ٨:٠٠ بەیانی)',
    'morning' => 'شەفتی بەیانی (٨:٠٠ بەیانی – ٤:٠٠ عەسر)',
    'evening' => 'شەفتی ئێوارە (٤:٠٠ عەسر – ١٢:٠٠ شەو)',
    'full_flex' => 'تەواوی ڕۆژ / بەپێی نەخۆش',
    _ => null,
  };

  String? _genderLabel(String? g) => switch (g) {
    'male' => 'نێر',
    'female' => 'مێ',
    _ => null,
  };

  String? _workDaysLabel(String? w) => switch (w) {
    'daily' => 'کارکردن لە پشوو: بەڵێ (هەموو ڕۆژێک)',
    'weekdays' => 'کارکردن لە پشوو: نەخێر (تەنها ڕۆژانی دەوام)',
    'part_time' => 'کاتی دیاریکراو',
    _ => null,
  };

  String _statusLabel(String? st) => switch (st) {
    'approved' => 'پەسەندکراو',
    'pending' => 'چاوەڕوانی پەسەند',
    'blocked' => 'بلۆککراو',
    'rejected' => 'ڕەتکراوە',
    _ => st ?? '-',
  };

  String _resolveMediaUrl(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return '';
    var resolved = ApiClient.getImageUrl(s);
    if (resolved.startsWith('http://sys.shaqamonline.org')) {
      resolved = resolved.replaceFirst('http://', 'https://');
    }
    return resolved;
  }

  bool _isImageDocUrl(String url) {
    final lower = url.toLowerCase().split('?').first;
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  void _previewOrOpenDoc(String title, String rawUrl) {
    final url = _resolveMediaUrl(rawUrl);
    if (url.isEmpty) return;
    if (!_isImageDocUrl(url)) {
      _openDocUrl(url);
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.getSurface(context),
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'کردنەوە لە وێبگەڕ',
                      onPressed: () => _openDocUrl(url),
                      icon: const Icon(Iconsax.export_1, size: 19),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dCtx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(dCtx).height * 0.65,
                ),
                child: InteractiveViewer(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Iconsax.document_text, size: 42),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: () => _openDocUrl(url),
                            child: const Text(
                              'کردنەوە لە وێبگەڕ',
                              style: TextStyle(fontFamily: 'Rabar'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  String _skillLabel(String s) => DriverProfileHelper.skillLabel(
        s,
        dynamicLabels: _dynamicSkillLabels,
      );

  Future<void> _openDocUrl(String? rawUrl) async {
    final u = (rawUrl ?? '').trim();
    if (u.isEmpty) return;
    final uri = Uri.tryParse(u);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _docLinkChip(String label, String? url) {
    if ((url ?? '').trim().isEmpty) return const SizedBox.shrink();
    return InkWell(
      onTap: () => _previewOrOpenDoc(label, url!),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3EB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFDBA74)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Iconsax.document_text,
              size: 12,
              color: Color(0xFFC2410C),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF9A3412),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _lastSeenText(dynamic secRaw) {
    final sec = int.tryParse('${secRaw ?? ''}');
    if (sec == null) return 'شوێن نەنێردراوە';
    if (sec < 60) return 'پێش $sec چرکە';
    final min = sec ~/ 60;
    if (min < 60) return 'پێش $min خولەک';
    return 'پێش ${min ~/ 60} کاتژمێر';
  }

  Color _dutyColor(String? duty, String? status) {
    if (status == 'pending') return const Color(0xFFF59E0B);
    if (status == 'blocked' || status == 'rejected')
      return const Color(0xFFEF4444);
    return switch (duty) {
      'available' => const Color(0xFF10B981),
      'busy' => const Color(0xFF2563EB),
      _ => const Color(0xFF64748B),
    };
  }

  String _dutyLabel(String? duty, String? status) {
    if (status == 'pending') return 'چاوەڕوانی پەسەند';
    if (status == 'blocked' || status == 'rejected') return 'بلۆککراوە';
    return switch (duty) {
      'available' => 'ئامادە (Online)',
      'busy' => 'لە گەیاندندایە',
      _ => 'ئۆفلاین',
    };
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = int.tryParse('${_meta['pending_count'] ?? 0}') ?? 0;
    final onlineCount = int.tryParse('${_meta['online_count'] ?? 0}') ?? 0;

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'کارمەندانی گەیاندن (دلیڤەری)',
        subtitle: '$onlineCount لە هێڵ · $pendingCount داواکاری نوێ',
        icon: Iconsax.truck_fast,
        iconColor: const Color(0xFF10B981),
        iconBackgroundColor: const Color(0xFF10B981).withValues(alpha: 0.12),
        showBackButton: true,
        actions: [
          AdminPdfActions(
            compact: true,
            enabled: !_isLoading,
            accentColor: const Color(0xFF10B981),
            buildPayload: _buildDriversPdfPayload,
          ),
          IconButton(
            onPressed: _openRecruitmentOptions,
            icon: const Icon(Iconsax.book_1, color: Color(0xFFEA580C)),
            tooltip: 'بڕوانامە و شارەزاییەکان',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.getSurface(context),
            child: TabBar(
              controller: _tabCtrl,
              labelColor: const Color(0xFF2563EB),
              unselectedLabelColor: const Color(0xFF64748B),
              indicatorColor: const Color(0xFF2563EB),
              labelStyle: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              tabs: [
                const Tab(
                  icon: Icon(Iconsax.map_1, size: 18),
                  text: 'نەخشەی زیندوو',
                ),
                Tab(
                  icon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    child: const Icon(Iconsax.user_tick, size: 18),
                  ),
                  text: 'داواکاری نوێ',
                ),
                const Tab(
                  icon: Icon(Iconsax.people, size: 18),
                  text: 'هەموو شۆفێرەکان',
                ),
                Tab(
                  icon: const Icon(Iconsax.calendar_tick, size: 18),
                  text: 'admin_staff_schedule_title'.tr(),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              physics:
                  const NeverScrollableScrollPhysics(), // Don't steal GoogleMap horizontal pan
              children: [
                _buildLiveMapTab(),
                _buildPendingTab(),
                _buildRosterTab(),
                AdminStaffScheduleScreen(
                  embedded: true,
                  initialDriverId: _scheduleDriverId,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveMapTab() {
    final markers = <Marker>{};
    LatLng initialCenter = const LatLng(36.1911, 44.0092);

    for (final d in _liveMapDrivers) {
      final lat = double.tryParse('${d['current_lat'] ?? ''}');
      final lng = double.tryParse('${d['current_lng'] ?? ''}');
      if (lat == null || lng == null) continue;
      initialCenter = LatLng(lat, lng);

      final duty = (d['duty_status'] ?? 'offline').toString();
      final hue = switch (duty) {
        'available' => BitmapDescriptor.hueGreen,
        'busy' => BitmapDescriptor.hueAzure,
        _ => BitmapDescriptor.hueOrange,
      };

      markers.add(
        Marker(
          markerId: MarkerId('drv_${d['id']}'),
          position: LatLng(lat, lng),
          icon: BitmapDescriptor.defaultMarkerWithHue(hue),
          infoWindow: InfoWindow(
            title: (d['name'] ?? '').toString(),
            snippet:
                '${_dutyLabel(duty, 'approved')} · ${_lastSeenText(d['last_seen_seconds'])}',
          ),
          onTap: () {
            setState(() => _selectedMapDriver = Map<String, dynamic>.from(d));
          },
        ),
      );

      final activeOrder = d['active_order'];
      if (activeOrder is Map &&
          activeOrder['dest_lat'] != null &&
          activeOrder['dest_lng'] != null) {
        final dLat = double.tryParse('${activeOrder['dest_lat']}');
        final dLng = double.tryParse('${activeOrder['dest_lng']}');
        if (dLat != null && dLng != null) {
          markers.add(
            Marker(
              markerId: MarkerId('order_${activeOrder['id']}'),
              position: LatLng(dLat, dLng),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRose,
              ),
              infoWindow: InfoWindow(
                title: 'ئامانجی داواکاری #${activeOrder['id']}',
              ),
            ),
          );
        }
      }
    }

    final available = _meta['available_count'] ?? 0;
    final busy = _meta['busy_count'] ?? 0;

    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: initialCenter,
            zoom: 12.8,
          ),
          cameraTargetBounds: ErbilMapService.erbilCameraBounds,
          markers: markers,
          zoomControlsEnabled: false,
          onMapCreated: (c) => _mapCtrl = c,
          onTap: (_) => setState(() => _selectedMapDriver = null),
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.getSurface(context).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: Row(
              children: [
                _dotLegend('ئامادە: $available', const Color(0xFF10B981)),
                const SizedBox(width: 12),
                _dotLegend('لە گەیاندن: $busy', const Color(0xFF2563EB)),
                const Spacer(),
                IconButton(
                  onPressed: () {
                    _loadAll();
                    _loadLiveMap();
                  },
                  icon: const Icon(
                    Icons.refresh,
                    size: 18,
                    color: Color(0xFF2563EB),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
        if (_liveMapDrivers.where((d) => d['current_lat'] != null).isEmpty)
          Positioned(
            bottom: AppInsets.floatingBottomOffset(
              context,
              fallback: 20,
              extraAboveBar: 12,
            ),
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: const Text(
                'هێشتا هیچ شۆفێرێکی ئۆنلاین شوێنی GPSـی خۆی نەناردووە. کاتێک شۆفێر لە ئەپەکە خۆی ئۆنلاین دەکات، لێرە دەردەکەوێت.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Rabar', fontSize: 12),
              ),
            ),
          ),
        if (_selectedMapDriver != null)
          Positioned(
            bottom: AppInsets.floatingBottomOffset(
              context,
              fallback: 18,
              extraAboveBar: 10,
            ),
            left: 14,
            right: 14,
            child: _buildMapDriverCard(_selectedMapDriver!),
          ),
      ],
    );
  }

  Widget _dotLegend(String text, Color c) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildMapDriverCard(Map<String, dynamic> d) {
    final duty = (d['duty_status'] ?? 'offline').toString();
    final color = _dutyColor(duty, 'approved');
    final activeOrder = d['active_order'] is Map
        ? d['active_order'] as Map
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.getBorder(context)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 12),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: color.withValues(alpha: 0.15),
                child: Icon(Iconsax.truck_fast, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (d['name'] ?? '').toString(),
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${_dutyLabel(duty, 'approved')} · ${_vehicleLabel(d['vehicle_type']?.toString())} · ${_lastSeenText(d['last_seen_seconds'])}',
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 11,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _callPhone(d['phone']?.toString()),
                icon: const Icon(Iconsax.call, color: Color(0xFF2563EB)),
              ),
              IconButton(
                onPressed: () => _openWhatsApp(d['phone']?.toString()),
                icon: const Icon(Iconsax.message, color: Color(0xFF10B981)),
              ),
            ],
          ),
          if (activeOrder != null) ...[
            const Divider(height: 16),
            Row(
              children: [
                const Icon(Iconsax.box, size: 15, color: Color(0xFF2563EB)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'داواکاری چالاک #${activeOrder['id']} · ${activeOrder['dest_address'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'Rabar', fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _languageLevelLabel(String? lvl) {
    switch ((lvl ?? '').trim().toLowerCase()) {
      case 'native':
        return 'زمانی دایک';
      case 'very_good':
        return 'زۆر باش';
      case 'good':
        return 'باش';
      case 'basic':
        return 'سەرەتایی';
      default:
        return (lvl ?? '').trim();
    }
  }

  Widget _buildDriverAvatar(
    dynamic d, {
    double size = 46,
    required Color fallbackBg,
    required Widget fallbackChild,
    double radius = 14,
  }) {
    final rawUrl = d['profile_photo_url'] ?? d['avatar_url'];
    final photoUrl = _resolveMediaUrl(rawUrl);
    if (photoUrl.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: fallbackBg,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: fallbackChild,
      );
    }

    return GestureDetector(
      onTap: () =>
          _previewOrOpenDoc('وێنەی کەسی: ${d['name'] ?? ''}', photoUrl),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: fallbackBg,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.network(
            photoUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Center(child: fallbackChild),
          ),
        ),
      ),
    );
  }

  Widget _buildPendingTab() {
    final pending = _drivers.where((d) => d['status'] == 'pending').toList();
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (pending.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Iconsax.user_tick, size: 52, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text('هیچ داواکارییەکی نوێ نییە', style: AdminUi.title),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: pending.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final d = pending[i];
          final phone = (d['phone'] ?? '').toString();
          return Container(
            decoration: AdminUi.cardDecoration,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildDriverAvatar(
                      d,
                      size: 46,
                      radius: 13,
                      fallbackBg: const Color(
                        0xFFF59E0B,
                      ).withValues(alpha: 0.12),
                      fallbackChild: const Icon(
                        Iconsax.user_add,
                        color: Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (d['name'] ?? '').toString(),
                            style: AdminUi.title,
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '\u200E$phone',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'وردەکاری پرۆفایل',
                      onPressed: () =>
                          _openDriverProfileSheet(d, initialTab: 0),
                      icon: const Icon(
                        Iconsax.user_octagon,
                        color: Color(0xFF7C3AED),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _callPhone(phone),
                      icon: const Icon(Iconsax.call, color: Color(0xFF2563EB)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _tagChip(
                      _applicantRoleLabel(d['applicant_role']?.toString()),
                      Iconsax.health,
                    ),
                    if (_genderLabel(d['gender']?.toString()) != null)
                      _tagChip(
                        _genderLabel(d['gender']?.toString())!,
                        Iconsax.user,
                      ),
                    if ((int.tryParse('${d['age'] ?? ''}') ?? 0) > 0)
                      _tagChip('${d['age']} ساڵ', Iconsax.cake),
                    _tagChip(
                      (d['neighborhood'] ?? '').toString().trim().isNotEmpty
                          ? '${d['city'] ?? 'هەولێر'} · ${d['neighborhood']}'
                          : '${d['city'] ?? 'هەولێر'}',
                      Iconsax.location,
                    ),
                    if ((d['applicant_role']?.toString() ?? 'phlebotomist') ==
                        'courier')
                      _tagChip(
                        _vehicleLabel(d['vehicle_type']?.toString()),
                        Iconsax.car,
                      ),
                    _tagChip(
                      DriverProfileHelper.scopeLabel(
                        Map<String, dynamic>.from(d as Map),
                      ),
                      Iconsax.box,
                    ),
                    if (_educationLabel(d['education_level']?.toString()) !=
                        null)
                      _tagChip(
                        _educationLabel(d['education_level']?.toString())!,
                        Iconsax.teacher,
                      ),
                    if ((int.tryParse('${d['experience_years'] ?? 0}') ?? 0) >
                        0)
                      _tagChip(
                        '${d['experience_years']} ساڵ ئەزموون',
                        Iconsax.briefcase,
                      ),
                    if (_shiftLabel(d['availability_shift']?.toString()) !=
                        null)
                      _tagChip(
                        _shiftLabel(d['availability_shift']?.toString())!,
                        Iconsax.clock,
                      ),
                    if (_workDaysLabel(d['work_days']?.toString()) != null)
                      _tagChip(
                        _workDaysLabel(d['work_days']?.toString())!,
                        Iconsax.calendar_1,
                      ),
                    if ((d['service_areas'] ?? '').toString().trim().isNotEmpty)
                      _tagChip('${d['service_areas']}', Iconsax.map_1),
                    if (d['languages'] is List &&
                        (d['languages'] as List).isNotEmpty)
                      _tagChip(
                        (d['languages'] as List)
                            .whereType<Map>()
                            .map(
                              (l) =>
                                  '${l['language'] ?? ''} (${_languageLevelLabel(l['level']?.toString())})',
                            )
                            .where((s) => s.trim().isNotEmpty)
                            .take(3)
                            .join(' · '),
                        Iconsax.translate,
                      ),
                    if (d['work_history'] is List &&
                        (d['work_history'] as List).isNotEmpty)
                      _tagChip(
                        '${(d['work_history'] as List).length} شوێنی کار',
                        Iconsax.building,
                      ),
                    if ((d['plate_number'] ?? '').toString().isNotEmpty)
                      _tagChip('${d['plate_number']}', Iconsax.card),
                  ],
                ),
                if (d['clinical_skills'] is List &&
                    (d['clinical_skills'] as List).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      for (final sk in (d['clinical_skills'] as List))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFA7F3D0)),
                          ),
                          child: Text(
                            _skillLabel(sk.toString()),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF065F46),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if ([
                  d['vehicle_photo_url'],
                  d['id_document_url'],
                  d['certificate_url'],
                  d['license_url'],
                  d['cv_url'],
                ].any((u) => (u ?? '').toString().trim().isNotEmpty)) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _docLinkChip(
                        'وێنەی ئۆتۆمبێل',
                        d['vehicle_photo_url']?.toString(),
                      ),
                      _docLinkChip('ناسنامە', d['id_document_url']?.toString()),
                      _docLinkChip(
                        'بڕوانامە',
                        d['certificate_url']?.toString(),
                      ),
                      _docLinkChip('مۆڵەت', d['license_url']?.toString()),
                      _docLinkChip('CV', d['cv_url']?.toString()),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _rejectDriver(d),
                        icon: const Icon(Iconsax.close_circle, size: 17),
                        label: const Text(
                          'ڕەتکردنەوە',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEF4444),
                          side: const BorderSide(color: Color(0xFFEF4444)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _approveDriver(d),
                        icon: const Icon(Iconsax.tick_circle, size: 17),
                        label: const Text(
                          'پەسەندکردن',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tagChip(String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.getBackground(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF64748B)),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontFamily: 'Rabar', fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildRosterTab() {
    final filters = [
      (key: 'all', label: 'هەموو'),
      (key: 'available', label: 'ئامادە'),
      (key: 'busy', label: 'لە گەیاندن'),
      (key: 'offline', label: 'ئۆفلاین'),
      (key: 'blocked', label: 'بلۆککراو'),
    ];

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          color: AppColors.getSurface(context),
          child: Column(
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'گەڕان بەپێی ناو، مۆبایل، شار یان تابلۆ...',
                  hintStyle: const TextStyle(fontFamily: 'Rabar', fontSize: 12),
                  prefixIcon: const Icon(Iconsax.search_normal, size: 18),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.getBackground(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((f) {
                    final sel = _dutyFilter == f.key;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(
                          f.label,
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            color: sel
                                ? Colors.white
                                : AppColors.getTextSubtitle(context),
                          ),
                        ),
                        selected: sel,
                        selectedColor: const Color(0xFF2563EB),
                        onSelected: (_) {
                          setState(() => _dutyFilter = f.key);
                          _loadDrivers();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: AdminUi.subtitle),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadAll,
                        child: const Text(
                          'دووبارە هەوڵبدەرەوە',
                          style: TextStyle(fontFamily: 'Rabar'),
                        ),
                      ),
                    ],
                  ),
                )
              : _drivers.isEmpty
              ? Center(
                  child: Text(
                    'هیچ کارمەندێک نەدۆزرایەوە',
                    style: AdminUi.title,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _drivers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _buildDriverRosterCard(_drivers[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDriverRosterCard(dynamic d) {
    final status = (d['status'] ?? 'approved').toString();
    final duty = (d['duty_status'] ?? 'offline').toString();
    final color = _dutyColor(duty, status);
    final phone = (d['phone'] ?? '').toString();
    final isBlocked = status == 'blocked' || status == 'rejected';

    return InkWell(
      onTap: () => _openDriverProfileSheet(d),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: AdminUi.cardDecoration,
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                _buildDriverAvatar(
                  d,
                  size: 46,
                  radius: 14,
                  fallbackBg: color.withValues(alpha: 0.14),
                  fallbackChild: Icon(
                    Iconsax.truck_fast,
                    color: color,
                    size: 22,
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
                              (d['name'] ?? '').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AdminUi.title.copyWith(fontSize: 14),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _dutyLabel(duty, status),
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '\u200E$phone',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _tagChip(
                  _applicantRoleLabel(d['applicant_role']?.toString()),
                  Iconsax.health,
                ),
                if ((int.tryParse('${d['age'] ?? ''}') ?? 0) > 0)
                  _tagChip('${d['age']} ساڵ', Iconsax.cake),
                _tagChip(
                  (d['neighborhood'] ?? '').toString().trim().isNotEmpty
                      ? '${d['city'] ?? 'هەولێر'} (${d['neighborhood']}) · ${_vehicleLabel(d['vehicle_type']?.toString())}'
                      : '${d['city'] ?? 'هەولێر'} · ${_vehicleLabel(d['vehicle_type']?.toString())}',
                  Iconsax.location,
                ),
                _tagChip(
                  '${d['completed_deliveries'] ?? 0} ئەرک · ${_formatIqd(d['total_earnings'])}',
                  Iconsax.box_tick,
                ),
                _tagChip(
                  'کاشی وەرگیراو: ${_formatIqd(d['cash_total_collected'] ?? 0)}',
                  Iconsax.money_recive,
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _callPhone(phone),
                        icon: const Icon(
                          Iconsax.call,
                          size: 18,
                          color: Color(0xFF2563EB),
                        ),
                        tooltip: 'پەیوەندی',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                      IconButton(
                        onPressed: () => _openWhatsApp(phone),
                        icon: const Icon(
                          Iconsax.message,
                          size: 18,
                          color: Color(0xFF10B981),
                        ),
                        tooltip: 'واتسئاپ',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          setState(() {
                            _scheduleDriverId = int.tryParse('${d['id']}');
                          });
                          _tabCtrl.animateTo(3);
                        },
                        icon: const Icon(
                          Iconsax.calendar_tick,
                          size: 18,
                          color: Color(0xFF0D9488),
                        ),
                        tooltip: 'admin_staff_schedule_title'.tr(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                      if (d['current_lat'] != null && d['current_lng'] != null)
                        TextButton.icon(
                          onPressed: () {
                            final lat = double.tryParse('${d['current_lat']}');
                            final lng = double.tryParse('${d['current_lng']}');
                            _tabCtrl.animateTo(0);
                            setState(
                              () => _selectedMapDriver =
                                  Map<String, dynamic>.from(d),
                            );
                            if (lat != null && lng != null) {
                              _mapCtrl
                                  ?.animateCamera(
                                    CameraUpdate.newLatLngZoom(
                                      LatLng(lat, lng),
                                      15,
                                    ),
                                  )
                                  .catchError((_) {});
                            }
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Iconsax.gps, size: 14),
                          label: Text(
                            _lastSeenText(d['last_seen_seconds']),
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            _openDriverProfileSheet(d, initialTab: 0),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Iconsax.user_octagon, size: 15),
                        label: const Text(
                          'پرۆفایل',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      TextButton.icon(
                        onPressed: () =>
                            _openDriverProfileSheet(d, initialTab: 1),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Iconsax.wallet_money, size: 15),
                        label: const Text(
                          'داهات',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (status == 'pending')
                        ElevatedButton(
                          onPressed: () => _approveDriver(d),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'پەسەندکردن',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11.5,
                            ),
                          ),
                        )
                      else
                        OutlinedButton(
                          onPressed: () => _toggleBlock(d),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isBlocked
                                ? const Color(0xFF10B981)
                                : const Color(0xFFEF4444),
                            side: BorderSide(
                              color: isBlocked
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFEF4444),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            isBlocked ? 'چالاککردن' : 'بلۆککردن',
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11.5,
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
    );
  }

  Future<void> _openDriverProfileSheet(dynamic d, {int initialTab = 0}) async {
    final driverId = d['id'];
    if (driverId == null) return;

    Map<String, dynamic>? profileData;
    String? loadErr;
    bool isLoading = true;
    bool isMonthLoading = false;
    bool isResetting = false;
    bool isExportingPdf = false;
    bool didLoad = false;
    int activeSheetTab = initialTab;
    String? selectedMonth;
    String? selectedDay;

    await showAppModalBottomSheet(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> fetchProfile({
              String? month,
              String? day,
              bool clearDay = false,
            }) async {
              try {
                final m = month ?? selectedMonth;
                final dVal = clearDay ? null : (day ?? selectedDay);
                final params = <String>[];
                if (dVal != null && dVal.isNotEmpty) params.add('day=$dVal');
                if (m != null && m.isNotEmpty) params.add('month=$m');
                final query = params.isNotEmpty ? '?${params.join('&')}' : '';
                final res = await ApiClient.get(
                  '/admin/drivers/$driverId/profile$query',
                );
                if (res.statusCode == 200) {
                  final decoded = jsonDecode(res.body);
                  final data = Map<String, dynamic>.from(decoded['data'] ?? {});
                  final fin = data['finance'] is Map
                      ? Map<String, dynamic>.from(data['finance'])
                      : <String, dynamic>{};
                  setSheetState(() {
                    profileData = data;
                    selectedMonth =
                        month ??
                        fin['selected_month']?.toString() ??
                        selectedMonth;
                    if (clearDay) {
                      selectedDay = null;
                    } else if (day != null) {
                      selectedDay = day;
                    } else if (fin.containsKey('selected_day')) {
                      selectedDay = fin['selected_day']?.toString();
                    }
                    loadErr = null;
                    isLoading = false;
                    isMonthLoading = false;
                  });
                } else {
                  setSheetState(() {
                    loadErr = AdminUi.readError(res);
                    isLoading = false;
                    isMonthLoading = false;
                  });
                }
              } catch (e) {
                setSheetState(() {
                  loadErr = '$e';
                  isLoading = false;
                  isMonthLoading = false;
                });
              }
            }

            if (!didLoad) {
              didLoad = true;
              fetchProfile();
            }

            Future<void> confirmAndReset(Map<String, dynamic> finance) async {
              final cashTotal =
                  double.tryParse('${finance['cash_total_collected'] ?? 0}') ??
                  0;

              final ok = await showDialog<bool>(
                context: ctx,
                builder: (dCtx) => AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  title: const Text(
                    'سفرکردنەوەی پارەی کاش',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  content: Text(
                    'دڵنیایت لە سفرکردنەوەی پارەی کاشی ${d['name']}؟\n\n'
                    '• پارەی کاشی وەرگیراو: ${_formatIqd(cashTotal)}\n\n'
                    'تەنها پارەی کاش دەبێتەوە بە 0 د.ع؛ داهات و ژمارەی کارەکانی شۆفێر دەستکاری ناکرێن.',
                    style: const TextStyle(fontFamily: 'Rabar', fontSize: 13),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx, false),
                      child: const Text(
                        'پاشگەزبوونەوە',
                        style: TextStyle(fontFamily: 'Rabar'),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(dCtx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF4444),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text(
                        'بەڵێ، سفر بکرێتەوە',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              if (ok != true) return;

              setSheetState(() => isResetting = true);
              try {
                final res = await ApiClient.post(
                  '/admin/drivers/$driverId/reset-earnings',
                );
                if (res.statusCode == 200) {
                  if (mounted) {
                    AdminUi.toast(context, 'پارەی کاشی کارمەند سفرکرایەوە');
                  }
                  await fetchProfile();
                  await _loadAll();
                } else if (mounted) {
                  AdminUi.toast(context, AdminUi.readError(res), isError: true);
                }
              } catch (e) {
                if (mounted) AdminUi.toast(context, '$e', isError: true);
              } finally {
                if (ctx.mounted) setSheetState(() => isResetting = false);
              }
            }

            final driver = profileData?['driver'] is Map
                ? Map<String, dynamic>.from(profileData!['driver'])
                : Map<String, dynamic>.from(d);
            final finance = profileData?['finance'] is Map
                ? Map<String, dynamic>.from(profileData!['finance'])
                : <String, dynamic>{};
            final orders = profileData?['orders'] is List
                ? List<dynamic>.from(profileData!['orders'])
                : <dynamic>[];
            final phone = (driver['phone'] ?? '').toString();
            final resetAtRaw = finance['earnings_reset_at']?.toString();
            final resetAt = resetAtRaw != null
                ? DateTime.tryParse(resetAtRaw)?.toLocal()
                : null;

            return DraggableScrollableSheet(
              initialChildSize: 0.85,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              builder: (_, scrollCtrl) {
                return Container(
                  padding: EdgeInsets.only(
                    bottom: AppInsets.bottomBarClearance(
                      ctx,
                      extra: 12,
                      includeKeyboard: false,
                    ),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.getSurface(ctx),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Row(
                          children: [
                            _buildDriverAvatar(
                              driver,
                              size: 46,
                              radius: 14,
                              fallbackBg: const Color(
                                0xFF2563EB,
                              ).withValues(alpha: 0.1),
                              fallbackChild: const Icon(
                                Iconsax.user,
                                color: Color(0xFF2563EB),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (driver['name'] ?? '').toString(),
                                    style: AdminUi.title.copyWith(fontSize: 16),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_applicantRoleLabel(driver['applicant_role']?.toString())} · ${driver['city'] ?? 'هەولێر'}${(driver['neighborhood'] ?? '').toString().trim().isNotEmpty ? ' (${driver['neighborhood']})' : ''}${(int.tryParse('${driver['age'] ?? ''}') ?? 0) > 0 ? ' · ${driver['age']} ساڵ' : ''}',
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 11.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _callPhone(phone),
                              icon: const Icon(
                                Iconsax.call,
                                color: Color(0xFF2563EB),
                              ),
                            ),
                            IconButton(
                              onPressed: () => _openWhatsApp(phone),
                              icon: const Icon(
                                Iconsax.message,
                                color: Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setSheetState(() => activeSheetTab = 0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: activeSheetTab == 0
                                        ? const Color(0xFF2563EB)
                                        : AppColors.getBackground(context),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: activeSheetTab == 0
                                          ? const Color(0xFF2563EB)
                                          : AppColors.getBorder(context),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Iconsax.user_octagon,
                                        size: 16,
                                        color: activeSheetTab == 0
                                            ? Colors.white
                                            : AppColors.getTextSubtitle(
                                                context,
                                              ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'وردەکاری پرۆفایل',
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: activeSheetTab == 0
                                              ? Colors.white
                                              : AppColors.getTextTitle(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setSheetState(() => activeSheetTab = 1),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: activeSheetTab == 1
                                        ? const Color(0xFF059669)
                                        : AppColors.getBackground(context),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: activeSheetTab == 1
                                          ? const Color(0xFF059669)
                                          : AppColors.getBorder(context),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Iconsax.wallet_money,
                                        size: 16,
                                        color: activeSheetTab == 1
                                            ? Colors.white
                                            : AppColors.getTextSubtitle(
                                                context,
                                              ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'داهات و حیسابات',
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: activeSheetTab == 1
                                              ? Colors.white
                                              : AppColors.getTextTitle(context),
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
                      Expanded(
                        child: isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : loadErr != null
                            ? Center(
                                child: Text(
                                  loadErr!,
                                  style: const TextStyle(fontFamily: 'Rabar'),
                                ),
                              )
                            : activeSheetTab == 0
                            ? _buildWebsiteProfileTab(
                                driver: driver,
                                scrollCtrl: scrollCtrl,
                              )
                            : _buildDriverFinanceTab(
                                sheetCtx: ctx,
                                driver: driver,
                                finance: finance,
                                orders: orders,
                                resetAt: resetAt,
                                selectedMonth:
                                    selectedMonth ??
                                    finance['selected_month']?.toString() ??
                                    'all',
                                selectedDay:
                                    selectedDay ??
                                    finance['selected_day']?.toString(),
                                isMonthLoading: isMonthLoading,
                                isResetting: isResetting,
                                isExportingPdf: isExportingPdf,
                                scrollCtrl: scrollCtrl,
                                onSelectMonth: (monthCode) {
                                  if (isMonthLoading) return;
                                  setSheetState(() {
                                    selectedMonth = monthCode;
                                    selectedDay = null;
                                    isMonthLoading = true;
                                  });
                                  fetchProfile(month: monthCode, clearDay: true);
                                },
                                onSelectDay: (dayCode) {
                                  if (isMonthLoading) return;
                                  final dayMonth = dayCode.length >= 7
                                      ? dayCode.substring(0, 7)
                                      : selectedMonth;
                                  setSheetState(() {
                                    selectedDay = dayCode;
                                    selectedMonth = dayMonth;
                                    isMonthLoading = true;
                                  });
                                  fetchProfile(day: dayCode, month: dayMonth);
                                },
                                onResetCash: () => confirmAndReset(finance),
                                onExportPdf: ({required bool share}) async {
                                  if (isExportingPdf) return;
                                  setSheetState(() => isExportingPdf = true);
                                  try {
                                    if (share) {
                                      await DriverEarningsPdfService.sharePdf(
                                        driver: driver,
                                        finance: finance,
                                        orders: orders,
                                      );
                                    } else {
                                      await DriverEarningsPdfService.previewAndPrint(
                                        ctx,
                                        driver: driver,
                                        finance: finance,
                                        orders: orders,
                                      );
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      AdminUi.toast(
                                        context,
                                        'کێشە لە دروستکردنی PDF: $e',
                                        isError: true,
                                      );
                                    }
                                  } finally {
                                    if (ctx.mounted) {
                                      setSheetState(
                                        () => isExportingPdf = false,
                                      );
                                    }
                                  }
                                },
                              ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildDriverFinanceTab({
    required BuildContext sheetCtx,
    required Map<String, dynamic> driver,
    required Map<String, dynamic> finance,
    required List<dynamic> orders,
    required DateTime? resetAt,
    required String selectedMonth,
    required String? selectedDay,
    required bool isMonthLoading,
    required bool isResetting,
    required bool isExportingPdf,
    required ScrollController scrollCtrl,
    required ValueChanged<String> onSelectMonth,
    required ValueChanged<String> onSelectDay,
    required VoidCallback onResetCash,
    required Future<void> Function({required bool share}) onExportPdf,
  }) {
    final period = finance['period_summary'] is Map
        ? Map<String, dynamic>.from(finance['period_summary'])
        : <String, dynamic>{};
    final availableMonths = finance['available_months'] is List
        ? List<dynamic>.from(finance['available_months'])
        : <dynamic>[];
    final dailyBreakdown = finance['daily_breakdown'] is List
        ? (finance['daily_breakdown'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final isDayMode = selectedDay != null && selectedDay.isNotEmpty;
    final todayYmd = (finance['today_date'] ?? '').toString().isNotEmpty
        ? finance['today_date'].toString()
        : intl.DateFormat('yyyy-MM-dd').format(DateTime.now());
    final yesterdayYmd = (finance['yesterday_date'] ?? '').toString().isNotEmpty
        ? finance['yesterday_date'].toString()
        : intl.DateFormat('yyyy-MM-dd').format(DateTime.now().subtract(const Duration(days: 1)));

    final periodLabel =
        (period['label'] ??
                finance['selected_day_label'] ??
                finance['selected_month_label'] ??
                'period_all_months'.tr())
            .toString();
    final periodDeliveries =
        int.tryParse(
          '${period['deliveries'] ?? finance['total_deliveries'] ?? 0}',
        ) ??
        0;
    final periodEarnings =
        double.tryParse(
          '${period['earnings'] ?? finance['total_earnings'] ?? 0}',
        ) ??
        0;
    final periodCashCount =
        int.tryParse(
          '${period['cash_count'] ?? finance['cash_all_time_count'] ?? 0}',
        ) ??
        0;
    final periodCashCollected =
        double.tryParse(
          '${period['cash_collected'] ?? finance['lifetime_cash_collected'] ?? 0}',
        ) ??
        0;
    final periodCashFee =
        double.tryParse(
          '${period['cash_delivery_fee'] ?? finance['cash_total_delivery_fee'] ?? 0}',
        ) ??
        0;
    final periodOnlineCount =
        int.tryParse(
          '${period['online_count'] ?? finance['online_total_count'] ?? 0}',
        ) ??
        0;
    final periodOnlineFee =
        double.tryParse(
          '${period['online_delivery_fee'] ?? finance['online_total_delivery_fee'] ?? 0}',
        ) ??
        0;
    final periodLabCount = int.tryParse('${period['lab_count'] ?? 0}') ?? 0;
    final periodPharmacyCount =
        int.tryParse('${period['pharmacy_count'] ?? 0}') ?? 0;
    final periodNursingCount =
        int.tryParse('${period['nursing_count'] ?? 0}') ?? 0;
    final activeDaysCount =
        int.tryParse(
          '${period['active_days_count'] ?? finance['active_days_count'] ?? dailyBreakdown.length}',
        ) ??
        dailyBreakdown.length;

    Future<void> pickDay() async {
      final today = DateTime.tryParse(todayYmd) ?? DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final init = (selectedDay != null ? DateTime.tryParse(selectedDay) : null) ?? todayOnly;
      final picked = await showDatePicker(
        context: sheetCtx,
        initialDate: init.isAfter(todayOnly) ? todayOnly : init,
        firstDate: DateTime(2024),
        lastDate: todayOnly,
      );
      if (picked != null) {
        onSelectDay(intl.DateFormat('yyyy-MM-dd').format(picked));
      }
    }

    return ListView(
      controller: scrollCtrl,
      padding: const EdgeInsets.all(16),
      children: [
        // Day & Month Selector Strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _monthChip(
                label: 'ئەمڕۆ (${finance['today_deliveries'] ?? 0})',
                selected: isDayMode && selectedDay == todayYmd,
                onTap: () => onSelectDay(todayYmd),
              ),
              const SizedBox(width: 8),
              _monthChip(
                label: 'دوێنێ (${finance['yesterday_deliveries'] ?? 0})',
                selected: isDayMode && selectedDay == yesterdayYmd,
                onTap: () => onSelectDay(yesterdayYmd),
              ),
              const SizedBox(width: 8),
              _monthChip(
                label: isDayMode &&
                        selectedDay != todayYmd &&
                        selectedDay != yesterdayYmd
                    ? selectedDay
                    : 'ڕۆژ هەڵبژێرە',
                selected: isDayMode &&
                    selectedDay != todayYmd &&
                    selectedDay != yesterdayYmd,
                onTap: pickDay,
              ),
              const SizedBox(width: 8),
              _monthChip(
                label:
                    'هەموو (${finance['lifetime_deliveries'] ?? finance['total_deliveries'] ?? 0})',
                selected: !isDayMode && selectedMonth == 'all',
                onTap: () => onSelectMonth('all'),
              ),
              ...availableMonths.map((m) {
                final code = (m['month'] ?? '').toString();
                final label = (m['label'] ?? code).toString();
                final cnt = int.tryParse('${m['deliveries'] ?? 0}') ?? 0;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: _monthChip(
                    label: '$label ($cnt)',
                    selected: !isDayMode && selectedMonth == code,
                    onTap: () => onSelectMonth(code),
                  ),
                );
              }),
            ],
          ),
        ),
        if (isMonthLoading) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(minHeight: 2.5),
        ],
        const SizedBox(height: 12),

        // Unsettled Cash Card (Always live across unsettled orders)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF059669), Color(0xFF10B981)],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'کاشی وەرگیراو (چاوەڕوانی پاکتاو)',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _formatIqd(finance['cash_total_collected']),
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                '${finance['cash_total_count'] ?? 0} داواکاری کاش سفرنەکراو · ئەمڕۆ: ${_formatIqd(finance['cash_today_collected'])}',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 10.5,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Selected Month / Period KPIs
        Row(
          children: [
            Expanded(
              child: _profileStatBox(
                'داهاتی کرێ ($periodDeliveries کار)',
                _formatIqd(periodEarnings),
                const Color(0xFF2563EB),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _profileStatBox(
                'کاشی ماوە ($periodCashCount کار)',
                _formatIqd(periodCashCollected),
                const Color(0xFFF59E0B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Detailed Breakdown Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.getBackground(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.getBorder(context)),
          ),
          child: Column(
            children: [
              _profileRow('ماوەی هەڵبژێردراو', periodLabel),
              const SizedBox(height: 6),
              _profileRow(
                'دابەشبوونی کارەکان',
                [
                  'تاقیگە: $periodLabCount',
                  'دەرمانخانە: $periodPharmacyCount',
                  if (periodNursingCount > 0) 'پەرستاری: $periodNursingCount',
                ].join(' · '),
              ),
              if (!isDayMode) ...[
                const SizedBox(height: 6),
                _profileRow('ڕۆژە کارکراوەکان', '$activeDaysCount ڕۆژ'),
              ],
              const SizedBox(height: 6),
              _profileRow(
                'کارە کاشەکان',
                '$periodCashCount کار · کرێ: ${_formatIqd(periodCashFee)}',
              ),
              const SizedBox(height: 6),
              _profileRow(
                'کارە ئۆنلاینەکان',
                '$periodOnlineCount کار · کرێ: ${_formatIqd(periodOnlineFee)}',
              ),
              const SizedBox(height: 6),
              _profileRow(
                'داهاتی ئەمڕۆ (${finance['today_deliveries'] ?? 0} کار)',
                _formatIqd(finance['today_earnings']),
              ),
              const SizedBox(height: 6),
              _profileRow(
                'کۆی گشتی مێژوویی',
                '${finance['lifetime_deliveries'] ?? 0} کار · داهات: ${_formatIqd(finance['lifetime_earnings'])}',
              ),
              const SizedBox(height: 6),
              _profileRow(
                'دواین سفرکردنەوەی کاش',
                resetAt != null
                    ? intl.DateFormat('yyyy-MM-dd HH:mm').format(resetAt)
                    : 'هێشتا سفر نەکراوەتەوە',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (!isDayMode && dailyBreakdown.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.getBackground(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'تۆماری کارەکان بەپێی ڕۆژ',
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${dailyBreakdown.length} ڕۆژ',
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2563EB),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 14),
                ...dailyBreakdown.take(10).map((day) {
                  final dDate = (day['date'] ?? '').toString();
                  final dLabel = (day['label'] ?? dDate).toString();
                  final dCount = int.tryParse('${day['deliveries'] ?? 0}') ?? 0;
                  final dEarn = double.tryParse('${day['earnings'] ?? 0}') ?? 0;
                  final dCash = double.tryParse('${day['cash_collected'] ?? 0}') ?? 0;
                  return InkWell(
                    onTap: dDate.isEmpty ? null : () => onSelectDay(dDate),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dLabel,
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '$dCount کار${dCash > 0 ? ' · کاش: ${_formatIqd(dCash)}' : ''}',
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 10,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _formatIqd(dEarn),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF2563EB),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_left_rounded,
                            size: 16,
                            color: Color(0xFF94A3B8),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // PDF Export & Share Row
        Row(
          children: [
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: isExportingPdf
                    ? null
                    : () => onExportPdf(share: false),
                icon: isExportingPdf
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Iconsax.document_download, size: 18),
                label: const Text(
                  'سەیڤکردنی PDF',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: isExportingPdf
                    ? null
                    : () => onExportPdf(share: true),
                icon: const Icon(Iconsax.share, size: 17),
                label: const Text(
                  'ناردن',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF2563EB),
                  side: const BorderSide(color: Color(0xFF2563EB)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Reset Cash Only Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: isResetting ? null : onResetCash,
            icon: isResetting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Iconsax.refresh, size: 18),
            label: const Text(
              'سفرکردنەوەی پارەی کاش',
              style: TextStyle(
                fontFamily: 'Rabar',
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'تۆماری گەیاندنە تەواوبووەکان',
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${orders.length} گەیاندن',
              style: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 11.5,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (orders.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'هیچ گەیاندنێکی تەواوبوو لەم ماوەیەدا نییە',
                style: TextStyle(fontFamily: 'Rabar', color: Color(0xFF64748B)),
              ),
            ),
          )
        else
          ...orders.map((o) {
            final isCash = o['is_cash'] == true;
            final isCashSettled = isCash && o['is_settled'] == true;
            final isLab = o['is_lab'] == true;
            final deliveredAt = (o['delivered_at'] ?? '').toString().trim();
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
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
                      Expanded(
                        child: Text(
                          '${o['order_number'] ?? '#${o['id']}'} · ${o['patient_name'] ?? ''}',
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (isCashSettled
                                      ? Colors.grey
                                      : (isCash
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFF2563EB)))
                                  .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isCashSettled
                              ? 'کاش (سفرکراوە)'
                              : (isCash ? 'کاش' : 'ئۆنلاین'),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isCashSettled
                                ? Colors.grey.shade700
                                : (isCash
                                      ? const Color(0xFF059669)
                                      : const Color(0xFF2563EB)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        isLab ? 'نموونەی تاقیگە' : 'گەیاندنی دەرمان',
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 10.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (deliveredAt.isNotEmpty) ...[
                        const Text(
                          ' · ',
                          style: TextStyle(color: Color(0xFF94A3B8)),
                        ),
                        Text(
                          deliveredAt,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isCash
                            ? 'وەرگیراو: ${_formatIqd(o['total_price'])}'
                            : 'پسوڵە: ${_formatIqd(o['total_price'])}',
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                        ),
                      ),
                      Text(
                        'کرێ: ${_formatIqd(o['delivery_fee'])}',
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _monthChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF2563EB)
              : AppColors.getBackground(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : AppColors.getBorder(context),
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
    );
  }

  Widget _buildWebsiteProfileTab({
    required Map<String, dynamic> driver,
    required ScrollController scrollCtrl,
  }) {
    final skills = driver['clinical_skills'] is List
        ? List<String>.from(
            (driver['clinical_skills'] as List).map((e) => e.toString()),
          )
        : <String>[];
    final languages = driver['languages'] is List
        ? (driver['languages'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => '${e['language'] ?? ''}'.trim().isNotEmpty)
              .toList()
        : <Map<String, dynamic>>[];
    final workHistory = driver['work_history'] is List
        ? (driver['work_history'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where(
                (e) =>
                    '${e['place_name'] ?? ''}'.trim().isNotEmpty ||
                    '${e['location'] ?? ''}'.trim().isNotEmpty ||
                    '${e['role_or_period'] ?? ''}'.trim().isNotEmpty,
              )
              .toList()
        : <Map<String, dynamic>>[];
    final genderStr = _genderLabel(driver['gender']?.toString());
    final ageVal = int.tryParse('${driver['age'] ?? ''}') ?? 0;
    final neighborhoodStr = (driver['neighborhood'] ?? '').toString().trim();
    final eduStr = _educationLabel(driver['education_level']?.toString());
    final expYears = int.tryParse('${driver['experience_years'] ?? 0}') ?? 0;
    final shiftStr = _shiftLabel(driver['availability_shift']?.toString());
    final workDaysStr = _workDaysLabel(driver['work_days']?.toString());
    final areas = (driver['service_areas'] ?? '').toString().trim();
    final plate = (driver['plate_number'] ?? '').toString().trim();
    final hasPrivateCar = driver['has_private_car'] == true;
    final willingToTravel = driver['willing_to_travel'] != false;
    final rating = double.tryParse('${driver['rating'] ?? 5.0}') ?? 5.0;

    final docs = [
      (
        label: 'وێنەی کەسی',
        url: _resolveMediaUrl(
          driver['profile_photo_url'] ?? driver['avatar_url'],
        ),
        icon: Iconsax.user,
      ),
      (
        label: 'وێنەی ئۆتۆمبێل',
        url: _resolveMediaUrl(
          driver['vehicle_photo_url'] ?? driver['vehicle_photo_path'],
        ),
        icon: Iconsax.car,
      ),
      (
        label: 'ناسنامە / کارتی نیشتمانی',
        url: _resolveMediaUrl(
          driver['id_document_url'] ?? driver['id_document_path'],
        ),
        icon: Iconsax.personalcard,
      ),
      (
        label: 'بڕوانامە',
        url: _resolveMediaUrl(
          driver['certificate_url'] ?? driver['certificate_path'],
        ),
        icon: Iconsax.teacher,
      ),
      (
        label: 'مۆڵەتی لێخوڕین',
        url: _resolveMediaUrl(driver['license_url'] ?? driver['license_path']),
        icon: Iconsax.card,
      ),
      (
        label: 'سی ڤی (CV)',
        url: _resolveMediaUrl(driver['cv_url'] ?? driver['cv_path']),
        icon: Iconsax.document_text,
      ),
    ];
    final hasAnyDoc = docs.any((doc) => doc.url.isNotEmpty);

    return ListView(
      controller: scrollCtrl,
      padding: const EdgeInsets.all(16),
      children: [
        _profileSectionCard(
          title: 'زانیاری کەسی و تۆمارکردن',
          icon: Iconsax.user,
          color: const Color(0xFF2563EB),
          children: [
            _profileRow('ناوی تەواو', (driver['name'] ?? '-').toString()),
            const SizedBox(height: 7),
            _profileRow('ژمارەی مۆبایل', (driver['phone'] ?? '-').toString()),
            const SizedBox(height: 7),
            _profileRow('شار', (driver['city'] ?? 'هەولێر').toString()),
            if (neighborhoodStr.isNotEmpty) ...[
              const SizedBox(height: 7),
              _profileRow('گەڕەک', neighborhoodStr),
            ],
            if (ageVal > 0) ...[
              const SizedBox(height: 7),
              _profileRow('تەمەن', '$ageVal ساڵ'),
            ],
            if (genderStr != null) ...[
              const SizedBox(height: 7),
              _profileRow('ڕەگەز', genderStr),
            ],
            const SizedBox(height: 7),
            _profileRow(
              'دۆخی هەژمار',
              _statusLabel(driver['status']?.toString()),
            ),
            const SizedBox(height: 7),
            _profileRow('هەڵسەنگاندن', '${rating.toStringAsFixed(1)} ★'),
            if ((driver['created_at'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 7),
              _profileRow(
                'بەرواری تۆمارکردن',
                DateFormatUtils.formatLocalizedDateTime12(
                  driver['created_at'],
                  localeCode: Localizations.localeOf(context).languageCode,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _profileSectionCard(
          title: 'پسپۆڕی، بڕوانامە و ئەزموون',
          icon: Iconsax.teacher,
          color: const Color(0xFF7C3AED),
          children: [
            _profileRow(
              'ڕۆڵ / پسپۆڕی',
              _applicantRoleLabel(driver['applicant_role']?.toString()),
            ),
            const SizedBox(height: 7),
            _profileRow('ئاستی خوێندن / بڕوانامە', eduStr ?? 'دیاری نەکراوە'),
            const SizedBox(height: 7),
            _profileRow(
              'ساڵانی ئەزموون',
              expYears > 0 ? '$expYears ساڵ' : 'تازە / بێ ئەزموون',
            ),
            const SizedBox(height: 10),
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'شارەزاییە کردارییەکان:',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (skills.isEmpty)
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'هیچ شارەزاییەک دیاری نەکراوە',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              )
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: skills.map((sk) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Text(
                        _skillLabel(sk),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF065F46),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _profileSectionCard(
          title: 'زمانەکان و ئاستی زانین',
          icon: Iconsax.translate,
          color: const Color(0xFF0EA5E9),
          children: [
            if (languages.isEmpty)
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'هیچ زمانێک تۆمار نەکراوە',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              )
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: languages.map((lang) {
                    final langName = '${lang['language'] ?? ''}'.trim();
                    final lvlKey = '${lang['level'] ?? 'good'}'.toLowerCase();
                    final lvlLabel = _languageLevelLabel(lvlKey);
                    final Color badgeColor = lvlKey == 'native'
                        ? const Color(0xFF059669)
                        : (lvlKey == 'very_good'
                              ? const Color(0xFF2563EB)
                              : (lvlKey == 'good'
                                    ? const Color(0xFFD97706)
                                    : const Color(0xFF64748B)));
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: badgeColor.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        '$langName · $lvlLabel',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _profileSectionCard(
          title: 'ئەزموونی کار و شوێنەکانی پێشوو',
          icon: Iconsax.building,
          color: const Color(0xFFF59E0B),
          children: [
            if (workHistory.isEmpty)
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'هیچ شوێنێکی کارکردنی پێشوو تۆمار نەکراوە',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (var idx = 0; idx < workHistory.length; idx++) ...[
                    if (idx > 0) const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.getBackground(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.getBorder(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if ('${workHistory[idx]['place_name'] ?? ''}'
                              .trim()
                              .isNotEmpty)
                            Text(
                              '${workHistory[idx]['place_name']}',
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          if ('${workHistory[idx]['location'] ?? ''}'
                              .trim()
                              .isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(
                                  Iconsax.location,
                                  size: 12,
                                  color: Color(0xFF64748B),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${workHistory[idx]['location']}',
                                    style: const TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 11.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if ('${workHistory[idx]['role_or_period'] ?? ''}'
                              .trim()
                              .isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              '${workHistory[idx]['role_or_period']}',
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        _profileSectionCard(
          title: 'کات، ناوچە و ئامرازی گەیاندن',
          icon: Iconsax.car,
          color: const Color(0xFF059669),
          children: [
            _profileRow(
              'driver_profile_field_scope'.tr(),
              DriverProfileHelper.scopeLabel(driver),
            ),
            if ((driver['applicant_role']?.toString() ?? 'phlebotomist') ==
                'courier') ...[
              const SizedBox(height: 7),
              _profileRow(
                'ئامرازی گەیاندن',
                _vehicleLabel(driver['vehicle_type']?.toString()),
              ),
            ] else if (hasPrivateCar) ...[
              const SizedBox(height: 7),
              _profileRow('ئۆتۆمبێلی تایبەت', 'بەڵێ'),
            ],
            if (plate.isNotEmpty) ...[
              const SizedBox(height: 7),
              _profileRow('ژمارەی تابلۆ', plate),
            ],
            if (shiftStr != null) ...[
              const SizedBox(height: 7),
              _profileRow('شیفتی کارکردن', shiftStr),
            ],
            if (workDaysStr != null) ...[
              const SizedBox(height: 7),
              _profileRow('کارکردن لە کاتی پشوو', workDaysStr),
            ],
            if ((driver['work_city'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 7),
              _profileRow('شاری کارکردن', '${driver['work_city']}'),
            ],
            const SizedBox(height: 7),
            _profileRow(
              'شوێنی کارکردن',
              areas.isNotEmpty ? areas : 'دیاری نەکراوە',
            ),
            const SizedBox(height: 7),
            _profileRow(
              'ئامادەیی گەشت و سەردان',
              willingToTravel ? 'بەڵێ' : 'نەخێر',
            ),
          ],
        ),
        const SizedBox(height: 12),
        _profileSectionCard(
          title: 'بەڵگەنامە هاوپێچکراوەکانی وێبسایت',
          icon: Iconsax.folder_open,
          color: const Color(0xFFEA580C),
          children: [
            if (!hasAnyDoc)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'ئەم کارمەندە لە کاتی تۆمارکردن لە وێبسایت هیچ وێنە یان فایلێکی هاوپێچ نەکردووە.',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11,
                    color: AppColors.getTextSubtitle(context),
                  ),
                ),
              ),
            ...docs.map((doc) {
              final hasUrl = doc.url.isNotEmpty;
              final isImage = hasUrl && _isImageDocUrl(doc.url);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hasUrl
                        ? const Color(0xFFFDBA74)
                        : AppColors.getBorder(context),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          doc.icon,
                          size: 18,
                          color: hasUrl
                              ? const Color(0xFFEA580C)
                              : const Color(0xFF94A3B8),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            doc.label,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.getTextTitle(context),
                            ),
                          ),
                        ),
                        if (hasUrl)
                          TextButton.icon(
                            onPressed: () =>
                                _previewOrOpenDoc(doc.label, doc.url),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: const Color(0xFFFFF3EB),
                              foregroundColor: const Color(0xFFC2410C),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(Iconsax.eye, size: 14),
                            label: const Text(
                              'بینین',
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        else
                          const Text(
                            'هاوپێچ نەکراوە',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                      ],
                    ),
                    if (isImage) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _previewOrOpenDoc(doc.label, doc.url),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            height: 140,
                            color: AppColors.getBackground(context),
                            child: Image.network(
                              doc.url,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              loadingBuilder: (_, child, progress) {
                                if (progress == null) return child;
                                return const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                );
                              },
                              errorBuilder: (_, _, _) => Center(
                                child: TextButton.icon(
                                  onPressed: () => _openDocUrl(doc.url),
                                  icon: const Icon(Iconsax.export_1, size: 16),
                                  label: const Text(
                                    'کردنەوەی وێنە لە وێبگەڕ',
                                    style: TextStyle(
                                      fontFamily: 'Rabar',
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _profileSectionCard({
    required String title,
    required IconData icon,
    required Color color,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.getBackground(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getTextTitle(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _profileStatBox(String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 10.5,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 11.5,
            color: Color(0xFF64748B),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  AdminReportPayload _buildDriversPdfPayload() {
    final total = int.tryParse('${_meta['total'] ?? _drivers.length}') ?? _drivers.length;
    final online = int.tryParse('${_meta['online_count'] ?? 0}') ?? 0;
    final busy = int.tryParse('${_meta['busy_count'] ?? 0}') ?? 0;
    final pending = int.tryParse('${_meta['pending_count'] ?? 0}') ?? 0;
    final lang = Localizations.localeOf(context).languageCode;

    return AdminReportPayload(
      reportTitle: 'ڕاپۆرتی کارمەندانی گەیاندن (دلیڤەری)',
      reportSubtitle: 'لیستی شۆفێران و تیمی گەیاندن',
      fileNamePrefix: 'DeliveryStaff',
      accentColor: AdminReportPdfService.emerald,
      badgeLabel: 'دلیڤەری',
      localeCode: lang,
      filterNotes: [
        if (_dutyFilter != 'all') 'فلتەر: $_dutyFilter',
        if (_search.trim().isNotEmpty) 'گەڕان: ${_search.trim()}',
      ],
      kpis: [
        AdminPdfKpi(
          label: 'کۆی کارمەندان',
          value: '$total',
          caption: 'تۆمارکراو',
          color: AdminReportPdfService.emerald,
        ),
        AdminPdfKpi(
          label: 'ئامادە (لە هێڵ)',
          value: '$online',
          caption: 'بەردەست',
          color: AdminReportPdfService.blue,
        ),
        AdminPdfKpi(
          label: 'لە گەیاندن',
          value: '$busy',
          caption: 'ئەرکی ئێستا',
          color: AdminReportPdfService.indigo,
        ),
        AdminPdfKpi(
          label: 'چاوەڕێکراو',
          value: '$pending',
          caption: 'پەسەندکردن',
          color: AdminReportPdfService.amber,
        ),
      ],
      sections: [
        AdminPdfSection(
          title: 'لیستی وردی کارمەندانی گەیاندن',
          emptyMessage: 'هیچ کارمەندێکی گەیاندن نەدۆزرایەوە',
          columns: const [
            AdminPdfColumn(header: 'ناو', flex: 1.9),
            AdminPdfColumn(header: 'مۆبایل', flex: 1.3),
            AdminPdfColumn(header: 'شار / ناوچە', flex: 1.4),
            AdminPdfColumn(header: 'ئەرک / ڕۆڵ', flex: 1.4),
            AdminPdfColumn(header: 'ئەرکەکان', flex: 0.9),
            AdminPdfColumn(header: 'داهات', flex: 1.2),
            AdminPdfColumn(header: 'دۆخ', flex: 1.1),
          ],
          rows: _drivers.map((raw) {
            final d = raw is Map ? raw : const {};
            final st = (d['status'] ?? 'approved').toString();
            final duty = (d['duty_status'] ?? 'offline').toString();
            final cityParts = [
              if ((d['city'] ?? '').toString().trim().isNotEmpty) '${d['city']}',
              if ((d['neighborhood'] ?? '').toString().trim().isNotEmpty) '${d['neighborhood']}',
            ].join(' - ');
            final statusColor = st == 'pending'
                ? AdminReportPdfService.amber
                : (st == 'blocked' || st == 'rejected'
                    ? AdminReportPdfService.red
                    : (duty == 'available'
                        ? AdminReportPdfService.emerald
                        : (duty == 'busy'
                            ? AdminReportPdfService.blue
                            : AdminReportPdfService.slate)));
            return [
              AdminPdfCell(AdminReportPdfService.clean(d['name']), bold: true),
              AdminPdfCell(AdminReportPdfService.clean(d['phone'])),
              AdminPdfCell(AdminReportPdfService.clean(cityParts)),
              AdminPdfCell(_applicantRoleLabel(d['applicant_role']?.toString())),
              AdminPdfCell('${d['completed_deliveries'] ?? 0}'),
              AdminPdfCell(AdminReportPdfService.formatIqd(d['total_earnings'])),
              AdminPdfCell(_dutyLabel(duty, st), bold: true, color: statusColor),
            ];
          }).toList(),
        ),
      ],
    );
  }
}
