import 'dart:convert';
import 'dart:io';

import 'package:dr_room/core/models/appointment_model.dart';
import 'package:dr_room/core/models/payment_model.dart';
import 'package:dr_room/core/utils/date_format_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DateFormatUtils', () {
    final dec1 = DateTime(2026, 12, 1, 14, 30); // Tuesday

    test('formats months and weekdays for all 4 locales', () {
      expect(DateFormatUtils.monthName(12, localeCode: 'ckb'), 'کانوونی یەکەم');
      expect(DateFormatUtils.monthName(12, localeCode: 'kmr'), 'کانوونا ئێکەم');
      expect(DateFormatUtils.monthName(12, localeCode: 'ar'), 'كانون الأول');
      expect(
        DateFormatUtils.monthName(12, localeCode: 'en', shortEnglish: true),
        'Dec',
      );
      expect(DateFormatUtils.monthName(12, localeCode: 'en'), 'December');

      expect(
        DateFormatUtils.weekdayName(DateTime.tuesday, localeCode: 'ckb'),
        'سێشەممە',
      );
      expect(
        DateFormatUtils.weekdayName(DateTime.tuesday, localeCode: 'kmr'),
        'سێشەم',
      );
      expect(
        DateFormatUtils.weekdayName(DateTime.tuesday, localeCode: 'ar'),
        'الثلاثاء',
      );
      expect(
        DateFormatUtils.weekdayName(DateTime.tuesday, localeCode: 'en'),
        'Tuesday',
      );
    });

    test('formats composite dates with Western digits and localized names', () {
      expect(
        DateFormatUtils.formatShortDate(dec1, localeCode: 'ckb'),
        '1 کانوونی یەکەم 2026',
      );
      expect(
        DateFormatUtils.formatShortDate(dec1, localeCode: 'en'),
        'Dec 01, 2026',
      );
      expect(
        DateFormatUtils.formatMediumDate(dec1, localeCode: 'ckb'),
        'سێشەممە، 1 کانوونی یەکەم',
      );
      expect(
        DateFormatUtils.formatMonthYear(dec1, localeCode: 'ckb'),
        'کانوونی یەکەم 2026',
      );
      expect(
        DateFormatUtils.formatMonthYear(dec1, localeCode: 'kmr'),
        'کانوونا ئێکەم 2026',
      );
      expect(
        DateFormatUtils.formatShortMonthDay(
          DateTime(2026, 11, 25),
          localeCode: 'ckb',
        ),
        '25 تشرینی دووەم',
      );
      expect(
        DateFormatUtils.formatDateTime12(dec1, localeCode: 'ckb'),
        '2026/12/01 • 2:30 د.ن',
      );
      expect(
        DateFormatUtils.formatDateTime12(dec1, localeCode: 'en'),
        '2026/12/01 • 2:30 PM',
      );
    });

    test('parses reversed DD-MM-YYYY and standard dates into localized 12-hour strings', () {
      expect(
        DateFormatUtils.parseFlexibleDate('26-11-2026 01:31'),
        DateTime(2026, 11, 26, 1, 31),
      );
      expect(
        DateFormatUtils.parseFlexibleDate('٢٦/١١/٢٠٢٦ 16:05'),
        DateTime(2026, 11, 26, 16, 5),
      );
      expect(
        DateFormatUtils.formatLocalizedDateTime12('26-11-2026 01:31', localeCode: 'ckb'),
        '26 تشرینی دووەم 2026 · 1:31 شەو',
      );
      expect(
        DateFormatUtils.formatLocalizedDateTime12('2026-12-02 16:14', localeCode: 'ckb'),
        '2 کانوونی یەکەم 2026 · 4:14 ئێوارە',
      );
      expect(
        DateFormatUtils.formatLocalizedDateTime12('2026-12-02 16:14', localeCode: 'kmr'),
        '2 کانوونا ئێکەم 2026 · 4:14 ئێڤاری',
      );
      expect(
        DateFormatUtils.formatLocalizedDateTime12('2026-12-02 16:14', localeCode: 'ar'),
        '2 كانون الأول 2026 · 4:14 م',
      );
      expect(
        DateFormatUtils.formatLocalizedDateTime12('2026-12-02 16:14', localeCode: 'en'),
        'Dec 02, 2026 · 4:14 PM',
      );
      expect(
        DateFormatUtils.formatLocalizedDateTime12('26-11-2026', localeCode: 'ckb'),
        '26 تشرینی دووەم 2026',
      );
    });

    test('normalizes Eastern Arabic and Persian digits', () {
      expect(DateFormatUtils.normalizeDigits('٢٠٢٦/١٢/٠١'), '2026/12/01');
      expect(DateFormatUtils.normalizeDigits('۲۰۲۶/۱۲/۰۱'), '2026/12/01');
    });

    test('formats day labels with today/yesterday suffixes per locale', () {
      expect(
        DateFormatUtils.formatDayLabel(
          '2026-12-01',
          localeCode: 'ckb',
          todayYmd: '2026-12-01',
        ),
        'سێشەممە · 2026-12-01 (ئەمڕۆ)',
      );
      expect(
        DateFormatUtils.formatDayLabel(
          '2026-12-01',
          localeCode: 'kmr',
          todayYmd: '2026-12-01',
        ),
        'سێشەم · 2026-12-01 (ئەڤرۆ)',
      );
      expect(
        DateFormatUtils.formatDayLabel(
          '2026-12-01',
          localeCode: 'ar',
          yesterdayYmd: '2026-12-01',
        ),
        'الثلاثاء · 2026-12-01 (أمس)',
      );
      expect(
        DateFormatUtils.formatDayLabel(
          '2026-12-01',
          localeCode: 'en',
          todayYmd: '2026-12-01',
        ),
        'Tuesday · 2026-12-01 (Today)',
      );
    });
  });

  group('Model localized date helpers', () {
    final dt = DateTime(2026, 12, 1, 9, 15);
    final appt = Appointment(
      id: 1,
      doctorId: 2,
      patientId: 3,
      appointmentDate: dt,
      fee: 25000,
      type: AppointmentType.values.first,
      status: AppointmentStatus.values.first,
      doctorName: 'Dr. Test',
      doctorSpecialty: 'General',
    );
    final tx = Transaction(
      id: 'tx-1',
      amount: 25000,
      currency: 'IQD',
      status: TransactionStatus.succeeded,
      description: 'Lab test',
      createdAt: dt,
      paymentMethod: 'cash',
    );

    test('Appointment and Transaction format dates according to locale', () {
      expect(appt.formattedDateFor('ckb'), '1 کانوونی یەکەم 2026');
      expect(appt.formattedDateFor('en'), 'Dec 01, 2026');
      expect(appt.formattedTimeFor('ckb'), '9:15 بەیانی');
      expect(appt.formattedTimeFor('en'), '9:15 AM');
      expect(tx.formattedDateFor('kmr'), '1 کانوونا ئێکەم 2026');
      expect(tx.formattedTimeFor('ar'), '9:15 ص');
    });
  });

  test('all translation files contain localized date and period keys', () {
    const locales = ['ckb', 'kmr', 'ar', 'en'];
    const keys = [
      'scheduled_visit_time',
      'period_all_time',
      'period_all_periods',
      'period_all_months',
      'period_monthly',
      'period_daily',
      'period_date',
      'period_time',
      'period_prev_month',
      'period_next_month',
      'period_current_month',
      'period_last_month',
      'period_this_month',
      'period_prev_day',
      'period_next_day',
      'period_today',
      'period_yesterday',
      'period_pick_day',
      'period_tap_change_day',
      'period_today_tap_change_day',
      'period_yesterday_tap_change_day',
      'period_pick_date_range',
      'period_change',
      'period_day_prefix',
      'period_range_prefix',
      'period_month_prefix',
      'period_7_days_short',
      'period_last_7_days',
      'period_custom_date',
      'coupon_expiry_date',
      'coupon_expiry_date_optional',
    ];

    for (final code in locales) {
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue);
      final map = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in keys) {
        expect(
          (map[key] ?? '').toString().trim(),
          isNotEmpty,
          reason: 'Missing or empty "$key" in $code.json',
        );
      }
    }
  });
}
