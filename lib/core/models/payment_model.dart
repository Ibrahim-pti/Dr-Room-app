import 'package:flutter/widgets.dart';
import '../utils/currency.dart';
import '../utils/date_format_utils.dart';
import '../utils/time_format_utils.dart';

class PaymentMethod {
  final String id;
  final String type; // 'card', 'apple_pay', 'google_pay'
  final String last4;
  final String brand; // 'visa', 'mastercard'
  final int expiryMonth;
  final int expiryYear;
  final bool isDefault;

  PaymentMethod({
    required this.id,
    required this.type,
    required this.last4,
    required this.brand,
    required this.expiryMonth,
    required this.expiryYear,
    this.isDefault = false,
  });

  factory PaymentMethod.fromJson(Map<String, dynamic> json) {
    return PaymentMethod(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? 'card').toString(),
      last4: (json['last4'] ?? '').toString(),
      brand: (json['brand'] ?? json['title'] ?? 'unknown').toString(),
      expiryMonth: json['expiry_month'] ?? 0,
      expiryYear: json['expiry_year'] ?? 0,
      isDefault: json['is_default'] ?? json['isDefault'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'last4': last4,
    'brand': brand,
    'expiry_month': expiryMonth,
    'expiry_year': expiryYear,
    'is_default': isDefault,
  };
}

class Transaction {
  final String id;
  final double amount;
  final String currency;
  final TransactionStatus status;
  final String description;
  final DateTime createdAt;
  final String? appointmentId;
  final String? orderId;
  final String? labTestId;
  final String paymentMethod;
  final String? receiptUrl;
  final String? failureReason;

  Transaction({
    required this.id,
    required this.amount,
    required this.currency,
    required this.status,
    required this.description,
    required this.createdAt,
    this.appointmentId,
    this.orderId,
    this.labTestId,
    required this.paymentMethod,
    this.receiptUrl,
    this.failureReason,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? '').toString().toLowerCase();
    TransactionStatus parsedStatus = TransactionStatus.pending;
    if (rawStatus == 'completed' || rawStatus == 'succeeded' || rawStatus == 'paid') {
      parsedStatus = TransactionStatus.succeeded;
    } else if (rawStatus == 'processing') {
      parsedStatus = TransactionStatus.processing;
    } else if (rawStatus == 'failed') {
      parsedStatus = TransactionStatus.failed;
    } else if (rawStatus == 'canceled' || rawStatus == 'cancelled') {
      parsedStatus = TransactionStatus.canceled;
    } else if (rawStatus == 'refunded') {
      parsedStatus = TransactionStatus.refunded;
    }

    final pm = json['paymentMethod'];
    final resolvedMethod = pm is Map
        ? (pm['type'] ?? pm['brand'] ?? 'unknown').toString()
        : (json['payment_method'] ?? pm ?? 'unknown').toString();

    return Transaction(
      id: (json['id'] ?? '').toString(),
      amount: (json['amount'] ?? 0).toDouble(),
      currency: (json['currency'] ?? 'IQD').toString(),
      status: parsedStatus,
      description: (json['description'] ?? '').toString(),
      createdAt: DateTime.tryParse(
            (json['created_at'] ?? json['date'] ?? '').toString(),
          ) ??
          DateTime.now(),
      appointmentId: json['appointment_id']?.toString(),
      orderId: json['order_id']?.toString(),
      labTestId: json['lab_test_id']?.toString(),
      paymentMethod: resolvedMethod,
      receiptUrl: (json['receipt_url'] ?? json['receiptUrl'])?.toString(),
      failureReason: json['failure_reason']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'currency': currency,
    'status': status.toString().split('.').last,
    'description': description,
    'created_at': createdAt.toIso8601String(),
    'appointment_id': appointmentId,
    'order_id': orderId,
    'lab_test_id': labTestId,
    'payment_method': paymentMethod,
    'receipt_url': receiptUrl,
    'failure_reason': failureReason,
  };

  String get formattedAmount => Currency.format(amount);

  String formattedDateFor(String localeCode) =>
      DateFormatUtils.formatShortDate(createdAt, localeCode: localeCode);

  String formattedTimeFor(String localeCode) =>
      TimeFormatUtils.format12HourMinute(
        createdAt.hour,
        createdAt.minute,
        localeCode: localeCode,
      );

  String formattedDateTimeFor(String localeCode) =>
      '${formattedDateFor(localeCode)} • ${formattedTimeFor(localeCode)}';

  String get formattedDate => formattedDateFor('ckb');
  String get formattedTime => formattedTimeFor('ckb');
}

enum TransactionStatus {
  pending,
  processing,
  succeeded,
  failed,
  canceled,
  refunded,
}

extension TransactionStatusExt on TransactionStatus {
  String get displayName {
    switch (this) {
      case TransactionStatus.pending:
        return 'Pending';
      case TransactionStatus.processing:
        return 'Processing';
      case TransactionStatus.succeeded:
        return 'Completed';
      case TransactionStatus.failed:
        return 'Failed';
      case TransactionStatus.canceled:
        return 'Canceled';
      case TransactionStatus.refunded:
        return 'Refunded';
    }
  }

