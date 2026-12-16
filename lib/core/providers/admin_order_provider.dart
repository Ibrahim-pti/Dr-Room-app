import 'dart:convert';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import '../utils/api_client.dart';

class AdminOrderProvider with ChangeNotifier {
  List<dynamic> _orders = [];
  List<dynamic> _nurses = [];
  bool _isLoading = false;
  String? _error;

  List<dynamic> get orders => _orders;
  List<dynamic> get nurses => _nurses;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> fetchOrders() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await ApiClient.get('/admin/orders');
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _orders = data['orders'] ?? [];
      } else {
        _error = 'Failed to load orders: ${response.statusCode}';
      }
    } catch (e) {
      _error = 'Error connecting to server: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchNurses() async {
    try {
      final response = await ApiClient.get('/admin/nurses');
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List nursesList = data is List ? data : (data['data'] ?? []);
        _nurses = nursesList
            // If you want only approved nurses, keep this. For testing, let's allow all or check if status is approved or null
            .where((n) => n['status'] == 'approved' || n['status'] == null || n['status'] == 'pending' || n['status'] == 'active')
            .toList();
        notifyListeners();
      }
    } catch (e) {
      // Ignore or handle
    }
  }

  Future<bool> assignNurse(int orderId, int nurseId) async {
    _error = null;
    try {
      final response = await ApiClient.patch(
        '/admin/orders/$orderId/assign-nurse',
        body: {'nurse_id': nurseId},
      );

      if (response.statusCode == 200) {
        await fetchOrders();
        return true;
      }
      _error = _extractError(response.body, 'admin_assign_nurse_failed'.tr(args: ['${response.statusCode}']));
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'connection_error_with_msg'.tr(args: ['$e']);
      notifyListeners();
      return false;
    }
  }

  Future<bool> assignDriver(int orderId, int driverId, {double? deliveryFee}) async {
    _error = null;
    try {
      final response = await ApiClient.patch(
        '/admin/orders/$orderId/assign-driver',
        body: {
          'driver_id': driverId,
          'delivery_fee': ?deliveryFee,
        },
      );

      if (response.statusCode == 200) {
        await fetchOrders();
        return true;
      }
      _error = _extractError(response.body, 'admin_assign_driver_failed'.tr(args: ['${response.statusCode}']));
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'connection_error_with_msg'.tr(args: ['$e']);
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateStatus(int orderId, String status) async {
    _error = null;
    try {
      final response = await ApiClient.patch(
        '/admin/orders/$orderId/status',
        body: {'status': status},
      );

      if (response.statusCode == 200) {
        await fetchOrders();
        return true;
      }
      _error = _extractError(response.body, 'admin_update_status_failed'.tr(args: ['${response.statusCode}']));
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'connection_error_with_msg'.tr(args: ['$e']);
      notifyListeners();
      return false;
    }
  }

  String _extractError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['message'] != null && decoded['message'].toString().trim().isNotEmpty) {
        return decoded['message'].toString();
      }
    } catch (_) {}
    return fallback;
  }
}