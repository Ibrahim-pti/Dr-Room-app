import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' as intl;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/driver_earnings_pdf_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/utils/driver_profile_helper.dart';
import '../../core/utils/erbil_map_service.dart';
import '../../core/utils/image_compress_helper.dart';
import '../../core/utils/live_route_service.dart';
import '../../core/utils/time_format_utils.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../main.dart';
import '../orders/widgets/visit_report_summary_card.dart';
import 'visit_report_form_sheet.dart';

class DriverDashboardShell extends StatefulWidget {
  const DriverDashboardShell({super.key});

  @override
  State<DriverDashboardShell> createState() => _DriverDashboardShellState();
}

class _DriverDashboardShellState extends State<DriverDashboardShell> {
  int _tabIndex = 0; // 0: Tasks, 1: Live Map, 2: Earnings, 3: Profile
  int _orderSubTab = 0; // 0: Active, 1: Available Pool, 2: Completed
  int _earningsFilter = 0; // 0: All, 1: Cash, 2: Online
  String? _selectedEarningsMonth;
  String? _selectedEarningsDay; // YYYY-MM-DD when in daily mode
  String _earningsPeriodMode = 'month'; // 'day' | 'month' | 'all'
  bool _showAllDaysInMonth = false;
  bool _isMonthLoading = false;
  bool _isExportingPdf = false;

  bool _isLoading = true;
  bool _isDutyLoading = false;
  String? _error;
  String? _busyOrderId;
  int _unreadNotifications = 0;

  Map<String, dynamic> _driver = {};
  Map<String, dynamic> _stats = {};
  List<dynamic> _activeOrders = [];
  List<dynamic> _availableOrders = [];
  List<dynamic> _completedOrders = [];

  bool _scheduleLoading = false;
  bool _isOnShiftNow = true;
  int _scheduleDayIdx = 0;
  List<Map<String, dynamic>> _driverWeek = [];
  List<Map<String, dynamic>> _driverAvailability = [];
  List<Map<String, dynamic>> _driverUpcoming = [];
  List<Map<String, dynamic>> _driverLeaves = [];

  Timer? _refreshTimer;
  Timer? _gpsTimer;
  StreamSubscription<Position>? _positionSub;
  double? _lastLat;
  double? _lastLng;
  double? _lastUploadedLat;
  double? _lastUploadedLng;
  double _lastHeading = 0.0;
  double _lastSpeedMps = 0.0;
  DateTime? _lastGpsSentAt;
  String? _gpsStatusMessage;
  bool _locationPermissionGranted = false;
  bool _followDriver = true;
  bool _hasInitialFitted = false;
  GoogleMapController? _mapController;

  LiveRouteResult? _activeRoute;
  List<LatLng> _secondaryRoutePoints = const [];
  String? _routeCacheSignature;
  BitmapDescriptor? _courierIcon;
  BitmapDescriptor? _pickupIcon;
  BitmapDescriptor? _patientIcon;