  String get kurdiName {
    switch (this) {
      case TransactionStatus.pending:
        return 'چاوەڕێدان';
      case TransactionStatus.processing:
        return 'لە پرۆسەدا';
      case TransactionStatus.succeeded:
        return 'تەواو بوو';
      case TransactionStatus.failed:
        return 'شکست هێنا';
      case TransactionStatus.canceled:
        return 'لەبیر کرا';
      case TransactionStatus.refunded:
        return 'گێڕانەوە کرا';
    }
  }

  String localizedName(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode.toLowerCase();
    return switch (lang) {
      'en' => displayName,
      'ar' => switch (this) {
        TransactionStatus.pending => 'قيد الانتظار',
        TransactionStatus.processing => 'قيد المعالجة',
        TransactionStatus.succeeded => 'مكتمل',
        TransactionStatus.failed => 'فشل',
        TransactionStatus.canceled => 'ملغي',
        TransactionStatus.refunded => 'مسترد',
      },
      'kmr' => switch (this) {
        TransactionStatus.pending => 'ل هێڤیێ',
        TransactionStatus.processing => 'د پرۆسێ دا',
        TransactionStatus.succeeded => 'تمام بوو',
        TransactionStatus.failed => 'سەرنەکەفت',
        TransactionStatus.canceled => 'هەڵوەشاندی',
        TransactionStatus.refunded => 'هاتە ڤەگەڕاندن',
      },
      _ => kurdiName,
    };
  }
}

class PaymentIntent {
  final String clientSecret;
  final String paymentIntentId;
  final double amount;
  final String currency;
  final String description;
  final Map<String, dynamic>? metadata;

  PaymentIntent({
    required this.clientSecret,
    required this.paymentIntentId,
    required this.amount,
    required this.currency,
    required this.description,
    this.metadata,
  });

  factory PaymentIntent.fromJson(Map<String, dynamic> json) {
    return PaymentIntent(
      clientSecret: (json['clientSecret'] ?? '').toString(),
      paymentIntentId: (json['paymentIntentId'] ?? json['id'] ?? '').toString(),
      amount: (json['amount'] ?? 0).toDouble(),
      currency: (json['currency'] ?? 'IQD').toString(),
      description: (json['description'] ?? '').toString(),
      metadata: json['metadata'],
    );
  }
}

class Refund {
  final String id;
  final String transactionId;
  final double amount;
  final String reason;
  final DateTime createdAt;
  final RefundStatus status;

  Refund({
    required this.id,
    required this.transactionId,
    required this.amount,
    required this.reason,
    required this.createdAt,
    required this.status,
  });

  factory Refund.fromJson(Map<String, dynamic> json) {
    return Refund(
      id: json['id'] ?? '',
      transactionId: json['transaction_id'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      reason: json['reason'] ?? '',
      createdAt: DateTime.parse(json['created_at'] ?? DateTime.now().toIso8601String()),
      status: RefundStatus.values.firstWhere(
        (e) => e.toString() == 'RefundStatus.${json['status']}',
        orElse: () => RefundStatus.pending,
      ),
    );
  }
}

enum RefundStatus {
  pending,
  succeeded,
  failed,
}