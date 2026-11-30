import 'package:flutter_test/flutter_test.dart';
import 'package:dr_room/features/admin/services/expenses_pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ExpensesPdfService generates valid multi-page PDF with budget and ledger', () async {
    const categories = [
      'salaries',
      'transport',
      'lab_supplies',
      'marketing',
      'maintenance',
      'rent',
      'other',
    ];

    final expenses = List.generate(35, (i) {
      return {
        'id': i + 1,
        'title': 'خەرجی تاقیکردنەوە #$i 🧾',
        'category': categories[i % categories.length],
        'amount': 25000 * ((i % 4) + 1),
        'expense_date': '2026-11-${((i % 28) + 1).toString().padLeft(2, '0')}',
        'notes': i.isEven ? 'تێبینی وەسڵ #$i' : '',
        'creator': {'id': 1, 'name': 'Admin'},
      };
    });

    final doc = await ExpensesPdfService.generate({
      'summary': {
        'period': '2026-11',
        'period_mode': 'month',
        'year': 2026,
        'month': 11,
        'total_expenses': 725000,
        'month_expenses': 725000,
        'expenses_count': 35,
        'total_commission_revenue': 287928,
        'total_gross_volume': 567600,
        'completed_orders_count': 16,
        'net_profit': -437072,
        'monthly_budget': 1000000,
        'budget_remaining': 275000,
        'budget_used_percent': 72.5,
        'by_category': [
          {'category': 'other', 'total_amount': 500000, 'count': 10, 'percent': 69.0},
          {'category': 'salaries', 'total_amount': 200000, 'count': 15, 'percent': 27.6},
          {'category': 'transport', 'total_amount': 25000, 'count': 10, 'percent': 3.4},
        ],
      },
      'expenses': expenses,
      'filters': {
        'period_mode': 'month',
        'year': 2026,
        'month': 11,
        'category': 'all',
        'search': '',
      },
      'truncated': false,
      'generated_at': '2026-11-30 22:50',
    });

    final bytes = await doc.save();
    expect(bytes.length, greaterThan(1500));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('ExpensesPdfService handles day, date-range, all-time, over-budget and empty states', () async {
    final scenarios = <Map<String, dynamic>>[
      {
        'summary': {
          'period_mode': 'day',
          'year': 2026,
          'month': 11,
          'from': '2026-11-30',
          'to': '2026-11-30',
          'total_expenses': 120000,
          'month_expenses': 1150000,
          'expenses_count': 2,
          'total_commission_revenue': 200000,
          'total_gross_volume': 450000,
          'completed_orders_count': 5,
          'net_profit': 80000,
          'monthly_budget': 1000000,
          'budget_remaining': -150000,
          'budget_used_percent': 115.0,
          'by_category': [
            {'category': 'lab_supplies', 'total_amount': 120000, 'count': 2, 'percent': 100.0},
          ],
        },
        'expenses': [
          {
            'id': 101,
            'title': 'کەلوپەلی تاقیگە',
            'category': 'lab_supplies',
            'amount': 120000,
            'expense_date': '2026-11-30',
            'notes': 'کڕینی ڕۆژانە',
          },
        ],
        'filters': {
          'period_mode': 'day',
          'from': '2026-11-30',
          'to': '2026-11-30',
          'category': 'lab_supplies',
          'search': 'تاقیگە',
        },
      },
      {
        'summary': {
          'period_mode': 'range',
          'year': 2026,
          'month': 11,
          'from': '2026-11-01',
          'to': '2026-11-15',
          'total_expenses': 0,
          'expenses_count': 0,
          'total_commission_revenue': 0,
          'total_gross_volume': 0,
          'completed_orders_count': 0,
          'net_profit': 0,
          'monthly_budget': 0,
          'by_category': [],
        },
        'expenses': [],
        'filters': {'period_mode': 'range', 'from': '2026-11-01', 'to': '2026-11-15'},
      },
      {
        'summary': {
          'period': 'all',
          'period_mode': 'all',
          'total_expenses': 50000,
          'expenses_count': 1,
          'total_commission_revenue': 100000,
          'total_gross_volume': 250000,
          'completed_orders_count': 3,
          'net_profit': 50000,
          'monthly_budget': 0,
          'by_category': [],
        },
        'expenses': [
          {
            'id': 1,
            'title': 'General Expense',
            'category': 'other',
            'amount': 50000,
            'expense_date': '2026-10-01',
          },
        ],
        'filters': {'period_mode': 'all'},
        'truncated': true,
      },
    ];

    for (final payload in scenarios) {
      final doc = await ExpensesPdfService.generate(payload);
      final bytes = await doc.save();
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
  });
}