  @override
  void initState() {
    super.initState();
    _initMapIcons();
    _ensureLocationAndFetch();
    _loadDashboard();
    _loadDriverSchedule();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _loadDashboard(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _gpsTimer?.cancel();
    _positionSub?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _initMapIcons() async {
    final icons = await Future.wait([
      LiveRouteService.getCourierMarker(primary: const Color(0xFF2563EB)),
      LiveRouteService.getTargetMarker(color: const Color(0xFFF59E0B), isPickup: true),
      LiveRouteService.getTargetMarker(color: const Color(0xFF10B981), isPickup: false),
    ]);
    if (!mounted) return;
    setState(() {
      _courierIcon = icons[0];
      _pickupIcon = icons[1];
      _patientIcon = icons[2];
    });
  }

  Future<void> _loadDashboard({
    bool silent = false,
    String? month,
    String? day,
    bool clearDay = false,
  }) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final activeDay = clearDay ? null : (day ?? _selectedEarningsDay);
      final activeMonth = month ?? _selectedEarningsMonth;
      final params = <String>[];
      if (activeDay != null && activeDay.isNotEmpty) {
        params.add('day=$activeDay');
      }
      if (activeMonth != null && activeMonth.isNotEmpty) {
        params.add('month=$activeMonth');
      }
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';
      final res = await ApiClient.get('/driver/dashboard$query');
      if (!mounted) return;

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] ?? {};
        final driverMap = Map<String, dynamic>.from(data['driver'] ?? {});
        final statsMap = Map<String, dynamic>.from(data['stats'] ?? {});
        final duty = (driverMap['duty_status'] ?? 'offline').toString();

        setState(() {
          _driver = driverMap;
          _stats = statsMap;
          _selectedEarningsMonth =
              month ?? statsMap['selected_month']?.toString() ?? _selectedEarningsMonth;
          if (clearDay) {
            _selectedEarningsDay = null;
          } else if (day != null) {
            _selectedEarningsDay = day;
          } else if (statsMap.containsKey('selected_day')) {
            _selectedEarningsDay = statsMap['selected_day']?.toString();
          }
          if (_selectedEarningsDay != null && _selectedEarningsDay!.isNotEmpty) {
            _earningsPeriodMode = 'day';
          } else if (_selectedEarningsMonth == 'all') {
            _earningsPeriodMode = 'all';
          } else if (_earningsPeriodMode == 'day') {
            _earningsPeriodMode = 'month';
          }
          _unreadNotifications =
              int.tryParse('${_stats['unread_notifications'] ?? 0}') ?? 0;
          _activeOrders = List<dynamic>.from(data['active_orders'] ?? []);
          _availableOrders = List<dynamic>.from(data['available_orders'] ?? []);
          _completedOrders = List<dynamic>.from(data['completed_orders'] ?? []);
          if (_lastLat == null &&
              _lastLng == null &&
              driverMap['current_lat'] != null &&
              driverMap['current_lng'] != null) {
            _lastLat = double.tryParse(driverMap['current_lat'].toString());
            _lastLng = double.tryParse(driverMap['current_lng'].toString());
          }
          _isLoading = false;
          _isMonthLoading = false;
        });

        _syncGpsTimerForDuty(duty);
        _refreshActiveRoute();
      } else if (!silent) {
        setState(() {
          _error = 'کێشە لە بارکردنی زانیاری کارمەندی گەیاندن ڕوویدا';
          _isLoading = false;
          _isMonthLoading = false;
        });
      } else {
        setState(() => _isMonthLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (!silent) {
            _error = 'کێشەی پەیوەندی بە سێرڤەر: $e';
            _isLoading = false;
          }
          _isMonthLoading = false;
        });
      }
    }
  }

  Future<void> _loadDriverSchedule() async {
    setState(() => _scheduleLoading = true);
    try {
      final res = await ApiClient.get('/driver/schedule');
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] as Map<String, dynamic>? ?? {};
        setState(() {
          _isOnShiftNow = data['is_on_shift_now'] != false;
          _driverWeek = (data['week'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _driverAvailability = (data['availability'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _driverUpcoming = (data['upcoming'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _driverLeaves = (data['leave_requests'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          if (_scheduleDayIdx >= _driverAvailability.length) {
            _scheduleDayIdx = 0;
          }
          _scheduleLoading = false;
        });
      } else {
        setState(() => _scheduleLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _scheduleLoading = false);
    }
  }

  Future<bool> _ensureLocationPermission() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      if (mounted) {
        setState(() {
          _locationPermissionGranted = false;
          _gpsStatusMessage = 'تکایە GPSـی مۆبایلەکەت هەڵبکە';
        });
      }
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (mounted) {
        setState(() {
          _locationPermissionGranted = false;
          _gpsStatusMessage = 'دەسەڵاتی شوێن (Location) پێویستە';
        });
      }
      return false;
    }

    if (!_locationPermissionGranted && mounted) {
      setState(() {
        _locationPermissionGranted = true;
        _gpsStatusMessage = null;
      });
    } else {
      _locationPermissionGranted = true;
    }
    return true;
  }

  Future<void> _ensureLocationAndFetch() async {
    final ok = await _ensureLocationPermission();
    if (!ok || !mounted) return;

    if (_lastLat == null || _lastLng == null) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && mounted) {
          _onPositionUpdate(last, uploadToServer: false);
        }
      } catch (_) {}
    }

    await _sendCurrentGps();
  }

  void _syncGpsTimerForDuty(String duty) {
    final shouldTrack = duty == 'available' || duty == 'busy';
    if (shouldTrack) {
      _startPositionStream();
      if (_gpsTimer == null || !_gpsTimer!.isActive) {
        _sendCurrentGps();
        _gpsTimer = Timer.periodic(const Duration(seconds: 3), (_) {
          if (mounted) _sendCurrentGps();
        });
      }
    } else {
      _positionSub?.cancel();
      _positionSub = null;
      _gpsTimer?.cancel();
      _gpsTimer = null;
    }
  }

  Future<void> _startPositionStream() async {
    if (_positionSub != null) return;
    final ok = await _ensureLocationPermission();
    if (!ok || !mounted) return;

    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
      ),
    ).listen(
      (pos) {
        if (!mounted) return;
        _onPositionUpdate(pos, uploadToServer: true);
      },
      onError: (_) {},
    );
  }

  Future<void> _onPositionUpdate(
    Position pos, {
    bool uploadToServer = true,
  }) async {
    final prev = (_lastLat != null && _lastLng != null)
        ? LatLng(_lastLat!, _lastLng!)
        : null;
    final next = LatLng(pos.latitude, pos.longitude);

    double heading = _lastHeading;
    if (pos.heading >= 0 && pos.speed > 0.6) {
      heading = pos.heading;
    } else if (prev != null &&
        Geolocator.distanceBetween(
              prev.latitude,
              prev.longitude,
              next.latitude,
              next.longitude,
            ) >=
            5.0) {
      heading = LiveRouteService.calculateBearing(prev, next);
    }

    if (!mounted) return;
    setState(() {
      _lastLat = pos.latitude;
      _lastLng = pos.longitude;
      _lastHeading = heading;
      _lastSpeedMps = pos.speed;
      _gpsStatusMessage = null;
      _locationPermissionGranted = true;
    });

    if (_tabIndex == 1 && _mapController != null) {
      if (!_hasInitialFitted) {
        _hasInitialFitted = true;
        _fitLiveRouteCamera();
      } else if (_followDriver) {
        _mapController!.animateCamera(CameraUpdate.newLatLng(next));
      }
    }

    _refreshActiveRoute();

    if (!uploadToServer) return;

    final now = DateTime.now();
    final elapsedSec = _lastGpsSentAt != null
        ? now.difference(_lastGpsSentAt!).inSeconds
        : 999;
    final movedSinceUpload = (_lastUploadedLat != null && _lastUploadedLng != null)
        ? Geolocator.distanceBetween(
            _lastUploadedLat!,
            _lastUploadedLng!,
            pos.latitude,
            pos.longitude,
          )
        : 999.0;

    if (elapsedSec >= 3 || movedSinceUpload >= 5.0) {
      await _uploadLocationToServer(pos);
    }
  }

  Future<void> _uploadLocationToServer(Position pos) async {
    try {
      final res = await ApiClient.post(
        '/driver/location',
        body: {
          'lat': pos.latitude,
          'lng': pos.longitude,
          'speed': pos.speed,
          'heading': pos.heading >= 0 ? pos.heading : _lastHeading,
        },
      );

      if (!mounted) return;
      if (res.statusCode == 200) {
        _lastUploadedLat = pos.latitude;
        _lastUploadedLng = pos.longitude;
        _lastGpsSentAt = DateTime.now();

        final decoded = jsonDecode(res.body);
        final autoUpdates = decoded is Map ? decoded['auto_updates'] : null;
        if (autoUpdates is List && autoUpdates.isNotEmpty) {
          final first = autoUpdates.first;
          final toStage = first is Map ? first['to']?.toString() : null;
          if (toStage != null) {
            final label = _deliveryStageLabel(toStage, false);
            _toast('دۆخ خۆکارانە نوێکرایەوە: $label 📍');
          }
          await _loadDashboard(silent: true);
        }
      }
    } catch (_) {
      // Non-fatal; retry on next tick
    }
  }

  Future<void> _sendCurrentGps() async {
    try {
      final ok = await _ensureLocationPermission();
      if (!ok || !mounted) return;

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 8),
        ),
      );

      await _onPositionUpdate(pos, uploadToServer: false);
      await _uploadLocationToServer(pos);
    } catch (_) {
      // Non-fatal; retry on next tick
    }
  }

  dynamic _resolvePrimaryOrder() {
    if (_activeOrders.isEmpty) return null;
    for (final o in _activeOrders) {
      final s = (o['delivery_status'] ?? '').toString();
      if (s == 'on_the_way' || s == 'arrived' || s == 'picked_up') {
        return o;
      }
    }
    for (final o in _activeOrders) {
      if ((o['delivery_status'] ?? '').toString() == 'accepted') {
        return o;
      }
    }
    return _activeOrders.first;
  }

  LatLng? _validLatLng(dynamic latRaw, dynamic lngRaw) {
    final lat = double.tryParse('${latRaw ?? ''}');
    final lng = double.tryParse('${lngRaw ?? ''}');
    if (lat == null || lng == null || (lat == 0.0 && lng == 0.0)) {
      return null;
    }
    return LatLng(lat, lng);
  }

  ({
    LatLng? primaryTarget,
    String targetLabel,
    String targetAddress,
    String targetPhone,
    LatLng? secondaryTarget,
  }) _resolveNavigationTarget(dynamic order) {
    if (order == null) {
      return (
        primaryTarget: null,
        targetLabel: '',
        targetAddress: '',
        targetPhone: '',
        secondaryTarget: null,
      );
    }

    final stage = (order['delivery_status'] ?? 'assigned').toString();
    final isLab = order['is_lab'] == true;
    final isNursing = order['is_nursing'] == true;
    final pk = order['pickup'] is Map ? order['pickup'] as Map : {};
    final pt = order['patient'] is Map ? order['patient'] as Map : {};

    final pkPos = _validLatLng(pk['lat'], pk['lng']);
    final ptPos = _validLatLng(pt['lat'], pt['lng']);

    if (isNursing) {
      return (
        primaryTarget: ptPos ?? pkPos,
        targetLabel: (pt['name'] ?? 'نەخۆش').toString(),
        targetAddress: (pt['address'] ?? '').toString(),
        targetPhone: (pt['phone'] ?? '').toString(),
        secondaryTarget: null,
      );
    }

    if (isLab) {
      final alreadyCollected = order['driver_picked_up_at'] != null;
      if (alreadyCollected && pkPos != null) {
        return (
          primaryTarget: pkPos,
          targetLabel: (pk['name'] ?? 'تاقیگە').toString(),
          targetAddress: (pk['address'] ?? '').toString(),
          targetPhone: (pk['phone'] ?? '').toString(),
          secondaryTarget: null,
        );
      }
      return (
        primaryTarget: ptPos ?? pkPos,
        targetLabel: (pt['name'] ?? 'ماڵی نەخۆش').toString(),
        targetAddress: (pt['address'] ?? '').toString(),
        targetPhone: (pt['phone'] ?? '').toString(),
        secondaryTarget: pkPos,
      );
    }

    if ((stage == 'assigned' || stage == 'accepted') && pkPos != null) {
      return (
        primaryTarget: pkPos,
        targetLabel: (pk['name'] ?? 'دەرمانخانە').toString(),
        targetAddress: (pk['address'] ?? '').toString(),
        targetPhone: (pk['phone'] ?? '').toString(),
        secondaryTarget: ptPos,
      );
    }

    return (
      primaryTarget: ptPos ?? pkPos,
      targetLabel: (pt['name'] ?? 'نەخۆش').toString(),
      targetAddress: (pt['address'] ?? '').toString(),
      targetPhone: (pt['phone'] ?? '').toString(),
      secondaryTarget: null,
    );
  }

  Future<void> _refreshActiveRoute() async {
    if (_lastLat == null || _lastLng == null) return;
    final order = _resolvePrimaryOrder();
    if (order == null) {
      if (_activeRoute != null || _secondaryRoutePoints.isNotEmpty) {
        setState(() {
          _activeRoute = null;
          _secondaryRoutePoints = const [];
          _routeCacheSignature = null;
        });
      }
      return;
    }

    final origin = LatLng(_lastLat!, _lastLng!);
    final nav = _resolveNavigationTarget(order);
    if (nav.primaryTarget == null) return;

    final sig =
        '${order['id']}_${order['delivery_status']}_${origin.latitude.toStringAsFixed(3)}_${origin.longitude.toStringAsFixed(3)}_${nav.primaryTarget!.latitude.toStringAsFixed(4)}';
    if (sig == _routeCacheSignature && _activeRoute != null) {
      // Keep starting vertex glued smoothly to live driver coordinate
      setState(() {
        _activeRoute = LiveRouteResult(
          points: [origin, ..._activeRoute!.points.skip(1)],
          distanceMeters: Geolocator.distanceBetween(
            origin.latitude,
            origin.longitude,
            nav.primaryTarget!.latitude,
            nav.primaryTarget!.longitude,
          ),
          durationSeconds: _activeRoute!.durationSeconds,
          isRoadRoute: _activeRoute!.isRoadRoute,
        );
      });
      return;
    }

    _routeCacheSignature = sig;
    final primary = await LiveRouteService.fetchRoute(origin, nav.primaryTarget!);
    List<LatLng> secondary = const [];
    if (nav.secondaryTarget != null) {
      final secRes = await LiveRouteService.fetchRoute(
        nav.primaryTarget!,
        nav.secondaryTarget!,
      );
      secondary = secRes.points;
    }

    if (!mounted) return;
    setState(() {
      _activeRoute = primary;
      _secondaryRoutePoints = secondary;
    });
  }

  Future<void> _fitLiveRouteCamera({dynamic focusOrder}) async {
    final ctrl = _mapController;
    if (ctrl == null) return;

    final order = focusOrder ?? _resolvePrimaryOrder();
    final nav = _resolveNavigationTarget(order);
    final driverPos = _validLatLng(_lastLat, _lastLng);

    final pts = <LatLng>[];
    if (nav.primaryTarget != null) {
      pts.add(nav.primaryTarget!);
      if (nav.secondaryTarget != null) {
        final secGap = Geolocator.distanceBetween(
          nav.primaryTarget!.latitude,
          nav.primaryTarget!.longitude,
          nav.secondaryTarget!.latitude,
          nav.secondaryTarget!.longitude,
        );
        if (secGap < 150000) {
          pts.add(nav.secondaryTarget!);
        }
      }
      if (driverPos != null) {
        final driverGap = Geolocator.distanceBetween(
          driverPos.latitude,
          driverPos.longitude,
          nav.primaryTarget!.latitude,
          nav.primaryTarget!.longitude,
        );
        if (driverGap < 150000) {
          pts.add(driverPos);
        }
      }
    } else if (driverPos != null) {
      pts.add(driverPos);
    }

    if (pts.isEmpty) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(ErbilMapService.erbilCenter, 13.5),
      );
      return;
    }
    if (pts.length == 1) {
      await ctrl.animateCamera(CameraUpdate.newLatLngZoom(pts.first, 15.8));
      return;
    }
    await ctrl.animateCamera(
      CameraUpdate.newLatLngBounds(LiveRouteService.buildBounds(pts), 75),
    );
  }

  Future<void> _toggleDuty(bool goOnline) async {
    if (_isDutyLoading) return;
    setState(() => _isDutyLoading = true);

    try {
      final nextDuty = goOnline ? 'available' : 'offline';
      final res = await ApiClient.post(
        '/driver/duty',
        body: {'duty_status': nextDuty},
      );
      if (!mounted) return;

      final body = jsonDecode(res.body);
      if (res.statusCode == 200) {
        _toast(body['message']?.toString() ?? 'دۆخی کارکردن گۆڕدرا');
        await _loadDashboard(silent: true);
        if (goOnline) {
          _sendCurrentGps();
        }
      } else {
        _toast(
          body['message']?.toString() ?? 'نەتوانرا دۆخ بگۆڕدرێت',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) _toast('$e', isError: true);
    } finally {
      if (mounted) setState(() => _isDutyLoading = false);
    }
  }

  Future<void> _claimOrder(dynamic order) async {
    final id = order['id'].toString();
    setState(() => _busyOrderId = id);
    try {
      if ((_driver['duty_status'] ?? 'offline').toString() == 'offline') {
        final dutyRes = await ApiClient.post(
          '/driver/duty',
          body: {'duty_status': 'available'},
        );
        if (!mounted) return;
        if (dutyRes.statusCode != 200) {
          final dutyBody = jsonDecode(dutyRes.body);
          _toast(
            dutyBody['message']?.toString() ?? 'نەتوانرا دۆخ بگۆڕدرێت بۆ ئۆنلاین',
            isError: true,
          );
          return;
        }
        setState(() => _driver['duty_status'] = 'available');
      }

      final res = await ApiClient.post('/driver/orders/$id/claim');
      if (!mounted) return;
      final body = jsonDecode(res.body);
      if (res.statusCode == 200) {
        final claimedOrder =
            (body is Map && body['order'] is Map) ? body['order'] : order;
        _toast(body['message']?.toString() ?? 'داواکاری وەرگیرا');
        setState(() {
          _availableOrders.removeWhere((o) => o['id'].toString() == id);
          _activeOrders.removeWhere((o) => o['id'].toString() == id);
          _activeOrders.insert(0, claimedOrder);
          _orderSubTab = 0;
          _tabIndex = 1;
          _followDriver = false;
          _hasInitialFitted = false;
          _routeCacheSignature = null;
        });
        await _loadDashboard(silent: true);
        _syncGpsTimerForDuty('busy');
        _sendCurrentGps();
        await _refreshActiveRoute();
        if (mounted) {
          await _fitLiveRouteCamera(focusOrder: claimedOrder);
        }
      } else {
        _toast(
          body['message']?.toString() ?? 'داواکاری بەردەست نەماوە',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) _toast('$e', isError: true);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  Future<void> _replyToOrder(dynamic order) async {
    final id = order['id'].toString();
    final ctrl = TextEditingController(
      text: (order['staff_reply'] ?? '').toString(),
    );
    final submitted = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'nursing_staff_reply_section_title'.tr(),
          style: const TextStyle(
            fontFamily: 'Rabar',
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          autofocus: true,
          style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
          decoration: InputDecoration(
            hintText: 'nursing_staff_reply_hint'.tr(),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(
              'cancel'.tr(),
              style: const TextStyle(fontFamily: 'Rabar'),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(dCtx, text);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'nursing_staff_reply_send'.tr(),
              style: const TextStyle(
                fontFamily: 'Rabar',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (submitted == null || submitted.isEmpty || !mounted) return;
    setState(() => _busyOrderId = id);
    try {
      final res = await ApiClient.post(
        '/driver/orders/$id/reply',
        body: {'staff_reply': submitted},
      );
      if (!mounted) return;
      final body = jsonDecode(res.body);
      if (res.statusCode == 200) {
        _toast(
          body['message']?.toString() ?? 'nursing_staff_reply_sent_ok'.tr(),
        );
        await _loadDashboard(silent: true);
      } else {
        _toast(
          body['message']?.toString() ?? 'error_occurred'.tr(),
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) _toast('$e', isError: true);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  Future<void> _advanceOrderStatus(
    dynamic order,
    String nextStatus, {
    bool confirm = false,
  }) async {
    final id = order['id'].toString();
    final isNursing = order['is_nursing'] == true;

    // Require Visit Report & Vitals modal before marking a home nursing visit Completed
    if (nextStatus == 'delivered' && isNursing) {
      final orderMap = Map<String, dynamic>.from(order as Map);
      await VisitReportFormSheet.show(
        context,
        order: orderMap,
        onSubmitted: () {
          if (mounted) {
            _toast('visit_report_saved_ok'.tr());
            _loadDashboard(silent: false);
          }
        },
      );
      return;
    }

    if (confirm) {
      final paymentMethod = (order['payment_method'] ?? '').toString();
      final totalStr = _formatIqd(order['total_price']);
      final isNursing = order['is_nursing'] == true;
      final isCash =
          paymentMethod.toLowerCase().contains('cash') ||
          paymentMethod.contains('کاش');
      final approved = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            nextStatus == 'rejected'
                ? 'ڕەتکردنەوەی داواکاری'
                : 'دڵنیابوونەوە لە تەواوکردن',
            style: const TextStyle(
              fontFamily: 'Rabar',
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            nextStatus == 'rejected'
                ? 'دڵنیایت لە گەڕاندنەوەی داواکاری #$id بۆ لیستەکە؟'
                : isNursing
                    ? (isCash
                          ? 'ئایا خزمەتگوزاری پەرستاری #$id تەواو کرا و بڕی $totalStr بە کاش وەرگیرا؟'
                          : 'ئایا خزمەتگوزاری پەرستاری #$id بە سەرکەوتوویی تەواو کرا؟')
                    : (isCash
                          ? 'ئایا داواکاری #$id ڕادەستکرا و بڕی $totalStr بە کاش وەرگیرا؟'
                          : 'ئایا داواکاری #$id بە سەرکەوتوویی ڕادەستکرا؟'),
            style: const TextStyle(fontFamily: 'Rabar', fontSize: 13.5),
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
                backgroundColor: nextStatus == 'rejected'
                    ? const Color(0xFFEF4444)
                    : const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                nextStatus == 'rejected'
                    ? 'بەڵێ، ڕەتی بکەرەوە'
                    : (isNursing ? 'بەڵێ، تەواو کرا' : 'بەڵێ، ڕادەستکرا'),
                style: const TextStyle(
                  fontFamily: 'Rabar',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
    }

    setState(() => _busyOrderId = id);
    try {
      final res = await ApiClient.post(
        '/driver/orders/$id/status',
        body: {'delivery_status': nextStatus},
      );
      if (!mounted) return;
      final body = jsonDecode(res.body);
      if (res.statusCode == 200) {
        _toast(body['message']?.toString() ?? 'دۆخەکە نوێکرایەوە');
        final updatedOrder =
            (body is Map && body['order'] is Map) ? body['order'] : order;
        if (nextStatus == 'accepted' && mounted) {
          setState(() {
            _tabIndex = 1;
            _followDriver = false;
            _hasInitialFitted = false;
            _routeCacheSignature = null;
          });
        }
        await _loadDashboard(silent: true);
        if (nextStatus == 'accepted' && mounted) {
          await _refreshActiveRoute();
          await _fitLiveRouteCamera(focusOrder: updatedOrder);
        }
      } else {
        _toast(
          body['message']?.toString() ?? 'نوێکردنەوە سەرکەوتوو نەبوو',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) _toast('$e', isError: true);
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  String _normalizePhoneDigits(String input) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return out.replaceAll(RegExp(r'[^0-9+]'), '');
  }

  Future<void> _callPhone(String? raw) async {
    final phone = (raw ?? '').trim();
    if (phone.isEmpty) {
      _toast('ژمارەی مۆبایل بەردەست نییە', isError: true);
      return;
    }
    final clean = _normalizePhoneDigits(phone);
    if (clean.isEmpty) {
      _toast('ژمارەی مۆبایل دروست نییە', isError: true);
      return;
    }
    final uri = Uri(scheme: 'tel', path: clean);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _toast('نەتوانرا پەیوەندی بکرێت', isError: true);
      }
    } catch (_) {
      if (mounted) {
        _toast('نەتوانرا پەیوەندی بکرێت', isError: true);
      }
    }
  }

  Future<void> _logout() async {
    try {
      await ApiClient.post('/driver/duty', body: {'duty_status': 'offline'});
    } catch (_) {}
    try {
      await ApiClient.post('/logout');
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AppFlow()),
      (_) => false,
    );
  }

  Future<void> _openNotificationsSheet() async {
    try {
      await ApiClient.post('/notifications/mark-read');
      if (mounted) setState(() => _unreadNotifications = 0);
    } catch (_) {}

    if (!mounted) return;
    showAppModalBottomSheet(
      context: context,
      builder: (ctx) {
        return Container(
          height: AppInsets.sheetMaxHeight(ctx, ratio: 0.68),
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            AppInsets.bottomBarClearance(ctx, extra: 20),
          ),
          decoration: BoxDecoration(
            color: AppColors.getSurface(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'ئاگادارییەکان',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 16),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: () async {
                    final res = await ApiClient.get('/notifications');
                    if (res.statusCode == 200) {
                      final decoded = jsonDecode(res.body);
                      if (decoded is List) return decoded;
                      if (decoded is Map && decoded['data'] is List) {
                        return List<dynamic>.from(decoded['data']);
                      }
                    }
                    return <dynamic>[];
                  }(),
                  builder: (_, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final list = snap.data ?? [];
                    if (list.isEmpty) {
                      return const Center(
                        child: Text(
                          'هیچ ئاگادارییەک نییە',
                          style: TextStyle(fontFamily: 'Rabar'),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final n = list[i] is Map
                            ? Map<String, dynamic>.from(list[i] as Map)
                            : <String, dynamic>{};
                        final type = '${n['type'] ?? ''}'.toLowerCase();
                        final data = n['data'] is Map ? n['data'] as Map : const {};
                        final isTaskNotif = type == 'driver_offer' ||
                            type == 'driver_assignment' ||
                            type == 'nurse_pool_order' ||
                            data['order_id'] != null ||
                            RegExp(r'#\d+').hasMatch('${n['title'] ?? ''} ${n['message'] ?? ''}');
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.pop(ctx);
                            if (isTaskNotif && mounted) {
                              setState(() {
                                _tabIndex = 0;
                                if (type == 'driver_offer' || type == 'nurse_pool_order') {
                                  _orderSubTab = 1;
                                }
                              });
                              _loadDashboard(silent: true);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.getBackground(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.getBorder(context),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (n['title'] ?? 'ئاگاداری').toString(),
                                  style: const TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  (n['message'] ?? '').toString(),
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 12,
                                    color: AppColors.getTextSubtitle(context),
                                  ),
                                ),
                                if (isTaskNotif) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Iconsax.truck, size: 14, color: AppColors.primary),
                                      const SizedBox(width: 5),
                                      Text(
                                        'بینینی ئەرک',
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      Icon(Icons.arrow_forward_ios_rounded, size: 11, color: AppColors.primary),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontFamily: 'Rabar')),
        backgroundColor: isError
            ? const Color(0xFFEF4444)
            : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  String _formatIqd(dynamic v) {
    final d = double.tryParse(v?.toString() ?? '0') ?? 0;
    return '${intl.NumberFormat('#,###').format(d)} د.ع';
  }

  String _vehicleLabel(String? v) => switch (v) {
    'car' => 'ئۆتۆمبێل',
    'refrigerated_van' => 'ساردکەرەوەی تاقیگە',
    _ => 'ماتۆڕسکیل',
  };

  String _deliveryStageLabel(
    String? s,
    bool isLab, {
    bool isNursing = false,
  }) => switch (s) {
    'assigned' => 'دیاریکراوە بۆت',
    'accepted' => 'قبوڵکراوە',
    'picked_up' =>
      isLab
          ? 'نموونە وەرگیرا'
          : (isNursing ? 'ئامادەکاری' : 'لە دەرمانخانە وەرگیرا'),
    'on_the_way' => isNursing ? 'بەرەو لای نەخۆش' : 'لە ڕێگادایە',
    'arrived' => isNursing ? 'گەیشتە لای نەخۆش' : 'گەیشتە شوێنەکە',
    'delivered' =>
      isLab ? 'ڕادەستی تاقیگە کرا' : (isNursing ? 'تەواوکرا' : 'ڕادەستکرا'),
    _ => 'چاوەڕوان',
  };

  void _showPrescriptionPreview(String rawUrl) {
    final provider = ApiClient.getImageProvider(rawUrl);
    if (provider == null) return;
    showDialog<void>(
      context: context,
      builder: (dCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image(image: provider, fit: BoxFit.contain),
              ),
            ),
            IconButton(
              icon: const CircleAvatar(
                backgroundColor: Colors.black54,
                child: Icon(Icons.close, color: Colors.white, size: 20),
              ),
              onPressed: () => Navigator.pop(dCtx),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final duty = (_driver['duty_status'] ?? 'offline').toString();
    final isOnline = duty == 'available' || duty == 'busy';

    final isEn = (Localizations.maybeLocaleOf(context)?.languageCode ?? ApiClient.activeLocale).toLowerCase() == 'en';
    return Directionality(
      textDirection: isEn ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.getBackground(context),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(isDark, duty, isOnline),
              if (_gpsStatusMessage != null && isOnline)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Iconsax.location_slash,
                        size: 16,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _gpsStatusMessage!,
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _sendCurrentGps,
                        child: const Text(
                          'چالاککردن',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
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
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Iconsax.info_circle,
                                size: 48,
                                color: Colors.amber,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontFamily: 'Rabar'),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _loadDashboard,
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text(
                                  'دووبارە هەوڵبدەرەوە',
                                  style: TextStyle(fontFamily: 'Rabar'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : IndexedStack(
                        index: _tabIndex,
                        children: [
                          _buildTasksTab(isDark),
                          _tabIndex == 1
                              ? _buildLiveMapTab(isDark)
                              : const SizedBox.shrink(),
                          _buildEarningsTab(isDark),
                          _buildProfileTab(isDark),
                          _buildScheduleTab(isDark),
                        ],
                      ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: AppColors.getSurface(context),
            border: Border(
              top: BorderSide(color: AppColors.getBorder(context)),
            ),
          ),
          padding: EdgeInsets.only(
            left: 8,
            right: 8,
            top: 8,
            bottom: MediaQuery.viewPaddingOf(context).bottom + 8,
          ),
          child: Row(
            children: [
              _buildNavButton(
                0,
                Iconsax.truck_fast,
                'داواکاری',
                badge: _activeOrders.length,
              ),
              _buildNavButton(1, Iconsax.map_1, 'نەخشە'),
              _buildNavButton(
                4,
                Iconsax.calendar_tick,
                'خشتە',
                badge: int.tryParse('${_stats['upcoming_scheduled_count'] ?? _driverUpcoming.length}') ?? 0,
              ),
              _buildNavButton(2, Iconsax.wallet_money, 'داهات'),
              _buildNavButton(3, Iconsax.user_square, 'پڕۆفایل'),
            ],
          ),
        ),
      ),
    );
  }

  String _applicantRoleLabel(String? r) =>
      DriverProfileHelper.applicantRoleLabel(r);

  Widget _buildHeader(bool isDark, String duty, bool isOnline) {
    final roleCode = _driver['applicant_role']?.toString();
    final isCourier = roleCode == 'courier';
    final driverName = (_driver['name'] ?? _applicantRoleLabel(roleCode)).toString();
    final dutyLabel = switch (duty) {
      'busy' => 'لە ئەرکدایت',
      'available' => 'ئۆنلاین · ئامادەیت',
      _ => 'ئۆفلاین',
    };
    final dutyColor = switch (duty) {
      'busy' => const Color(0xFF2563EB),
      'available' => const Color(0xFF10B981),
      _ => const Color(0xFF64748B),
    };

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: dutyColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isCourier ? Iconsax.truck_fast : Iconsax.health,
              color: dutyColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driverName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextTitle(context),
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: dutyColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '$dutyLabel · ${_applicantRoleLabel(roleCode)}',
                            ),
                            if (_lastGpsSentAt != null && isOnline) ...[
                              const TextSpan(text: '  '),
                              const WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Icon(
                                  Iconsax.gps,
                                  size: 12,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          height: 1.35,
                          color: dutyColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: _openNotificationsSheet,
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.getBackground(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.getBorder(context)),
                  ),
                  child: const Icon(
                    Iconsax.notification,
                    size: 19,
                    color: Color(0xFF2563EB),
                  ),
                ),
                if (_unreadNotifications > 0)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        _unreadNotifications > 9
                            ? '9+'
                            : '$_unreadNotifications',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _isDutyLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Switch.adaptive(
                  value: isOnline,
                  activeTrackColor: const Color(0xFF10B981),
                  onChanged: (val) => _toggleDuty(val),
                ),
        ],
      ),
    );
  }

  Widget _buildNavButton(
    int index,
    IconData icon,
    String label, {
    int badge = 0,
  }) {
    final active = _tabIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            if (_tabIndex == 1 && index != 1) {
              _mapController = null;
            }
            _tabIndex = index;
          });
          if (index == 1) {
            _hasInitialFitted = false;
            _ensureLocationAndFetch();
            _refreshActiveRoute();
          } else if (index == 4) {
            _loadDriverSchedule();
          }
        },
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF2563EB).withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: active
                        ? const Color(0xFF2563EB)
                        : const Color(0xFF94A3B8),
                  ),
                  if (badge > 0)
                    Positioned(
                      top: -5,
                      right: -8,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '$badge',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11,
                  fontWeight: active ? FontWeight.bold : FontWeight.w500,
                  color: active
                      ? const Color(0xFF2563EB)
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTasksTab(bool isDark) {
    final currentList = switch (_orderSubTab) {
      0 => _activeOrders,
      1 => _availableOrders,
      _ => _completedOrders,
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              _buildSubTabChip(0, 'چالاکەکان (${_activeOrders.length})'),
              const SizedBox(width: 8),
              _buildSubTabChip(1, 'بەردەست (${_availableOrders.length})'),
              const SizedBox(width: 8),
              _buildSubTabChip(2, 'تەواوبوو (${_completedOrders.length})'),
            ],
          ),
        ),
        Expanded(
          child: currentList.isEmpty
              ? RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView(
                    children: [
                      SizedBox(
                        height: 300,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Iconsax.box_tick,
                                size: 54,
                                color: Colors.grey.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _orderSubTab == 0
                                    ? 'هیچ گەیاندنێکی چالاکت نییە'
                                    : (_orderSubTab == 1
                                          ? 'هیچ داواکارییەکی ئامادە نییە'
                                          : 'هێشتا گەیاندن تەواو نەکراوە'),
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.getTextSubtitle(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadDashboard,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: currentList.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _buildOrderCard(
                      currentList[i],
                      isDark,
                      isPool: _orderSubTab == 1,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSubTabChip(int idx, String label) {
    final selected = _orderSubTab == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _orderSubTab = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF2563EB)
                : AppColors.getSurface(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? const Color(0xFF2563EB)
                  : AppColors.getBorder(context),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: selected
                  ? Colors.white
                  : AppColors.getTextSubtitle(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderCard(dynamic order, bool isDark, {required bool isPool}) {
    final id = order['id'].toString();
    final isBusy = _busyOrderId == id;
    final isLab = order['is_lab'] == true;
    final isNursing = order['is_nursing'] == true;
    final stage = (order['delivery_status'] ?? 'unassigned').toString();
    final orderStatus = (order['status'] ?? 'pending').toString();
    final pickup = (order['pickup'] is Map) ? order['pickup'] as Map : {};
    final patient = (order['patient'] is Map) ? order['patient'] as Map : {};
    final items = (order['items'] is List) ? order['items'] as List : [];

    final serviceColor = isLab
        ? const Color(0xFF8B5CF6)
        : (isNursing ? const Color(0xFF10B981) : const Color(0xFF0D9488));
    final isOffer = !isPool && stage == 'assigned';
    final pickupName = (pickup['name'] ?? '').toString().trim();
    final pickupAddressRaw = (pickup['address'] ?? '').toString().trim();
    final pickupAddress =
        pickupAddressRaw == pickupName ? '' : pickupAddressRaw;
    final patientAge = (patient['age'] ?? '').toString().trim();
    final rawGender = (patient['gender'] ?? '').toString().trim().toLowerCase();
    final patientGender = switch (rawGender) {
      'male' || 'm' || 'نێر' => 'نێر',
      'female' || 'f' || 'مێ' => 'مێ',
      _ => (patient['gender'] ?? '').toString().trim(),
    };
    final paymentMethodRaw =
        (order['payment_method'] ?? '').toString().trim().toLowerCase();
    final paymentStatusRaw =
        (order['payment_status'] ?? '').toString().trim().toLowerCase();
    final paymentLabel = paymentMethodRaw.contains('cash') ||
            paymentMethodRaw.contains('کاش')
        ? 'پارەدان: کاش'
        : (paymentStatusRaw == 'paid'
            ? 'پارەدان: ئۆنلاین (دراوە)'
            : 'پارەدان: ئۆنلاین');

    return Container(
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isOffer
              ? const Color(0xFFF59E0B)
              : AppColors.getBorder(context),
          width: isOffer ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isOffer) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Iconsax.flash_1, size: 15, color: Color(0xFFD97706)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'داواکاری نوێ لە نزیکت · چاوەڕوانی قبوڵکردنی تۆیە',
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: serviceColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isLab
                      ? 'نموونەی تاقیگە'
                      : (isNursing ? 'پەرستاری ماڵەوە' : 'گەیاندنی دەرمان'),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: serviceColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                order['order_number'] ?? '#$id',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getTextTitle(context),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color:
                      (isOffer
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF2563EB))
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isPool
                      ? 'ئامادە بۆ وەرگرتن'
                      : (isOffer
                            ? 'داواکاری نوێ'
                            : _deliveryStageLabel(
                                stage,
                                isLab,
                                isNursing: isNursing,
                              )),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: isOffer
                        ? const Color(0xFFD97706)
                        : const Color(0xFF2563EB),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if ((order['scheduled_at'] ?? '').toString().trim().isNotEmpty) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Iconsax.calendar_tick, size: 16, color: Color(0xFF0D9488)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'کاتی دیاریکراو: ${order['scheduled_at']}',
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0D9488),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (!isNursing) ...[
            // Stop 1: Pharmacy or Lab
            _buildStopTile(
              title: isLab ? 'تاقیگەی دیاریکراو' : 'وەرگرتن لە دەرمانخانە',
              name: pickupName,
              address: pickupAddress,
              phone: (pickup['phone'] ?? '').toString(),
              accentColor: serviceColor,
              icon: isLab ? Iconsax.microscope : Iconsax.shop,
            ),
            const SizedBox(height: 10),
          ],

          // Stop 2: Patient Location
          _buildStopTile(
            title: isLab
                ? 'ماڵی نەخۆش (وەرگرتنی نموونە)'
                : (isNursing
                      ? 'شوێنی نەخۆش (سەردانی پەرستاری)'
                      : 'شوێنی نەخۆش (گەیاندن)'),
            name: (patient['name'] ?? 'نەخۆش').toString(),
            address: (patient['address'] ?? '').toString(),
            phone: (patient['phone'] ?? '').toString(),
            accentColor: const Color(0xFF2563EB),
            icon: Iconsax.location,
          ),

          if (patientAge.isNotEmpty ||
              patientGender.isNotEmpty ||
              paymentMethodRaw.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (patientAge.isNotEmpty)
                  _buildMetaBadge('تەمەن: $patientAge'),
                if (patientGender.isNotEmpty)
                  _buildMetaBadge('ڕەگەز: $patientGender'),
                if (paymentMethodRaw.isNotEmpty)
                  _buildMetaBadge(paymentLabel),
              ],
            ),
          ],

          if ((patient['notes'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'تێبینی: ${patient['notes']}',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  color: AppColors.getTextSubtitle(context),
                ),
              ),
            ),
          ],

          Builder(
            builder: (_) {
              final prescriptionUrl =
                  (order['prescription_url'] ?? '').toString().trim();
              final provider = prescriptionUrl.isNotEmpty
                  ? ApiClient.getImageProvider(prescriptionUrl)
                  : null;
              if (prescriptionUrl.isEmpty || provider == null) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showPrescriptionPreview(prescriptionUrl),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: serviceColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image(
                            image: provider,
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => Container(
                              width: 52,
                              height: 52,
                              color: serviceColor.withValues(alpha: 0.12),
                              child: Icon(
                                Iconsax.document_text,
                                color: serviceColor,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'وێنەی ڕەچەتە',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.getTextTitle(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'بۆ بینینی وێنەی تەواو دابگرە',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11,
                                  color: serviceColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Iconsax.eye, color: serviceColor, size: 18),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),

          if (items.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: items.map((it) {
                final m = it is Map ? it : {};
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.getBackground(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.getBorder(context)),
                  ),
                  child: Text(
                    '${m['name'] ?? ''} ×${m['quantity'] ?? 1}',
                    style: const TextStyle(fontFamily: 'Rabar', fontSize: 11),
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'کۆی پسوڵە',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                  Text(
                    _formatIqd(order['total_price']),
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.getTextTitle(context),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'کرێی گەیاندن',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                  Text(
                    _formatIqd(order['delivery_fee']),
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ],
          ),

          if (isNursing &&
              (order['staff_reply'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDFA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'nursing_staff_reply_section_title'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    (order['staff_reply'] ?? '').toString().trim(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 12.5,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (order['visit_report'] is Map) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  final vr = Map<String, dynamic>.from(
                    order['visit_report'] as Map,
                  );
                  showAppModalBottomSheet<void>(
                    context: context,
                    builder: (_) => AppBottomSheetContainer(
                      backgroundColor: AppColors.getSurface(context),
                      horizontalPadding: 16,
                      topPadding: 12,
                      extraBottomPadding: 20,
                      topRadius: 24,
                      showDragHandle: true,
                      child: SingleChildScrollView(
                        child: VisitReportSummaryCard(
                          report: vr,
                          showStaffHeader: true,
                          showPatientName: true,
                        ),
                      ),
                    ),
                  );
                },
                icon: const Icon(Iconsax.clipboard_text, size: 17),
                label: Text(
                  'visit_report_view_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0EA5E9),
                  side: BorderSide(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.45),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],

          if (orderStatus != 'completed' && orderStatus != 'cancelled') ...[
            if (isNursing) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: isBusy ? null : () => _replyToOrder(order),
                  icon: const Icon(Iconsax.messages_2, size: 17),
                  label: Text(
                    'nursing_staff_reply_button'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0D9488),
                    side: BorderSide(
                      color: const Color(0xFF0D9488).withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
            if (isPool) ...[
              const SizedBox(height: 14),
              Builder(
                builder: (_) {
                  final isOffline =
                      (_driver['duty_status'] ?? 'offline').toString() ==
                      'offline';
                  return SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isBusy ? null : () => _claimOrder(order),
                      icon: isBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isOffline ? Iconsax.flash_1 : Iconsax.tick_circle,
                              size: 18,
                            ),
                      label: Text(
                        isOffline
                            ? 'ئۆنلاین بوون و وەرگرتنی داواکاری'
                            : 'وەرگرتنی ئەم داواکارییە',
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isOffline
                            ? const Color(0xFFF59E0B)
                            : serviceColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ] else if (stage != 'delivered' &&
                stage != 'rejected' &&
                stage != 'cancelled') ...[
              const SizedBox(height: 14),
              _buildProgressionActions(
                order,
                stage,
                isLab,
                isBusy,
                isNursing: isNursing,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildProgressionActions(
    dynamic order,
    String stage,
    bool isLab,
    bool isBusy, {
    bool isNursing = false,
  }) {
    final (
      String nextStage,
      String buttonLabel,
      Color color,
      bool needsConfirm,
    ) = switch (stage) {
      'assigned' => (
        'accepted',
        'قبوڵکردنی داواکاری',
        const Color(0xFF10B981),
        false,
      ),
      'accepted' => isNursing
          ? (
              'on_the_way',
              'لە ڕێگادام بۆ لای نەخۆش',
              const Color(0xFFF59E0B),
              false,
            )
          : (
              'picked_up',
              isLab ? 'نموونە وەرگیرا' : 'لە دەرمانخانە وەرگیرا',
              const Color(0xFF8B5CF6),
              false,
            ),
      'picked_up' => (
        'on_the_way',
        isNursing ? 'لە ڕێگادام بۆ لای نەخۆش' : 'لە ڕێگادام',
        const Color(0xFFF59E0B),
        false,
      ),
      'on_the_way' => (
        'arrived',
        isNursing ? 'گەیشتمە لای نەخۆش' : 'گەیشتمە شوێنەکە',
        const Color(0xFF0D9488),
        false,
      ),
      'arrived' => (isLab && order['driver_picked_up_at'] == null)
          ? (
              'picked_up',
              'نموونە وەرگیرا',
              const Color(0xFF8B5CF6),
              false,
            )
          : (
              'delivered',
              isLab
                  ? 'گەیەنرایە تاقیگە (تەواو)'
                  : (isNursing
                        ? 'تەواوکردنی خزمەتگوزاری'
                        : 'ڕادەستکرا (تەواو)'),
              const Color(0xFF10B981),
              true,
            ),
      _ => (
        'delivered',
        isLab
            ? 'گەیەنرایە تاقیگە (تەواو)'
            : (isNursing ? 'تەواوکردنی خزمەتگوزاری' : 'ڕادەستکرا (تەواو)'),
        const Color(0xFF10B981),
        true,
      ),
    };

    return Row(
      children: [
        if (stage == 'assigned' || stage == 'accepted') ...[
          OutlinedButton(
            onPressed: isBusy
                ? null
                : () => _advanceOrderStatus(order, 'rejected', confirm: true),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
              side: const BorderSide(color: Color(0xFFEF4444)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'ڕەتکردنەوە',
              style: TextStyle(
                fontFamily: 'Rabar',
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: ElevatedButton.icon(
            onPressed: isBusy
                ? null
                : () => _advanceOrderStatus(
                    order,
                    nextStage,
                    confirm: needsConfirm,
                  ),
            icon: isBusy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Iconsax.arrow_left_2, size: 18),
            label: Text(
              buttonLabel,
              style: const TextStyle(
                fontFamily: 'Rabar',
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetaBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.getBackground(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Rabar',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.getTextSubtitle(context),
        ),
      ),
    );
  }

  Widget _buildStopTile({
    required String title,
    required String name,
    required String address,
    required String phone,
    required Color accentColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.getBackground(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  name.isNotEmpty ? name : 'دیاری نەکراوە',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextTitle(context),
                  ),
                ),
                if (address.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 11.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (phone.isNotEmpty)
            IconButton(
              onPressed: () => _callPhone(phone),
              icon: const Icon(
                Iconsax.call,
                size: 18,
                color: Color(0xFF10B981),
              ),
              tooltip: 'پەیوەندی',
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }

  Widget _buildLiveMapTab(bool isDark) {
    final primaryOrder = _resolvePrimaryOrder();
    final nav = _resolveNavigationTarget(primaryOrder);
    final driverPos = _validLatLng(_lastLat, _lastLng);
    final initialCenter =
        nav.primaryTarget ?? driverPos ?? ErbilMapService.erbilCenter;

    final markers = <Marker>{};
    if (driverPos != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('driver_self'),
          position: driverPos,
          rotation: _lastHeading,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 3,
          infoWindow: InfoWindow(
            title: 'شوێنی ئێستای من',
            snippet: _lastSpeedMps > 0.5
                ? '${(_lastSpeedMps * 3.6).toStringAsFixed(0)} کم/کاتژمێر'
                : 'GPS چالاکە',
          ),
          icon: _courierIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        ),
      );
    }

    for (final o in _activeOrders) {
      final p = o['patient'] is Map ? o['patient'] as Map : {};
      final pPos = _validLatLng(p['lat'], p['lng']);
      if (pPos != null) {
        markers.add(
          Marker(
            markerId: MarkerId('dest_${o['id']}'),
            position: pPos,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 2,
            infoWindow: InfoWindow(
              title: 'نەخۆش: ${p['name'] ?? ''}',
              snippet: 'داواکاری ${o['order_number'] ?? '#${o['id']}'}',
            ),
            icon: _patientIcon ??
                BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueGreen,
                ),
          ),
        );
      }

      final pk = o['pickup'] is Map ? o['pickup'] as Map : {};
      final pkPos = _validLatLng(pk['lat'], pk['lng']);
      if (pkPos != null) {
        markers.add(
          Marker(
            markerId: MarkerId('pickup_${o['id']}'),
            position: pkPos,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 2,
            infoWindow: InfoWindow(title: '${pk['name'] ?? ''}'),
            icon: _pickupIcon ??
                BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueOrange,
                ),
          ),
        );
      }
    }

    final polylines = <Polyline>{};
    if (_activeRoute != null && _activeRoute!.points.length >= 2) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('active_route'),
          points: _activeRoute!.points,
          color: const Color(0xFF2563EB),
          width: 5,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
    }
    if (_secondaryRoutePoints.length >= 2) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('secondary_leg'),
          points: _secondaryRoutePoints,
          color: const Color(0xFF10B981),
          width: 4,
          patterns: [PatternItem.dash(16), PatternItem.gap(10)],
          jointType: JointType.round,
        ),
      );
    }

    double? directMeters = _activeRoute?.distanceMeters;
    if (directMeters == null && driverPos != null && nav.primaryTarget != null) {
      directMeters = Geolocator.distanceBetween(
        driverPos.latitude,
        driverPos.longitude,
        nav.primaryTarget!.latitude,
        nav.primaryTarget!.longitude,
      );
    }

    final primaryStage =
        (primaryOrder?['delivery_status'] ?? 'assigned').toString();
    final primaryIsLab = primaryOrder?['is_lab'] == true;
    final primaryIsNursing = primaryOrder?['is_nursing'] == true;
    final proximity = LiveRouteService.describeProximity(
      stage: primaryStage,
      distanceMeters: directMeters,
      etaMinutes: _activeRoute?.etaMinutes,
      isLab: primaryIsLab,
      isNursing: primaryIsNursing,
      lang: 'ckb',
    );

    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: initialCenter,
            zoom: 14.8,
          ),
          markers: markers,
          polylines: polylines,
          compassEnabled: true,
          myLocationEnabled: _locationPermissionGranted,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          onCameraMoveStarted: () {
            // Let user pan freely without snapping back until they tap Follow
          },
          onMapCreated: (c) {
            _mapController = c;
            _hasInitialFitted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _tabIndex == 1) {
                _fitLiveRouteCamera();
              }
            });
          },
        ),
        Positioned(
          top: 12,
          right: 12,
          left: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.getSurface(context).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: proximity.isUrgentClose
                    ? proximity.color.withValues(alpha: 0.5)
                    : AppColors.getBorder(context),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (primaryOrder != null
                            ? proximity.color
                            : const Color(0xFF2563EB))
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Iconsax.gps,
                    color: primaryOrder != null
                        ? proximity.color
                        : const Color(0xFF2563EB),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        primaryOrder != null
                            ? proximity.headline
                            : 'داواکاری چالاک: ${_activeOrders.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: primaryOrder != null
                              ? proximity.color
                              : AppColors.getTextTitle(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        primaryOrder != null && proximity.detail.isNotEmpty
                            ? '${proximity.detail} · ئاڕاستەی تۆماتیک چالاکە'
                            : (_lastLat != null
                                ? 'شوێنی من: ${_lastLat!.toStringAsFixed(4)}, ${_lastLng!.toStringAsFixed(4)}'
                                : 'چاوەڕوانی نیشانەی GPS...'),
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
                IconButton(
                  onPressed: () async {
                    setState(() => _followDriver = true);
                    await _ensureLocationAndFetch();
                    if (mounted) {
                      _fitLiveRouteCamera();
                    }
                  },
                  icon: const Icon(
                    Icons.my_location,
                    size: 18,
                    color: Color(0xFF10B981),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 14,
          bottom: primaryOrder != null ? 185 : 22,
          child: Column(
            children: [
              FloatingActionButton.small(
                heroTag: 'driver_follow_btn',
                onPressed: () {
                  setState(() => _followDriver = !_followDriver);
                  if (_followDriver && driverPos != null) {
                    _mapController?.animateCamera(
                      CameraUpdate.newLatLngZoom(driverPos, 16.0),
                    );
                  }
                },
                backgroundColor: _followDriver
                    ? const Color(0xFF2563EB)
                    : AppColors.getSurface(context),
                foregroundColor: _followDriver
                    ? Colors.white
                    : AppColors.getTextTitle(context),
                elevation: 0,
                child: const Icon(Icons.navigation_rounded, size: 18),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.small(
                heroTag: 'driver_fit_btn',
                onPressed: () {
                  setState(() => _followDriver = false);
                  _fitLiveRouteCamera();
                },
                backgroundColor: AppColors.getSurface(context),
                foregroundColor: AppColors.getTextTitle(context),
                elevation: 0,
                child: const Icon(Icons.zoom_out_map, size: 18),
              ),
            ],
          ),
        ),
        if (primaryOrder != null)
          Positioned(
            right: 12,
            left: 12,
            bottom: 14,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: proximity.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${primaryOrder['order_number'] ?? '#${primaryOrder['id']}'} · ${_deliveryStageLabel(primaryStage, primaryIsLab, isNursing: primaryIsNursing)}',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: proximity.color,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (nav.targetPhone.isNotEmpty)
                        IconButton(
                          onPressed: () => _callPhone(nav.targetPhone),
                          icon: const Icon(
                            Iconsax.call,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nav.targetLabel.isNotEmpty
                                  ? nav.targetLabel
                                  : 'ئامانجی داهاتوو',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (nav.targetAddress.isNotEmpty)
                              Text(
                                nav.targetAddress,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11,
                                  color: AppColors.getTextSubtitle(context),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildProgressionActions(
                    primaryOrder,
                    primaryStage,
                    primaryIsLab,
                    _busyOrderId == primaryOrder['id'].toString(),
                    isNursing: primaryIsNursing,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  bool _isCashPayment(dynamic order) {
    final m = (order['payment_method'] ?? '').toString().trim().toLowerCase();
    return m.isEmpty || m.contains('cash') || m.contains('کاش');
  }

  String _baghdadTodayYmd() {
    final s = (_stats['today_date'] ?? '').toString().trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s;
    return intl.DateFormat('yyyy-MM-dd').format(DateTime.now());
  }

  String _baghdadYesterdayYmd() {
    final s = (_stats['yesterday_date'] ?? '').toString().trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s;
    final today = DateTime.tryParse(_baghdadTodayYmd()) ?? DateTime.now();
    return intl.DateFormat('yyyy-MM-dd').format(today.subtract(const Duration(days: 1)));
  }

  String _localeCode() =>
      mounted ? Localizations.localeOf(context).languageCode : 'ckb';

  String _kurdishWeekday(DateTime dt) =>
      DateFormatUtils.weekdayName(dt.weekday, localeCode: _localeCode());

  String _formatKurdishDayLabel(String ymd) => DateFormatUtils.formatDayLabel(
        ymd,
        localeCode: _localeCode(),
        todayYmd: _baghdadTodayYmd(),
        yesterdayYmd: _baghdadYesterdayYmd(),
      );

  String? _orderDateYmd(dynamic order) {
    if (order is! Map) return null;
    final direct = (order['delivered_date'] ?? '').toString().trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(direct)) return direct;
    final disp = (order['delivered_at_display'] ?? '').toString().trim();
    if (disp.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(disp)) {
      return disp.substring(0, 10);
    }
    final raw = (order['driver_delivered_at'] ?? order['created_at'])?.toString();
    final parsed = raw != null ? DateTime.tryParse(raw)?.toLocal() : null;
    return parsed != null ? intl.DateFormat('yyyy-MM-dd').format(parsed) : null;
  }

  List<Map<String, dynamic>> _deriveDailyBreakdownLocally(List<dynamic> orders) {
    final grouped = <String, List<dynamic>>{};
    for (final o in orders) {
      final ymd = _orderDateYmd(o);
      if (ymd == null) continue;
      grouped.putIfAbsent(ymd, () => []).add(o);
    }
    final keys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final todayYmd = _baghdadTodayYmd();
    final yesterdayYmd = _baghdadYesterdayYmd();

    return keys.map((ymd) {
      final list = grouped[ymd]!;
      final dt = DateTime.tryParse(ymd);
      double earnings = 0;
      int cashCount = 0;
      double cashCollected = 0;
      int cashUnsettledCount = 0;
      double cashUnsettledCollected = 0;
      double cashFee = 0;
      int onlineCount = 0;
      double onlineFee = 0;
      double onlineTotal = 0;
      int labCount = 0;
      int nursingCount = 0;

      for (final o in list) {
        final fee = double.tryParse('${o['delivery_fee'] ?? 0}') ?? 0.0;
        final total = double.tryParse('${o['total_price'] ?? 0}') ?? 0.0;
        earnings += fee;
        if (_isCashPayment(o)) {
          cashCount++;
          cashCollected += total;
          cashFee += fee;
          if (o['is_settled'] != true) {
            cashUnsettledCount++;
            cashUnsettledCollected += total;
          }
        } else {
          onlineCount++;
          onlineFee += fee;
          onlineTotal += total;
        }
        if (o['is_lab'] == true) {
          labCount++;
        } else if (o['is_nursing'] == true) {
          nursingCount++;
        }
      }
      final pharmacyCount = list.length - labCount - nursingCount;

      return {
        'date': ymd,
        'label': _formatKurdishDayLabel(ymd),
        'short_date': dt != null ? intl.DateFormat('MM/dd').format(dt) : ymd,
        'weekday': dt != null ? _kurdishWeekday(dt) : '',
        'is_today': ymd == todayYmd,
        'is_yesterday': ymd == yesterdayYmd,
        'deliveries': list.length,
        'earnings': earnings,
        'cash_count': cashCount,
        'cash_collected': cashCollected,
        'cash_unsettled_count': cashUnsettledCount,
        'cash_unsettled_collected': cashUnsettledCollected,
        'cash_delivery_fee': cashFee,
        'online_count': onlineCount,
        'online_delivery_fee': onlineFee,
        'online_total_price': onlineTotal,
        'lab_count': labCount,
        'pharmacy_count': pharmacyCount,
        'nursing_count': nursingCount,
      };
    }).toList();
  }

  void _selectSpecificDay(String ymd) {
    if (_isMonthLoading) return;
    final targetMonth = ymd.length >= 7 ? ymd.substring(0, 7) : _selectedEarningsMonth;
    setState(() {
      _earningsPeriodMode = 'day';
      _selectedEarningsDay = ymd;
      _selectedEarningsMonth = targetMonth;
      _isMonthLoading = true;
    });
    _loadDashboard(silent: true, day: ymd, month: targetMonth);
  }

  void _selectPeriodMode(String mode, List<dynamic> availableMonths) {
    if (_isMonthLoading) return;
    if (mode == 'day') {
      final targetDay = _selectedEarningsDay ?? _baghdadTodayYmd();
      _selectSpecificDay(targetDay);
      return;
    }
    if (mode == 'all') {
      if (_earningsPeriodMode == 'all' && _selectedEarningsDay == null) return;
      setState(() {
        _earningsPeriodMode = 'all';
        _selectedEarningsDay = null;
        _selectedEarningsMonth = 'all';
        _showAllDaysInMonth = false;
        _isMonthLoading = true;
      });
      _loadDashboard(silent: true, month: 'all', clearDay: true);
      return;
    }

    // Monthly mode
    final todayYmd = _baghdadTodayYmd();
    final currentYm = todayYmd.length >= 7 ? todayYmd.substring(0, 7) : null;
    String? targetMonth = _selectedEarningsMonth;
    if (targetMonth == null || targetMonth == 'all' || targetMonth.isEmpty) {
      if (availableMonths.isNotEmpty) {
        targetMonth = (availableMonths.first['month'] ?? currentYm ?? '').toString();
      } else {
        targetMonth = currentYm;
      }
    }
    setState(() {
      _earningsPeriodMode = 'month';
      _selectedEarningsDay = null;
      _selectedEarningsMonth = targetMonth;
      _showAllDaysInMonth = false;
      _isMonthLoading = true;
    });
    _loadDashboard(silent: true, month: targetMonth, clearDay: true);
  }

  void _shiftEarningsDay(int delta) {
    final base = DateTime.tryParse(_selectedEarningsDay ?? _baghdadTodayYmd()) ?? DateTime.now();
    final next = DateTime(base.year, base.month, base.day).add(Duration(days: delta));
    final today = DateTime.tryParse(_baghdadTodayYmd()) ?? DateTime.now();
    final todayDateOnly = DateTime(today.year, today.month, today.day);
    if (next.isAfter(todayDateOnly)) return;
    _selectSpecificDay(intl.DateFormat('yyyy-MM-dd').format(next));
  }

  Future<void> _pickEarningsDay() async {
    final today = DateTime.tryParse(_baghdadTodayYmd()) ?? DateTime.now();
    final todayDateOnly = DateTime(today.year, today.month, today.day);
    final current = DateTime.tryParse(_selectedEarningsDay ?? _baghdadTodayYmd()) ?? todayDateOnly;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(todayDateOnly) ? todayDateOnly : current,
      firstDate: DateTime(2024),
      lastDate: todayDateOnly,
    );
    if (picked == null || !mounted) return;
    _selectSpecificDay(intl.DateFormat('yyyy-MM-dd').format(picked));
  }

  Future<void> _exportDriverPdf({
    required bool share,
    Map<String, dynamic>? financeOverride,
    List<dynamic>? ordersOverride,
  }) async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      final exportFinance = financeOverride ?? _stats;
      final exportOrders = ordersOverride ?? _completedOrders;
      if (share) {
        await DriverEarningsPdfService.sharePdf(
          driver: _driver,
          finance: exportFinance,
          orders: exportOrders,
        );
      } else {
        await DriverEarningsPdfService.previewAndPrint(
          context,
          driver: _driver,
          finance: exportFinance,
          orders: exportOrders,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'کێشە لە دروستکردنی PDF: $e',
              style: const TextStyle(fontFamily: 'Rabar'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  Widget _buildDriverMonthChip(
    String label,
    String monthCode,
    String activeMonth,
  ) {
    final selected = _earningsPeriodMode != 'day' && activeMonth == monthCode;
    return GestureDetector(
      onTap: () {
        if (_isMonthLoading || (selected && _selectedEarningsDay == null)) return;
        setState(() {
          _earningsPeriodMode = monthCode == 'all' ? 'all' : 'month';
          _selectedEarningsMonth = monthCode;
          _selectedEarningsDay = null;
          _showAllDaysInMonth = false;
          _isMonthLoading = true;
        });
        _loadDashboard(silent: true, month: monthCode, clearDay: true);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF2563EB)
              : AppColors.getSurface(context),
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

  Widget _buildPeriodModeTab(
    String mode,
    String label,
    IconData icon,
    List<dynamic> availableMonths,
  ) {
    final selected = _earningsPeriodMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => _selectPeriodMode(mode, availableMonths),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF2563EB) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? Colors.white : AppColors.getTextSubtitle(context),
              ),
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
                    color: selected ? Colors.white : AppColors.getTextTitle(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickDayChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF2563EB).withValues(alpha: 0.12)
              : AppColors.getBackground(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active
                ? const Color(0xFF2563EB)
                : AppColors.getBorder(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: active
                ? const Color(0xFF2563EB)
                : AppColors.getTextTitle(context),
          ),
        ),
      ),
    );
  }

  Widget _buildDailyBreakdownRow(Map<String, dynamic> day) {
    final ymd = (day['date'] ?? '').toString();
    final weekday = (day['weekday'] ?? '').toString();
    final isToday = day['is_today'] == true;
    final isYesterday = day['is_yesterday'] == true;
    final deliveries = int.tryParse('${day['deliveries'] ?? 0}') ?? 0;
    final earnings = double.tryParse('${day['earnings'] ?? 0}') ?? 0;
    final cashCount = int.tryParse('${day['cash_count'] ?? 0}') ?? 0;
    final cashCollected = double.tryParse('${day['cash_collected'] ?? 0}') ?? 0;
    final onlineCount = int.tryParse('${day['online_count'] ?? 0}') ?? 0;
    final labCount = int.tryParse('${day['lab_count'] ?? 0}') ?? 0;
    final pharmacyCount = int.tryParse('${day['pharmacy_count'] ?? 0}') ?? 0;
    final nursingCount = int.tryParse('${day['nursing_count'] ?? 0}') ?? 0;
    final parsedDt = DateTime.tryParse(ymd);
    final dayNum = parsedDt != null ? '${parsedDt.day}' : '';
    final monthNum = parsedDt != null ? '${parsedDt.month}' : '';

    final categoryParts = <String>[];
    if (labCount > 0) categoryParts.add('تاقیگە: $labCount');
    if (pharmacyCount > 0) categoryParts.add('دەرمان: $pharmacyCount');
    if (nursingCount > 0) categoryParts.add('پەرستاری: $nursingCount');
    final payParts = <String>[];
    if (cashCount > 0) payParts.add('کاش: $cashCount');
    if (onlineCount > 0) payParts.add('ئۆنلاین: $onlineCount');
    final subParts = [...categoryParts, ...payParts].join(' · ');

    return InkWell(
      onTap: ymd.isEmpty ? null : () => _selectSpecificDay(ymd),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: isToday
              ? const Color(0xFF2563EB).withValues(alpha: 0.05)
              : AppColors.getBackground(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isToday
                ? const Color(0xFF2563EB).withValues(alpha: 0.35)
                : AppColors.getBorder(context),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isToday
                    ? const Color(0xFF2563EB)
                    : const Color(0xFF2563EB).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    dayNum,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                      color: isToday ? Colors.white : const Color(0xFF2563EB),
                    ),
                  ),
                  Text(
                    '/$monthNum',
                    style: GoogleFonts.poppins(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                      color: isToday
                          ? Colors.white.withValues(alpha: 0.85)
                          : const Color(0xFF2563EB).withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          weekday.isNotEmpty ? weekday : ymd,
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.getTextTitle(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isToday || isYesterday) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: (isToday
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF2563EB))
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isToday ? 'ئەمڕۆ' : 'دوێنێ',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: isToday
                                  ? const Color(0xFF059669)
                                  : const Color(0xFF2563EB),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subParts.isNotEmpty ? '$deliveries کار · $subParts' : '$deliveries کار',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatIqd(earnings),
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF2563EB),
                  ),
                ),
                if (cashCollected > 0)
                  Text(
                    'کاش: ${_formatIqd(cashCollected)}',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF059669),
                    ),
                  )
                else
                  Text(
                    ymd,
                    style: GoogleFonts.poppins(
                      fontSize: 9.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_left_rounded,
              size: 18,
              color: AppColors.getTextSubtitle(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEarningsTab(bool isDark) {
    final todayDeliveries =
        int.tryParse('${_stats['today_deliveries'] ?? 0}') ?? 0;
    final yesterdayDeliveries =
        int.tryParse('${_stats['yesterday_deliveries'] ?? 0}') ?? 0;
    final totalDeliveries =
        int.tryParse('${_stats['total_deliveries'] ?? 0}') ?? 0;
    final todayEarnings =
        double.tryParse('${_stats['today_earnings'] ?? 0}') ?? 0;
    final totalEarnings =
        double.tryParse('${_stats['total_earnings'] ?? 0}') ?? 0;

    final hasServerCashStats = _stats.containsKey('cash_total_count');
    final serverSupportsDay = _stats.containsKey('daily_breakdown');
    final unsettledCashList = _completedOrders
        .where((o) => _isCashPayment(o) && o['is_settled'] != true)
        .toList();
    final todayYmd = _baghdadTodayYmd();
    final yesterdayYmd = _baghdadYesterdayYmd();
    final cashTodayList = unsettledCashList
        .where((o) => _orderDateYmd(o) == todayYmd)
        .toList();

    double sumField(List<dynamic> list, String key) {
      return list.fold<double>(
        0.0,
        (sum, o) => sum + (double.tryParse('${o[key] ?? 0}') ?? 0.0),
      );
    }

    final cashTodayCount = hasServerCashStats
        ? (int.tryParse('${_stats['cash_today_count'] ?? 0}') ?? 0)
        : cashTodayList.length;
    final cashTodayCollected = hasServerCashStats
        ? (double.tryParse('${_stats['cash_today_collected'] ?? 0}') ?? 0)
        : sumField(cashTodayList, 'total_price');
    final cashTotalCount = hasServerCashStats
        ? (int.tryParse('${_stats['cash_total_count'] ?? 0}') ?? 0)
        : unsettledCashList.length;
    final cashTotalCollected = hasServerCashStats
        ? (double.tryParse('${_stats['cash_total_collected'] ?? 0}') ?? 0)
        : sumField(unsettledCashList, 'total_price');

    final period = _stats['period_summary'] is Map
        ? Map<String, dynamic>.from(_stats['period_summary'])
        : <String, dynamic>{};
    final availableMonths = _stats['available_months'] is List
        ? List<dynamic>.from(_stats['available_months'])
        : <dynamic>[];
    final activeMonth =
        _selectedEarningsMonth ??
        _stats['selected_month']?.toString() ??
        'all';
    final activeDay = _selectedEarningsDay ?? _stats['selected_day']?.toString();
    final isDayMode =
        _earningsPeriodMode == 'day' &&
        activeDay != null &&
        activeDay.isNotEmpty;

    final dailyBreakdown = _stats['daily_breakdown'] is List
        ? (_stats['daily_breakdown'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : _deriveDailyBreakdownLocally(_completedOrders);

    // If connected to an older backend that didn't filter by ?day= server-side,
    // keep the UI and PDF 100% accurate by slicing completed orders locally.
    final useLocalDaySlice = isDayMode && !serverSupportsDay;
    final scopedOrders = useLocalDaySlice
        ? _completedOrders
            .where((o) => _orderDateYmd(o) == activeDay)
            .toList()
        : _completedOrders;

    final scopedCashList = scopedOrders.where(_isCashPayment).toList();
    final scopedOnlineList = scopedOrders.where((o) => !_isCashPayment(o)).toList();
    final scopedCashUnsettledList =
        scopedCashList.where((o) => o['is_settled'] != true).toList();

    final periodLabel = isDayMode
        ? (useLocalDaySlice
            ? _formatKurdishDayLabel(activeDay)
            : (period['label'] ??
                    _stats['selected_day_label'] ??
                    _formatKurdishDayLabel(activeDay))
                .toString())
        : (period['label'] ??
                _stats['selected_month_label'] ??
                switch (_localeCode()) {
                  'kmr' => 'هەموو مەهان',
                  'ar' => 'جميع الأشهر',
                  'en' => 'All months',
                  _ => 'هەموو مانگەکان',
                })
            .toString();

    final periodDeliveries = useLocalDaySlice
        ? scopedOrders.length
        : (period.containsKey('deliveries')
            ? (int.tryParse('${period['deliveries'] ?? 0}') ?? 0)
            : scopedOrders.length);
    final periodEarnings = useLocalDaySlice
        ? sumField(scopedOrders, 'delivery_fee')
        : (period.containsKey('earnings')
            ? (double.tryParse('${period['earnings'] ?? 0}') ?? 0)
            : sumField(scopedOrders, 'delivery_fee'));
    final periodCashCount = useLocalDaySlice
        ? scopedCashList.length
        : (period.containsKey('cash_count')
            ? (int.tryParse('${period['cash_count'] ?? 0}') ?? 0)
            : scopedCashList.length);
    final periodCashCollected = useLocalDaySlice
        ? sumField(scopedCashList, 'total_price')
        : (period.containsKey('cash_collected')
            ? (double.tryParse('${period['cash_collected'] ?? 0}') ?? 0)
            : sumField(scopedCashList, 'total_price'));
    final periodCashUnsettledCount = useLocalDaySlice
        ? scopedCashUnsettledList.length
        : (period.containsKey('cash_unsettled_count')
            ? (int.tryParse('${period['cash_unsettled_count'] ?? 0}') ?? 0)
            : scopedCashUnsettledList.length);
    final periodCashUnsettledCollected = useLocalDaySlice
        ? sumField(scopedCashUnsettledList, 'total_price')
        : (period.containsKey('cash_unsettled_collected')
            ? (double.tryParse('${period['cash_unsettled_collected'] ?? 0}') ?? 0)
            : sumField(scopedCashUnsettledList, 'total_price'));
    final periodCashFee = useLocalDaySlice
        ? sumField(scopedCashList, 'delivery_fee')
        : (period.containsKey('cash_delivery_fee')
            ? (double.tryParse('${period['cash_delivery_fee'] ?? 0}') ?? 0)
            : sumField(scopedCashList, 'delivery_fee'));
    final periodOnlineCount = useLocalDaySlice
        ? scopedOnlineList.length
        : (period.containsKey('online_count')
            ? (int.tryParse('${period['online_count'] ?? 0}') ?? 0)
            : scopedOnlineList.length);
    final periodOnlineFee = useLocalDaySlice
        ? sumField(scopedOnlineList, 'delivery_fee')
        : (period.containsKey('online_delivery_fee')
            ? (double.tryParse('${period['online_delivery_fee'] ?? 0}') ?? 0)
            : sumField(scopedOnlineList, 'delivery_fee'));
    final periodOnlineTotal = useLocalDaySlice
        ? sumField(scopedOnlineList, 'total_price')
        : (period.containsKey('online_total_price')
            ? (double.tryParse('${period['online_total_price'] ?? 0}') ?? 0)
            : sumField(scopedOnlineList, 'total_price'));
    final periodLabCount = useLocalDaySlice
        ? scopedOrders.where((o) => o['is_lab'] == true).length
        : (period.containsKey('lab_count')
            ? (int.tryParse('${period['lab_count'] ?? 0}') ?? 0)
            : scopedOrders.where((o) => o['is_lab'] == true).length);
    final periodNursingCount = useLocalDaySlice
        ? scopedOrders
            .where((o) => o['is_lab'] != true && o['is_nursing'] == true)
            .length
        : (period.containsKey('nursing_count')
            ? (int.tryParse('${period['nursing_count'] ?? 0}') ?? 0)
            : scopedOrders
                .where((o) => o['is_lab'] != true && o['is_nursing'] == true)
                .length);
    final periodPharmacyCount = useLocalDaySlice
        ? (scopedOrders.length - periodLabCount - periodNursingCount)
        : (period.containsKey('pharmacy_count')
            ? (int.tryParse('${period['pharmacy_count'] ?? 0}') ?? 0)
            : (scopedOrders.length - periodLabCount - periodNursingCount));

    final activeDaysCount = useLocalDaySlice
        ? (scopedOrders.isNotEmpty ? 1 : 0)
        : (period.containsKey('active_days_count')
            ? (int.tryParse('${period['active_days_count'] ?? 0}') ?? 0)
            : dailyBreakdown.length);
    final avgDeliveriesPerDay = activeDaysCount > 0
        ? (period.containsKey('avg_deliveries_per_day') && !useLocalDaySlice
            ? (double.tryParse('${period['avg_deliveries_per_day'] ?? 0}') ?? 0)
            : (periodDeliveries / activeDaysCount))
        : 0.0;
    final avgEarningsPerDay = activeDaysCount > 0
        ? (period.containsKey('avg_earnings_per_day') && !useLocalDaySlice
            ? (double.tryParse('${period['avg_earnings_per_day'] ?? 0}') ?? 0)
            : (periodEarnings / activeDaysCount))
        : 0.0;

    final resetAtRaw =
        (_stats['earnings_reset_at'] ?? _driver['earnings_reset_at'])
            ?.toString();
    final resetAt =
        resetAtRaw != null ? DateTime.tryParse(resetAtRaw)?.toLocal() : null;

    final filteredCompleted = scopedOrders.where((o) {
      if (_earningsFilter == 1) return _isCashPayment(o);
      if (_earningsFilter == 2) return !_isCashPayment(o);
      return true;
    }).toList();

    final exportFinanceMap = <String, dynamic>{
      ..._stats,
      'daily_breakdown': dailyBreakdown,
      'period_summary': {
        ...period,
        'period_mode': isDayMode ? 'day' : _earningsPeriodMode,
        'month': activeMonth,
        'date': isDayMode ? activeDay : null,
        'label': periodLabel,
        'deliveries': periodDeliveries,
        'earnings': periodEarnings,
        'cash_count': periodCashCount,
        'cash_collected': periodCashCollected,
        'cash_unsettled_count': periodCashUnsettledCount,
        'cash_unsettled_collected': periodCashUnsettledCollected,
        'cash_delivery_fee': periodCashFee,
        'online_count': periodOnlineCount,
        'online_delivery_fee': periodOnlineFee,
        'online_total_price': periodOnlineTotal,
        'lab_count': periodLabCount,
        'pharmacy_count': periodPharmacyCount,
        'nursing_count': periodNursingCount,
        'active_days_count': activeDaysCount,
        'avg_deliveries_per_day': avgDeliveriesPerDay,
        'avg_earnings_per_day': avgEarningsPerDay,
      },
    };

    final visibleDays = _showAllDaysInMonth || dailyBreakdown.length <= 7
        ? dailyBreakdown
        : dailyBreakdown.take(7).toList();
    final isTodaySelected = isDayMode && activeDay == todayYmd;
    final isYesterdaySelected = isDayMode && activeDay == yesterdayYmd;
    final avgDeliveriesStr = avgDeliveriesPerDay == avgDeliveriesPerDay.roundToDouble()
        ? '${avgDeliveriesPerDay.round()}'
        : avgDeliveriesPerDay.toStringAsFixed(1);

    final categorySummaryParts = <String>[
      'تاقیگە: $periodLabCount',
      'دەرمانخانە: $periodPharmacyCount',
      if (periodNursingCount > 0) 'پەرستاری: $periodNursingCount',
    ];

    return RefreshIndicator(
      onRefresh: () => _loadDashboard(
        month: activeMonth,
        day: isDayMode ? activeDay : null,
        clearDay: !isDayMode,
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Period Mode & Day/Month Selector Card
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.getSurface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.getBackground(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _buildPeriodModeTab(
                        'day',
                        'ڕۆژانە',
                        Iconsax.sun_1,
                        availableMonths,
                      ),
                      _buildPeriodModeTab(
                        'month',
                        'مانگانە',
                        Iconsax.calendar_1,
                        availableMonths,
                      ),
                      _buildPeriodModeTab(
                        'all',
                        'هەموو',
                        Iconsax.clock,
                        availableMonths,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (isDayMode) ...[
                  Row(
                    children: [
                      IconButton(
                        onPressed: _isMonthLoading ? null : () => _shiftEarningsDay(-1),
                        icon: const Icon(Icons.chevron_right_rounded),
                        tooltip: 'ڕۆژی پێشوو',
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: _isMonthLoading ? null : _pickEarningsDay,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        periodLabel,
                                        style: TextStyle(
                                          fontFamily: 'Rabar',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.getTextTitle(context),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Iconsax.calendar_search,
                                      size: 15,
                                      color: Color(0xFF2563EB),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'کلیک بکە بۆ گۆڕینی بەروار',
                                  style: TextStyle(
                                    fontFamily: 'Rabar',
                                    fontSize: 10,
                                    color: AppColors.getTextSubtitle(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: (_isMonthLoading || isTodaySelected)
                            ? null
                            : () => _shiftEarningsDay(1),
                        icon: const Icon(Icons.chevron_left_rounded),
                        tooltip: 'ڕۆژی دواتر',
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildQuickDayChip(
                          'ئەمڕۆ ($todayDeliveries)',
                          isTodaySelected,
                          () => _selectSpecificDay(todayYmd),
                        ),
                        const SizedBox(width: 6),
                        _buildQuickDayChip(
                          'دوێنێ ($yesterdayDeliveries)',
                          isYesterdaySelected,
                          () => _selectSpecificDay(yesterdayYmd),
                        ),
                        const SizedBox(width: 6),
                        _buildQuickDayChip(
                          'هەڵبژاردنی ڕۆژ',
                          !isTodaySelected && !isYesterdaySelected,
                          _pickEarningsDay,
                        ),
                        ...dailyBreakdown
                            .where((d) {
                              final ymd = (d['date'] ?? '').toString();
                              return ymd.isNotEmpty &&
                                  ymd != todayYmd &&
                                  ymd != yesterdayYmd;
                            })
                            .take(5)
                            .map((d) {
                              final ymd = (d['date'] ?? '').toString();
                              final shortD = (d['short_date'] ?? ymd).toString();
                              final cnt = int.tryParse('${d['deliveries'] ?? 0}') ?? 0;
                              return Padding(
                                padding: const EdgeInsetsDirectional.only(start: 6),
                                child: _buildQuickDayChip(
                                  '$shortD ($cnt)',
                                  activeDay == ymd,
                                  () => _selectSpecificDay(ymd),
                                ),
                              );
                            }),
                      ],
                    ),
                  ),
                ] else if (_earningsPeriodMode == 'month' && availableMonths.isNotEmpty) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ...availableMonths.map((m) {
                          final code = (m['month'] ?? '').toString();
                          final label = (m['label'] ?? code).toString();
                          final cnt = int.tryParse('${m['deliveries'] ?? 0}') ?? 0;
                          return Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: _buildDriverMonthChip(
                              '$label ($cnt)',
                              code,
                              activeMonth,
                            ),
                          );
                        }),
                        _buildDriverMonthChip(
                          'هەموو ($totalDeliveries)',
                          'all',
                          activeMonth,
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'کۆی گشتی مێژوویی ($totalDeliveries کار)',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.getTextTitle(context),
                        ),
                      ),
                      Text(
                        '$activeDaysCount ڕۆژی کارکردن',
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
                if (_isMonthLoading) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(minHeight: 2.5),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (resetAt != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Iconsax.tick_circle,
                    size: 16,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${switch (_localeCode()) {
                        'kmr' => 'دوماهی سفرکرنا پارێ کاش:',
                        'ar' => 'آخر تصفير للنقد:',
                        'en' => 'Last cash reset:',
                        _ => 'دواین سفرکردنەوەی پارەی کاش:',
                      }} ${DateFormatUtils.formatDateTime12(resetAt, localeCode: _localeCode())}',
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2563EB),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Highlighted Cash Collected Card (Unsettled Cash Owed)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF059669), Color(0xFF10B981)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Iconsax.money_recive,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'پارەی کاشی وەرگیراو (چاوەڕوانی پاکتاو)',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ئەمڕۆ ($cashTodayCount داواکاری)',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatIqd(cashTodayCollected),
                            style: GoogleFonts.poppins(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 38,
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'سفرنەکراو ($cashTotalCount داواکاری)',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatIqd(cashTotalCollected),
                            style: GoogleFonts.poppins(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Selected Period / Day Earnings & Cash KPIs
          Row(
            children: [
              Expanded(
                child: _buildMiniStat(
                  isDayMode
                      ? 'داهاتی ڕۆژ ($periodDeliveries کار)'
                      : 'داهاتی کرێ ($periodDeliveries کار)',
                  _formatIqd(periodEarnings),
                  Iconsax.wallet_2,
                  const Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMiniStat(
                  isDayMode
                      ? 'کاشی ڕۆژەکە ($periodCashCount کار)'
                      : 'کاشی ماوەکە ($periodCashCount کار)',
                  _formatIqd(periodCashCollected),
                  Iconsax.money_tick,
                  const Color(0xFFF59E0B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildMiniStat(
                  isDayMode
                      ? 'تاقیگە: $periodLabCount · دەرمان: $periodPharmacyCount'
                      : 'ڕۆژە کارکراوەکان ($activeDaysCount ڕۆژ)',
                  isDayMode
                      ? '$periodDeliveries کار تەواوبوو'
                      : '${_formatIqd(avgEarningsPerDay)} / ڕۆژ',
                  isDayMode ? Iconsax.task_square : Iconsax.calendar_tick,
                  const Color(0xFF6366F1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: isDayMode ? null : () => _selectSpecificDay(todayYmd),
                  child: _buildMiniStat(
                    isDayMode
                        ? 'کاشی سفرنەکراو ($periodCashUnsettledCount)'
                        : 'داهاتی ئەمڕۆ ($todayDeliveries کار)',
                    isDayMode
                        ? _formatIqd(periodCashUnsettledCollected)
                        : _formatIqd(todayEarnings),
                    Iconsax.sun_1,
                    const Color(0xFF0D9488),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Detailed Period / Day Breakdown Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.getSurface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isDayMode
                          ? 'پوختەی حیساباتی ڕۆژ'
                          : 'پوختەی حیساباتی ماوە',
                      style: const TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        periodLabel,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 18),
                _buildInfoRow(
                  'گەیاندنەکان ($periodDeliveries کار)',
                  categorySummaryParts.join(' · '),
                ),
                const SizedBox(height: 8),
                _buildInfoRow(
                  'داواکاری کاش ($periodCashCount)',
                  'وەرگیراو: ${_formatIqd(periodCashCollected)} · کرێ: ${_formatIqd(periodCashFee)}',
                ),
                const SizedBox(height: 8),
                _buildInfoRow(
                  'داواکاری ئۆنلاین ($periodOnlineCount)',
                  periodOnlineTotal > 0
                      ? 'پسوڵە: ${_formatIqd(periodOnlineTotal)} · کرێ: ${_formatIqd(periodOnlineFee)}'
                      : 'کرێی گەیاندن: ${_formatIqd(periodOnlineFee)}',
                ),
                if (!isDayMode) ...[
                  const SizedBox(height: 8),
                  _buildInfoRow(
                    'ڕۆژە کارکراوەکان ($activeDaysCount ڕۆژ)',
                    'تێکڕا: $avgDeliveriesStr کار/ڕۆژ · ${_formatIqd(avgEarningsPerDay)}',
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  _buildInfoRow(
                    'کاشی سفرنەکراوی ئەم ڕۆژە ($periodCashUnsettledCount)',
                    _formatIqd(periodCashUnsettledCollected),
                  ),
                ],
                const SizedBox(height: 8),
                _buildInfoRow(
                  'داهاتی ئەمڕۆ ($todayDeliveries کار)',
                  _formatIqd(todayEarnings),
                ),
                const SizedBox(height: 8),
                _buildInfoRow(
                  'کۆی گشتی مێژوویی ($totalDeliveries کار)',
                  _formatIqd(totalEarnings),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Daily Work Breakdown Card (Per-Day Activity & Earnings)
          if (!isDayMode) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Iconsax.calendar_2,
                            size: 16,
                            color: Color(0xFF2563EB),
                          ),
                          SizedBox(width: 7),
                          Text(
                            'تۆماری کارەکان بەپێی ڕۆژ',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${dailyBreakdown.length} ڕۆژ',
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2563EB),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  if (dailyBreakdown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Icon(
                            Iconsax.info_circle,
                            size: 18,
                            color: AppColors.getTextSubtitle(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'هیچ ڕۆژێکی کارکردن لەم ماوەیەدا تۆمار نەکراوە. دەتوانیت مۆدی "ڕۆژانە" هەڵبژێریت بۆ سەیرکردنی هەر ڕۆژێک.',
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 11.5,
                                color: AppColors.getTextSubtitle(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    ...visibleDays.map(_buildDailyBreakdownRow),
                    if (dailyBreakdown.length > 7)
                      Center(
                        child: TextButton.icon(
                          onPressed: () => setState(
                            () => _showAllDaysInMonth = !_showAllDaysInMonth,
                          ),
                          icon: Icon(
                            _showAllDaysInMonth
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _showAllDaysInMonth
                                ? 'کەمکردنەوەی لیست'
                                : 'پیشاندانی هەموو ${dailyBreakdown.length} ڕۆژەکان',
                            style: const TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Export PDF Buttons for Driver
          Row(
            children: [
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _isExportingPdf
                      ? null
                      : () => _exportDriverPdf(
                            share: false,
                            financeOverride: exportFinanceMap,
                            ordersOverride: scopedOrders,
                          ),
                  icon: _isExportingPdf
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
                  onPressed: _isExportingPdf
                      ? null
                      : () => _exportDriverPdf(
                            share: true,
                            financeOverride: exportFinanceMap,
                            ordersOverride: scopedOrders,
                          ),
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
          const SizedBox(height: 16),

          // Filter Chips for Completed Earnings List
          Row(
            children: [
              _buildEarningsFilterChip(0, 'هەمووی (${scopedOrders.length})'),
              const SizedBox(width: 8),
              _buildEarningsFilterChip(
                1,
                'کاش (${scopedCashList.length})',
              ),
              const SizedBox(width: 8),
              _buildEarningsFilterChip(
                2,
                'ئۆنلاین (${scopedOnlineList.length})',
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (filteredCompleted.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Column(
                children: [
                  Icon(
                    Iconsax.receipt_item,
                    size: 40,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isDayMode
                        ? 'هیچ کارێکی تەواوبوو لەم ڕۆژەدا نییە'
                        : 'هیچ کارێکی تەواوبوو لەم ماوەیەدا نییە',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 13,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                ],
              ),
            )
          else
            ...filteredCompleted.map((order) {
              final isCash = _isCashPayment(order);
              final isCashSettled = isCash && order['is_settled'] == true;
              final isLab = order['is_lab'] == true;
              final isNursing = order['is_nursing'] == true;
              final patient =
                  (order['patient'] is Map) ? order['patient'] as Map : {};
              final orderNum =
                  (order['order_number'] ?? '#${order['id']}').toString();
              final localeCode = Localizations.localeOf(context).languageCode;
              final deliveredAt = (order['delivered_at_display'] ?? '')
                  .toString()
                  .trim();
              final weekdayRaw = (order['delivered_weekday'] ?? '').toString().trim();
              final fallbackDt = deliveredAt.isNotEmpty
                  ? deliveredAt
                  : (() {
                      final raw =
                          (order['driver_delivered_at'] ?? order['created_at'])
                              ?.toString();
                      final parsed =
                          raw != null ? DateTime.tryParse(raw)?.toLocal() : null;
                      return parsed != null
                          ? DateFormatUtils.formatDateTime12(
                              parsed,
                              localeCode: localeCode,
                            )
                          : '';
                    })();
              final weekday = weekdayRaw.isNotEmpty
                  ? weekdayRaw
                  : (() {
                      final dateStr = _orderDateYmd(order);
                      final dt = dateStr != null ? DateTime.tryParse(dateStr) : null;
                      return dt != null ? _kurdishWeekday(dt) : '';
                    })();
              final dateTimeDisplay =
                  weekday.isNotEmpty && fallbackDt.isNotEmpty
                      ? '$weekday · $fallbackDt'
                      : fallbackDt;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.getBorder(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          orderNum,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.getTextTitle(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isLab
                              ? 'نموونەی تاقیگە'
                              : (isNursing ? 'پەرستاری ماڵەوە' : 'گەیاندنی دەرمان'),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            color: AppColors.getTextSubtitle(context),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (isCashSettled
                                    ? Colors.grey
                                    : (isCash
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFF2563EB)))
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isCashSettled
                                ? 'کاش (سفرکراوە)'
                                : (isCash ? 'کاش (وەرگیراو)' : 'ئۆنلاین'),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 10.5,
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
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            (patient['name'] ?? 'نەخۆش').toString(),
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.getTextTitle(context),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (dateTimeDisplay.isNotEmpty)
                          Text(
                            dateTimeDisplay,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 10.5,
                              color: AppColors.getTextSubtitle(context),
                            ),
                          ),
                      ],
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isCash ? 'پارەی کاشی وەرگیراو' : 'کۆی پسوڵە',
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 10.5,
                                color: AppColors.getTextSubtitle(context),
                              ),
                            ),
                            Text(
                              _formatIqd(order['total_price']),
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: isCash
                                    ? const Color(0xFF059669)
                                    : AppColors.getTextTitle(context),
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'کرێی گەیاندنی تۆ',
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 10.5,
                                color: AppColors.getTextSubtitle(context),
                              ),
                            ),
                            Text(
                              _formatIqd(order['delivery_fee']),
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF2563EB),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildEarningsFilterChip(int index, String label) {
    final selected = _earningsFilter == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _earningsFilter = index),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF10B981)
                : AppColors.getSurface(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? const Color(0xFF10B981)
                  : AppColors.getBorder(context),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: selected ? Colors.white : AppColors.getTextSubtitle(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleTab(bool isDark) {
    const dayTranslations = {
      'Sunday': 'یەکشەممە',
      'Monday': 'دووشەممە',
      'Tuesday': 'سێشەممە',
      'Wednesday': 'چوارشەممە',
      'Thursday': 'پێنجشەممە',
      'Friday': 'هەینی',
      'Saturday': 'شەممە',
    };

    if (_scheduleLoading && _driverWeek.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final selectedDay = _driverAvailability.isNotEmpty
        ? _driverAvailability[_scheduleDayIdx.clamp(0, _driverAvailability.length - 1)]
        : null;
    final daySlots = (selectedDay?['slots'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((s) => s['past'] != true)
        .toList();

    return RefreshIndicator(
      onRefresh: _loadDriverSchedule,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Current Shift Status Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (_isOnShiftNow ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: (_isOnShiftNow ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _isOnShiftNow ? Iconsax.clock : Iconsax.moon,
                  color: _isOnShiftNow ? const Color(0xFF059669) : const Color(0xFFD97706),
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isOnShiftNow ? 'ئێستا لە کاتی دەوامی خۆتیت' : 'ئێستا لە دەرەوەی کاتی دەوامیت',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: _isOnShiftNow ? const Color(0xFF059669) : const Color(0xFFD97706),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'لە کاتی پشوودا داواکاری نوێت بۆ نانێردرێت',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          color: AppColors.getTextSubtitle(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _buildDriverLeaveSection(),
          const SizedBox(height: 18),

          // Day selector + booked/available slots
          Text(
            'کاتەکانی ئەم هەفتەیە (بەتاڵ و گیراو)',
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.getTextTitle(context),
            ),
          ),
          const SizedBox(height: 10),
          if (_driverAvailability.isNotEmpty) ...[
            SizedBox(
              height: 66,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _driverAvailability.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final d = _driverAvailability[i];
                  final active = i == _scheduleDayIdx;
                  final dateStr = (d['date'] ?? '').toString();
                  final shortDate = dateStr.length >= 10 ? dateStr.substring(5) : dateStr;
                  final label = i == 0
                      ? 'ئەمڕۆ'
                      : (dayTranslations[d['day_of_week']] ?? '');
                  final closed = d['closed'] == true;
                  return GestureDetector(
                    onTap: () => setState(() => _scheduleDayIdx = i),
                    child: Container(
                      width: 84,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFF2563EB) : AppColors.getSurface(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: active ? const Color(0xFF2563EB) : AppColors.getBorder(context),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: active ? Colors.white : AppColors.getTextTitle(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            closed ? 'پشوو' : shortDate,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 10.5,
                              color: active
                                  ? Colors.white70
                                  : (closed ? const Color(0xFFEF4444) : AppColors.getTextSubtitle(context)),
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
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: daySlots.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'لەم ڕۆژەدا هیچ کاتێک بەردەست نییە',
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 12.5,
                            color: AppColors.getTextSubtitle(context),
                          ),
                        ),
                      ),
                    )
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: daySlots.map((s) {
                        final taken = s['taken'] == true;
                        final booked = (s['booked'] as num?)?.toInt() ?? 0;
                        final cap = (s['capacity'] as num?)?.toInt() ?? 1;
                        final time12 = TimeFormatUtils.format12TimeString(
                          s['time']?.toString(),
                        );
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: (taken ? const Color(0xFFEF4444) : const Color(0xFF10B981))
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            taken
                                ? '$time12 • گیراوە'
                                : '$time12 ($booked/$cap)',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: taken ? const Color(0xFFDC2626) : const Color(0xFF059669),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
            ),
            const SizedBox(height: 18),
          ],

          // Upcoming Scheduled Deliveries
          Text(
            'گەیاندنە کات-دیاریکراوەکان (${_driverUpcoming.length})',
            style: TextStyle(
              fontFamily: 'Rabar',
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.getTextTitle(context),
            ),
          ),
          const SizedBox(height: 10),
          if (_driverUpcoming.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.getBorder(context)),
              ),
              child: Center(
                child: Text(
                  'هیچ گەیاندنێکی کات-دیاریکراو نییە',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12.5,
                    color: AppColors.getTextSubtitle(context),
                  ),
                ),
              ),
            )
          else
            ..._driverUpcoming.map((u) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.getSurface(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.getBorder(context)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Iconsax.calendar_tick, color: Color(0xFF0D9488), size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '#${u['id']}  •  ${u['patient_name'] ?? 'نەخۆش'}',
                              style: TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.getTextTitle(context),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'کات: ${DateFormatUtils.formatLocalizedDateTime12(u['scheduled_at'], localeCode: _localeCode())}',
                              style: const TextStyle(
                                fontFamily: 'Rabar',
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0D9488),
                              ),
                            ),
                            if ((u['address'] ?? '').toString().isNotEmpty)
                              Text(
                                u['address'].toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11.5,
                                  color: AppColors.getTextSubtitle(context),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),

          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'خشتەی دەوامی هەفتانە',
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextTitle(context),
                  ),
                ),
              ),
              Text(
                'داگرە بۆ گۆڕینی کات',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11,
                  color: AppColors.getTextSubtitle(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._driverWeek.map((row) {
            final isAvail = row['is_available'] == true || row['is_available'] == 1;
            final dayName = dayTranslations[row['day_of_week']] ?? row['day_of_week'].toString();
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _editDriverScheduleDay(row, dayTranslations),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.getSurface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.getBorder(context)),
                ),
                child: Row(
                  children: [
                    Icon(
                      isAvail ? Iconsax.clock : Iconsax.close_circle,
                      size: 18,
                      color: isAvail ? const Color(0xFF2563EB) : Colors.grey,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        dayName,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.getTextTitle(context),
                        ),
                      ),
                    ),
                    if (isAvail)
                      Text(
                        TimeFormatUtils.format12Range(
                          row['start_time']?.toString(),
                          row['end_time']?.toString(),
                        ),
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF2563EB),
                        ),
                      )
                    else
                      const Text(
                        'پشووە',
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                    const SizedBox(width: 8),
                    const Icon(Iconsax.edit_2, size: 15, color: Color(0xFF2563EB)),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDriverLeaveSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFD97706).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Iconsax.calendar_tick,
                  size: 16,
                  color: Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'driver_my_leaves_title'.tr(),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextTitle(context),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _openRequestLeaveSheet,
                icon: const Icon(
                  Iconsax.calendar_add,
                  size: 15,
                  color: Color(0xFFD97706),
                ),
                label: Text(
                  'driver_request_leave_btn'.tr(),
                  style: const TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFD97706),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFD97706)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          if (_driverLeaves.isNotEmpty) ...[
            const SizedBox(height: 10),
            ..._driverLeaves.take(5).map((l) {
              final status = (l['status'] ?? 'pending').toString();
              final leaveType = (l['leave_type'] ?? 'leave').toString();
              final leaveCat = (l['leave_category'] ?? 'regular').toString();
              final start = (l['leave_date'] ?? '').toString();
              final end = (l['end_date'] ?? '').toString();
              final sTime = (l['start_time'] ?? '').toString();
              final eTime = (l['end_time'] ?? '').toString();
              final reason = (l['reason'] ?? '').toString().trim();
              final attachmentUrl = (l['attachment_url'] ?? '').toString().trim();
              final isPaid = l['is_paid'] != false;
              final deduction = double.tryParse('${l['deduction_amount'] ?? 0}') ?? 0;

              final sTime12 = sTime.isNotEmpty
                  ? TimeFormatUtils.format12TimeString(sTime, localeCode: _localeCode())
                  : '';
              final eTime12 = eTime.isNotEmpty
                  ? TimeFormatUtils.format12TimeString(eTime, localeCode: _localeCode())
                  : '';
              final dateLabel = (end.isNotEmpty && end != start)
                  ? '$start $sTime12 → $end $eTime12'
                  : '$start ($sTime12 - $eTime12)';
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
              final catLabel = leaveType == 'absent'
                  ? 'admin_staff_schedule_leave_type_absent'.tr()
                  : switch (leaveCat) {
                      'sick' => 'leave_cat_sick'.tr(),
                      'emergency' => 'leave_cat_emergency'.tr(),
                      'shift_swap' => 'leave_cat_shift_swap'.tr(),
                      _ => 'leave_cat_regular'.tr(),
                    };

              return Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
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
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '$catLabel • $statusLabel',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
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
                      ],
                    ),
                    if (status == 'approved') ...[
                      const SizedBox(height: 4),
                      Text(
                        isPaid
                            ? 'leave_paid_badge'.tr()
                            : (deduction > 0
                                  ? '${'leave_unpaid_badge'.tr()} (${_formatIqd(deduction)})'
                                  : 'leave_unpaid_badge'.tr()),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: isPaid
                              ? const Color(0xFF059669)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                    if (reason.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        reason,
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          color: AppColors.getTextTitle(context),
                        ),
                      ),
                    ],
                    if (attachmentUrl.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          ApiClient.getImageUrl(attachmentUrl),
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Future<void> _openRequestLeaveSheet() async {
    var category = 'regular';
    var fromDate = DateTime.now();
    var toDate = DateTime.now();
    var fromTime = const TimeOfDay(hour: 8, minute: 0);
    var toTime = const TimeOfDay(hour: 16, minute: 0);
    final reasonCtrl = TextEditingController();
    String? attachmentPath;
    var compressing = false;
    var submitting = false;

    String fmtDate(DateTime dt) => intl.DateFormat('yyyy-MM-dd', 'en').format(dt);
    String fmtTime24(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    final categories = [
      ('regular', 'leave_cat_regular'.tr(), const Color(0xFF2563EB)),
      ('sick', 'leave_cat_sick'.tr(), const Color(0xFFEF4444)),
      ('emergency', 'leave_cat_emergency'.tr(), const Color(0xFFD97706)),
      ('shift_swap', 'leave_cat_shift_swap'.tr(), const Color(0xFF7C3AED)),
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
                  'driver_request_leave_btn'.tr(),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextTitle(ctx),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'leave_category_label'.tr(),
                  style: TextStyle(
                    fontFamily: 'Rabar',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getTextSubtitle(ctx),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: categories.map((cat) {
                    final selected = category == cat.$1;
                    return GestureDetector(
                      onTap: () => setModalState(() => category = cat.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? cat.$3
                              : AppColors.getBackground(ctx),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? cat.$3
                                : AppColors.getBorder(ctx),
                          ),
                        ),
                        child: Text(
                          cat.$2,
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11.5,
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
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: fromDate,
                            firstDate: DateTime.now().subtract(
                              const Duration(days: 1),
                            ),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (picked != null) {
                            setModalState(() {
                              fromDate = picked;
                              if (toDate.isBefore(fromDate)) toDate = fromDate;
                            });
                          }
                        },
                        icon: const Icon(Iconsax.calendar_1, size: 14),
                        label: Text(
                          '${'admin_staff_schedule_leave_from'.tr()}: ${fmtDate(fromDate)}',
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: fromTime,
                          );
                          if (picked != null) {
                            setModalState(() => fromTime = picked);
                          }
                        },
                        icon: const Icon(Iconsax.clock, size: 14),
                        label: Text(
                          '${'leave_start_time'.tr()}: ${TimeFormatUtils.formatTimeOfDay12(fromTime, localeCode: _localeCode())}',
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: toDate,
                            firstDate: fromDate,
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (picked != null) {
                            setModalState(() => toDate = picked);
                          }
                        },
                        icon: const Icon(Iconsax.calendar_1, size: 14),
                        label: Text(
                          '${'admin_staff_schedule_leave_to'.tr()}: ${fmtDate(toDate)}',
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: toTime,
                          );
                          if (picked != null) {
                            setModalState(() => toTime = picked);
                          }
                        },
                        icon: const Icon(Iconsax.clock, size: 14),
                        label: Text(
                          '${'leave_end_time'.tr()}: ${TimeFormatUtils.formatTimeOfDay12(toTime, localeCode: _localeCode())}',
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'leave_attachment_label'.tr(),
                        style: TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.getTextTitle(ctx),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: compressing
                          ? null
                          : () async {
                              setModalState(() => compressing = true);
                              final path = await ImageCompressHelper.pickAndCompress(
                                source: ImageSource.gallery,
                              );
                              if (ctx.mounted) {
                                setModalState(() {
                                  compressing = false;
                                  if (path != null) attachmentPath = path;
                                });
                              }
                            },
                      icon: const Icon(Iconsax.gallery, size: 14),
                      label: Text('visit_report_gallery'.tr()),
                    ),
                  ],
                ),
                if (compressing) const LinearProgressIndicator(),
                if (attachmentPath != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(attachmentPath!),
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: GestureDetector(
                            onTap: () => setModalState(() => attachmentPath = null),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          final reason = reasonCtrl.text.trim();
                          if (reason.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'driver_leave_reason_required'.tr(),
                                  style: const TextStyle(fontFamily: 'Rabar'),
                                ),
                                backgroundColor: const Color(0xFFEF4444),
                              ),
                            );
                            return;
                          }
                          setModalState(() => submitting = true);
                          try {
                            final fields = {
                              'leave_category': category,
                              'leave_date': fmtDate(fromDate),
                              'start_time': fmtTime24(fromTime),
                              'end_date': fmtDate(toDate),
                              'end_time': fmtTime24(toTime),
                              'reason': reason,
                            };
                            final res = attachmentPath != null
                                ? await ApiClient.uploadMultipart(
                                    '/driver/leaves',
                                    fields: fields,
                                    fileField: 'attachment',
                                    filePath: attachmentPath,
                                  )
                                : await ApiClient.post(
                                    '/driver/leaves',
                                    body: fields,
                                  );
                            if (!ctx.mounted) return;
                            if (res.statusCode == 201 || res.statusCode == 200) {
                              Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'driver_leave_submitted_ok'.tr(),
                                      style: const TextStyle(fontFamily: 'Rabar'),
                                    ),
                                    backgroundColor: const Color(0xFF059669),
                                  ),
                                );
                                await _loadDriverSchedule();
                              }
                            } else {
                              setModalState(() => submitting = false);
                              final msg = jsonDecode(res.body)['message']?.toString() ?? 'Error';
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    msg,
                                    style: const TextStyle(fontFamily: 'Rabar'),
                                  ),
                                  backgroundColor: const Color(0xFFEF4444),
                                ),
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setModalState(() => submitting = false);
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD97706),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'driver_request_leave_btn'.tr(),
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

  Future<void> _editDriverScheduleDay(
    Map<String, dynamic> dayRow,
    Map<String, String> dayTranslations,
  ) async {
    TimeOfDay parseTime(String? raw, TimeOfDay fallback) {
      if (raw == null || !raw.contains(':')) return fallback;
      final parts = raw.split(':');
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h == null || m == null) return fallback;
      return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
    }

    String fmtTime(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    TimeOfDay start = parseTime(
      dayRow['start_time']?.toString(),
      const TimeOfDay(hour: 8, minute: 0),
    );
    TimeOfDay end = parseTime(
      dayRow['end_time']?.toString(),
      const TimeOfDay(hour: 22, minute: 0),
    );
    bool isAvail = dayRow['is_available'] == true || dayRow['is_available'] == 1;
    bool applyAll = false;
    bool saving = false;
    String? errMsg;
    final dayTitle = dayTranslations[dayRow['day_of_week']] ?? dayRow['day_of_week'].toString();

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget timeCard(String label, TimeOfDay val, ValueChanged<TimeOfDay> onPick) {
            return Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: val,
                    builder: (c, child) => MediaQuery(
                      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: false),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  );
                  if (picked != null) setSheetState(() => onPick(picked));
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.getBackground(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.getBorder(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: TextStyle(fontFamily: 'Rabar', fontSize: 11, color: AppColors.getTextSubtitle(context))),
                      const SizedBox(height: 4),
                      Text(
                        TimeFormatUtils.formatTimeOfDay12(val),
                        style: const TextStyle(fontFamily: 'Rabar', fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return AppBottomSheetContainer(
            backgroundColor: AppColors.getSurface(ctx),
            horizontalPadding: 20,
            topPadding: 14,
            extraBottomPadding: 20,
            topRadius: 24,
            showDragHandle: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 2),
                Text(
                  'ڕێکخستنی دەوامی $dayTitle',
                  style: TextStyle(fontFamily: 'Rabar', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.getTextTitle(context)),
                ),
                const SizedBox(height: 14),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: isAvail,
                  activeTrackColor: const Color(0xFF2563EB),
                  title: const Text('ئامادەبوون لەم ڕۆژەدا', style: TextStyle(fontFamily: 'Rabar', fontSize: 13.5, fontWeight: FontWeight.w600)),
                  onChanged: (v) => setSheetState(() => isAvail = v),
                ),
                if (isAvail) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      timeCard('کاتی دەستپێک', start, (v) => start = v),
                      const SizedBox(width: 10),
                      timeCard('کاتی کۆتایی', end, (v) => end = v),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: applyAll,
                  activeColor: const Color(0xFF2563EB),
                  onChanged: (v) => setSheetState(() => applyAll = v ?? false),
                  title: const Text('جێبەجێکردن بۆ هەموو ڕۆژەکانی هەفتە', style: TextStyle(fontFamily: 'Rabar', fontSize: 12.5)),
                ),
                if (errMsg != null) ...[
                  Text(errMsg!, style: const TextStyle(fontFamily: 'Rabar', fontSize: 12, color: Color(0xFFEF4444))),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            setSheetState(() {
                              saving = true;
                              errMsg = null;
                            });
                            final updatedWeek = _driverWeek.map((r) => Map<String, dynamic>.from(r)).toList();
                            final sStr = fmtTime(start);
                            final eStr = fmtTime(end);
                            for (final row in updatedWeek) {
                              if (applyAll || row['day_of_week'] == dayRow['day_of_week']) {
                                row['is_available'] = isAvail;
                                row['start_time'] = sStr;
                                row['end_time'] = eStr;
                              }
                            }
                            try {
                              final res = await ApiClient.post('/driver/schedule', body: {'schedules': updatedWeek});
                              if (!ctx.mounted) return;
                              if (res.statusCode == 200) {
                                Navigator.pop(ctx);
                                _loadDriverSchedule();
                                _loadDashboard(silent: true);
                              } else {
                                setSheetState(() {
                                  saving = false;
                                  errMsg = 'نەتوانرا پاشەکەوت بکرێت';
                                });
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(() {
                                  saving = false;
                                  errMsg = '$e';
                                });
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                        : const Text('پاشەکەوتکردن', style: TextStyle(fontFamily: 'Rabar', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildProfileTab(bool isDark) {
    final phone = (_driver['phone'] ?? '').toString();
    final rawPhoto = (_driver['profile_photo_url'] ?? _driver['avatar_url'] ?? '').toString().trim();
    final photoUrl = rawPhoto.isNotEmpty ? ApiClient.getImageUrl(rawPhoto) : '';
    final ageVal = int.tryParse('${_driver['age'] ?? ''}') ?? 0;
    final neighborhoodStr = (_driver['neighborhood'] ?? '').toString().trim();
    final eduLabel = DriverProfileHelper.educationLabel(_driver['education_level']);
    final skillsSummary = DriverProfileHelper.skillsSummary(_driver);

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          AppInsets.scrollableBottomClearance(context, extra: 24),
        ),
        children: [
          // Driver Details Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.getSurface(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.getBorder(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.getBorder(context)),
                      ),
                      child: photoUrl.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: Image.network(
                                photoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Icon(
                                  Iconsax.user,
                                  color: AppColors.primary,
                                  size: 24,
                                ),
                              ),
                            )
                          : Icon(Iconsax.user, color: AppColors.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _driver['applicant_role'] == 'courier'
                            ? 'زانیاری تیمی گەیاندنی تەندروستی'
                            : 'زانیاری ئەندامی تیمی پزیشکی گەڕۆک',
                        style: const TextStyle(
                          fontFamily: 'Rabar',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                _buildInfoRow('ناو', (_driver['name'] ?? '').toString()),
                if (ageVal > 0) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow('تەمەن', '$ageVal ساڵ'),
                ],
                const SizedBox(height: 10),
                _buildInfoRow(
                  'پسپۆڕی',
                  _applicantRoleLabel(_driver['applicant_role']?.toString()),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'ژمارەی مۆبایل',
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 12.5,
                        color: AppColors.getTextSubtitle(context),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '\u200E$phone',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildInfoRow('شار', (_driver['city'] ?? 'هەولێر').toString()),
                if (neighborhoodStr.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow('گەڕەک', neighborhoodStr),
                ],
                if (_driver['applicant_role'] == 'courier') ...[
                  const SizedBox(height: 10),
                  _buildInfoRow(
                    'ئامێری گواستنەوە',
                    _vehicleLabel(_driver['vehicle_type']?.toString()),
                  ),
                ],
                if ((_driver['work_city'] ?? '').toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow(
                    'شاری کارکردن',
                    (_driver['work_city']).toString(),
                  ),
                ],
                if ((_driver['service_areas'] ?? '').toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow(
                    'شوێنی کارکردن',
                    (_driver['service_areas']).toString(),
                  ),
                ],
                if ((_driver['plate_number'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow(
                    'ژمارەی تابلۆ',
                    (_driver['plate_number']).toString(),
                  ),
                ],
                if ((_driver['vehicle_photo_url'] ?? '').toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'وێنەی ئۆتۆمبێل',
                    style: TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 12.5,
                      color: AppColors.getTextSubtitle(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      ApiClient.getImageUrl(_driver['vehicle_photo_url'].toString()),
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                _buildInfoRow(
                  'driver_profile_field_scope'.tr(),
                  DriverProfileHelper.scopeLabel(_driver),
                ),
                if (eduLabel != null) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow('driver_profile_education'.tr(), eduLabel),
                ],
                if (skillsSummary.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow('driver_profile_skills'.tr(), skillsSummary),
                ],
                if (_driver['languages'] is List && (_driver['languages'] as List).isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow(
                    'زمانەکان',
                    (_driver['languages'] as List)
                        .whereType<Map>()
                        .map((l) {
                          final lvl = switch ('${l['level'] ?? ''}'.toLowerCase()) {
                            'native' => 'زمانی دایک',
                            'very_good' => 'زۆر باش',
                            'good' => 'باش',
                            'basic' => 'سەرەتایی',
                            _ => '${l['level'] ?? ''}',
                          };
                          return '${l['language'] ?? ''} ($lvl)';
                        })
                        .join('، '),
                  ),
                ],
                if (_driver['work_history'] is List && (_driver['work_history'] as List).isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildInfoRow(
                    'ئەزموونی کار',
                    (_driver['work_history'] as List)
                        .whereType<Map>()
                        .map((w) => [w['place_name'], w['location'], w['role_or_period']]
                            .where((x) => x != null && '$x'.trim().isNotEmpty)
                            .join(' - '))
                        .where((s) => s.isNotEmpty)
                        .join(' | '),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),
          InkWell(
            onTap: _openRequestLeaveSheet,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFFD97706).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Iconsax.calendar_add,
                      size: 20,
                      color: Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'driver_request_leave_btn'.tr(),
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'driver_my_leaves_title'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            color: AppColors.getTextSubtitle(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: Color(0xFFD97706),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: _openDriverVisitReportsHistory,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getSurface(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Iconsax.clipboard_tick,
                      size: 20,
                      color: Color(0xFF0EA5E9),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'visit_report_title'.tr(),
                          style: const TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'visit_report_driver_history_sub'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            fontSize: 11,
                            color: AppColors.getTextSubtitle(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: Color(0xFF0EA5E9),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _logout,
            icon: const Icon(Iconsax.logout, size: 18),
            label: const Text(
              'چوونەدەرەوە لە هەژمار',
              style: TextStyle(
                fontFamily: 'Rabar',
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.getSurface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.getBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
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
          const SizedBox(height: 8),
          Text(
            val,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String k, String v) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          k,
          style: TextStyle(
            fontFamily: 'Rabar',
            fontSize: 12.5,
            color: AppColors.getTextSubtitle(context),
          ),
        ),
        Flexible(
          child: Text(
            v,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontFamily: 'Rabar',
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openDriverVisitReportsHistory() async {
    List<Map<String, dynamic>> reports = [];
    var loading = true;
    var loadedOnce = false;

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          if (!loadedOnce) {
            loadedOnce = true;
            ApiClient.get('/driver/visit-reports').then((res) {
              if (!sheetCtx.mounted) return;
              if (res.statusCode == 200) {
                final decoded = jsonDecode(res.body);
                reports = (decoded['data'] as List? ?? [])
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
              }
              setModalState(() => loading = false);
            }).catchError((_) {
              if (sheetCtx.mounted) setModalState(() => loading = false);
            });
          }

          return AppBottomSheetContainer(
            backgroundColor: AppColors.getBackground(sheetCtx),
            horizontalPadding: 16,
            topPadding: 12,
            extraBottomPadding: 20,
            topRadius: 24,
            showDragHandle: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetCtx).size.height * 0.82,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'visit_report_title'.tr(),
                    style: const TextStyle(
                      fontFamily: 'Rabar',
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (reports.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(28),
                      child: Center(
                        child: Text(
                          'visit_report_empty'.tr(),
                          style: TextStyle(
                            fontFamily: 'Rabar',
                            color: AppColors.getTextSubtitle(sheetCtx),
                          ),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: reports.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => VisitReportSummaryCard(
                          report: reports[i],
                          showStaffHeader: true,
                          showPatientName: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
