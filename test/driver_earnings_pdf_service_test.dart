import 'package:dr_room/core/services/driver_earnings_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DriverEarningsPdfService builds valid monthly and daily PDFs', () async {
    final driver = {
      'id': 12,
      'name': 'yahya',
      'phone': '07501234567',
      'city': 'هەولێر',
      'applicant_role': 'phlebotomist',
    };

    final orders = [
      {
        'id': 101,
        'order_number': '#101',
        'is_lab': true,
        'is_nursing': false,
        'payment_method': 'cash',
        'is_cash': true,
        'is_settled': false,
        'total_price': 15000,
        'delivery_fee': 2500,
        'delivered_at_display': '2026-11-30 14:20',
        'patient': {'name': 'ئەحمەد'},
      },
      {
        'id': 102,
        'order_number': '#102',
        'is_lab': false,
        'is_nursing': true,
        'payment_method': 'fib',
        'is_cash': false,
        'is_settled': false,
        'total_price': 20000,
        'delivery_fee': 5000,
        'delivered_at_display': '2026-11-29 11:05',
        'patient': {'name': 'سارا'},
      },
    ];

    final monthlyFinance = {
      'selected_month': '2026-11',
      'selected_month_label': 'تشرینی دووەم (١١) 2026',
      'period_mode': 'month',
      'cash_total_collected': 15000,
      'cash_total_count': 1,
      'period_summary': {
        'period_mode': 'month',
        'month': '2026-11',
        'label': 'تشرینی دووەم (١١) 2026',
        'deliveries': 2,
        'earnings': 7500,
        'cash_count': 1,
        'cash_collected': 15000,
        'cash_delivery_fee': 2500,
        'online_count': 1,
        'online_delivery_fee': 5000,
        'lab_count': 1,
        'pharmacy_count': 0,
        'nursing_count': 1,
        'active_days_count': 2,
      },
      'daily_breakdown': [
        {
          'date': '2026-11-30',
          'label': 'دووشەممە · 2026-11-30 (ئەمڕۆ)',
          'deliveries': 1,
          'lab_count': 1,
          'pharmacy_count': 0,
          'nursing_count': 0,
          'cash_count': 1,
          'cash_collected': 15000,
          'online_count': 0,
          'earnings': 2500,
        },
        {
          'date': '2026-11-29',
          'label': 'یەکشەممە · 2026-11-29 (دوێنێ)',
          'deliveries': 1,
          'lab_count': 0,
          'pharmacy_count': 0,
          'nursing_count': 1,
          'cash_count': 0,
          'cash_collected': 0,
          'online_count': 1,
          'earnings': 5000,
        },
      ],
    };

    final monthlyPdf = await DriverEarningsPdfService.generateDocument(
      driver: driver,
      finance: monthlyFinance,
      orders: orders,
    );
    final monthlyBytes = await monthlyPdf.save();
    expect(monthlyBytes.length, greaterThan(1000));

    final dailyFinance = {
      ...monthlyFinance,
      'selected_day': '2026-11-30',
      'period_mode': 'day',
      'period_summary': {
        'period_mode': 'day',
        'month': '2026-11',
        'date': '2026-11-30',
        'label': 'دووشەممە · 2026-11-30 (ئەمڕۆ)',
        'deliveries': 1,
        'earnings': 2500,
        'cash_count': 1,
        'cash_collected': 15000,
        'cash_delivery_fee': 2500,
        'online_count': 0,
        'online_delivery_fee': 0,
        'lab_count': 1,
        'pharmacy_count': 0,
        'nursing_count': 0,
        'active_days_count': 1,
      },
    };

    final dailyPdf = await DriverEarningsPdfService.generateDocument(
      driver: driver,
      finance: dailyFinance,
      orders: [orders.first],
    );
    final dailyBytes = await dailyPdf.save();
    expect(dailyBytes.length, greaterThan(1000));
  });
}
