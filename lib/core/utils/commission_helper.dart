import 'package:intl/intl.dart';

/// Shared fixed-IQD-per-order commission calculations & formatting helpers.
class CommissionHelper {
  CommissionHelper._();

  static double parseNum(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  static String formatNumber(num value) =>
      NumberFormat('#,##0').format(value.round());

  static String formatIqd(num value, {String currency = 'د.ع'}) =>
      '${formatNumber(value)} $currency';

  /// Formats a numeric field input cleanly without trailing `.0`.
  static String formatInputNumber(dynamic v) {
    final d = parseNum(v);
    return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
  }

  /// Calculates order commission cleanly:
  /// - Uses stored `commission_amount` when present (capped at order total).
  /// - Supports legacy `commission_type == 'percent'` orders accurately.
  /// - Otherwise treats `rateOrFee` as fixed IQD per completed order (capped at total).
  static double calculateOrderCommission({
    required double totalPrice,
    double storedAmount = 0.0,
    double rateOrFee = 0.0,
    double fallbackCategoryFee = 0.0,
    String commissionType = 'fixed',
  }) {
    final total = totalPrice < 0 ? 0.0 : totalPrice;
    if (storedAmount > 0) {
      return storedAmount > total ? total : storedAmount;
    }

    final effective = rateOrFee > 0 ? rateOrFee : fallbackCategoryFee;
    if (effective <= 0) return 0.0;

    if (commissionType == 'percent') {
      final pct = (total * (effective > 100 ? 100 : effective)) / 100.0;
      return double.parse(pct.toStringAsFixed(2));
    }

    final capped = effective > total ? total : effective;
    return double.parse(capped.toStringAsFixed(2));
  }

  static double calculateProviderNet({
    required double totalPrice,
    required double commissionAmount,
    double? storedNet,
  }) {
    if (storedNet != null && storedNet > 0) {
      return storedNet;
    }
    final net = totalPrice - commissionAmount;
    return double.parse((net < 0 ? 0.0 : net).toStringAsFixed(2));
  }
}
