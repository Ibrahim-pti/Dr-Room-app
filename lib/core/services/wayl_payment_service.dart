import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';

import '../utils/api_client.dart';

class WaylPaymentResult {
  final bool isSuccess;
  final bool isCancelled;
  final String? referenceCode;
  final String? gatewayName;
  final String? paymentMethod;
  final String? errorMessage;

  const WaylPaymentResult({
    required this.isSuccess,
    this.isCancelled = false,
    this.referenceCode,
    this.gatewayName,
    this.paymentMethod,
    this.errorMessage,
  });

  factory WaylPaymentResult.success({
    required String referenceCode,
    String? gatewayName,
    String? paymentMethod,
  }) {
    return WaylPaymentResult(
      isSuccess: true,
      referenceCode: referenceCode,
      gatewayName: gatewayName,
      paymentMethod: paymentMethod,
    );
  }

  factory WaylPaymentResult.cancelled() {
    return WaylPaymentResult(
      isSuccess: false,
      isCancelled: true,
      errorMessage: 'wayl_cancelled_msg'.tr(),
    );
  }

  factory WaylPaymentResult.failure(String error) {
    return WaylPaymentResult(
      isSuccess: false,
      errorMessage: error,
    );
  }
}

class WaylCheckoutSession {
  final String referenceId;
  final String paymentUrl;
  final String status;
  final int amount;
  final String currency;

  const WaylCheckoutSession({
    required this.referenceId,
    required this.paymentUrl,
    required this.status,
    required this.amount,
    required this.currency,
  });
}

class WaylStatusResponse {
  final String referenceId;
  final String status;
  final String waylStatus;
  final bool paid;
  final bool failed;
  final String? paymentMethod;

  const WaylStatusResponse({
    required this.referenceId,
    required this.status,
    required this.waylStatus,
    required this.paid,
    required this.failed,
    this.paymentMethod,
  });
}

/// Client service that communicates with DrRoom's Laravel backend for Wayl
/// checkout links, status polling, and cancellation without exposing merchant secrets.
class WaylPaymentService {
  WaylPaymentService._internal();
  static final WaylPaymentService instance = WaylPaymentService._internal();

  static const String callbackPath = '/payment/wayl/callback';

  /// Returns true when the selected checkout method requires online Wayl payment.
  static bool isOnlineMethod(String method) {
    final lower = method.trim().toLowerCase();
    if (lower.isEmpty) return false;

    // Check explicit online gateways before checking "cash", since "zaincash"
    // contains the substring "cash".
    if (lower.contains('fib') ||
        lower.contains('fastpay') ||
        lower.contains('فاستپەی') ||
        lower.contains('zain') ||
        lower.contains('زەین') ||
        lower.contains('qi') ||
        lower.contains('کی کارد') ||
        lower.contains('wayl') ||
        lower.contains('online') ||
        lower.contains('ئۆنلاین') ||
        lower.contains('الإنترنت') ||
        lower.contains('card') ||
        lower.contains('visa') ||
        lower.contains('master') ||
        lower.contains('stripe')) {
      return true;
    }

    return false;
  }

  /// Friendly gateway display title shown in the WebView header.
  static String displayTitleForMethod(String method) {
    final lower = method.trim().toLowerCase();
    if (lower.contains('fib')) return 'First Iraqi Bank (FIB)';
    if (lower.contains('fastpay') || lower.contains('فاستپەی')) return 'FastPay';
    if (lower.contains('zain') || lower.contains('زەین')) return 'ZainCash';
    if (lower.contains('qi') || lower.contains('کی کارد')) return 'Qi Card / Bank Card';
    if (lower.contains('card') || lower.contains('visa') || lower.contains('master')) {
      return 'Visa / MasterCard';
    }
    return 'Wayl Online Payment';
  }

  /// Convert a double IQD value into the positive integer Wayl expects.
  static int formatAmountIqd(double amount) {
    final rounded = amount.round();
    return rounded > 0 ? rounded : 1;
  }

  /// Extract a reference ID from a Wayl callback URL if present.
  static String? extractReferenceFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final raw = uri.queryParameters['referenceId'] ?? uri.queryParameters['reference'];
    if (raw == null || raw.trim().isEmpty) return null;
    final cleaned = raw.trim().split('/').first.split('?').first.trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  /// Ask our backend to create a Wayl payment link and return its checkout URL.
  Future<WaylCheckoutSession> createLink({
    required double amount,
    required String title,
    String? description,
    required String paymentMethod,
    List<Map<String, dynamic>>? items,
    String? customerPhone,
    int? orderId,
  }) async {
    final payload = <String, dynamic>{
      'amount': formatAmountIqd(amount),
      'currency': 'IQD',
      'title': title,
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
      'payment_method': paymentMethod,
      if (items != null && items.isNotEmpty) 'items': items,
      if (customerPhone != null && customerPhone.trim().isNotEmpty)
        'customer_phone': customerPhone.trim(),
      'order_id': ?orderId,
    };

    final response = await ApiClient.post('/payments/wayl/create-link', body: payload);
    Map<String, dynamic> data = {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    } catch (_) {}

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true &&
        (data['payment_url']?.toString().isNotEmpty ?? false)) {
      return WaylCheckoutSession(
        referenceId: data['reference_id'].toString(),
        paymentUrl: data['payment_url'].toString(),
        status: (data['status'] ?? 'pending').toString(),
        amount: int.tryParse('${data['amount'] ?? ''}') ?? formatAmountIqd(amount),
        currency: (data['currency'] ?? 'IQD').toString(),
      );
    }

    final message = data['message']?.toString().trim();
    throw Exception(
      (message != null && message.isNotEmpty)
          ? message
          : 'wayl_create_link_failed'.tr(args: ['${response.statusCode}']),
    );
  }

  /// Poll the backend (which queries Wayl live) for the current link status.
  Future<WaylStatusResponse> checkPaymentStatus(String referenceId) async {
    final response = await ApiClient.get('/payments/wayl/status/$referenceId');
    Map<String, dynamic> data = {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    } catch (_) {}

    if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
      return WaylStatusResponse(
        referenceId: (data['reference_id'] ?? referenceId).toString(),
        status: (data['status'] ?? 'pending').toString(),
        waylStatus: (data['wayl_status'] ?? 'Created').toString(),
        paid: data['paid'] == true,
        failed: data['failed'] == true,
        paymentMethod: data['payment_method']?.toString(),
      );
    }

    throw Exception(data['message']?.toString() ?? 'wayl_status_check_failed'.tr());
  }

  /// Notify our backend that the user explicitly cancelled this payment attempt.
  Future<bool> cancelPayment(String referenceId) async {
    try {
      final response = await ApiClient.post('/payments/wayl/cancel/$referenceId');
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('Wayl cancelPayment error: $e');
      return false;
    }
  }
}
