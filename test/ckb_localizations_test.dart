import 'package:dr_room/core/theme/app_theme.dart';
import 'package:dr_room/core/utils/ckb_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Kurdish localization delegates support ckb and kmr only', () {
    const m = CkbMaterialLocalizations();
    const w = CkbWidgetLocalizations();
    const c = CkbCupertinoLocalizations();

    expect(m.isSupported(const Locale('ckb')), isTrue);
    expect(m.isSupported(const Locale('kmr')), isTrue);
    expect(m.isSupported(const Locale('ar')), isFalse);
    expect(m.isSupported(const Locale('en')), isFalse);

    expect(w.isSupported(const Locale('ckb')), isTrue);
    expect(w.isSupported(const Locale('kmr')), isTrue);
    expect(c.isSupported(const Locale('ckb')), isTrue);
    expect(c.isSupported(const Locale('kmr')), isTrue);
  });

  test('CkbMaterialLocalizations provides Sorani & Badini labels and parses dates', () async {
    const delegate = CkbMaterialLocalizations();

    final ckb = await delegate.load(const Locale('ckb'));
    expect(ckb.datePickerHelpText, 'هەڵبژاردنی بەروار');
    expect(ckb.dateRangePickerHelpText, 'هەڵبژاردنی ماوە');
    expect(ckb.okButtonLabel, 'باشە');
    expect(ckb.saveButtonLabel, 'پاشەکەوتکردن');
    expect(ckb.cancelButtonLabel, 'هەڵوەشاندنەوە');
    expect(ckb.firstDayOfWeekIndex, 6);
    expect(ckb.narrowWeekdays.length, 7);
    expect(ckb.formatMonthYear(DateTime(2026, 12, 1)), 'کانوونی یەکەم 2026');
    expect(
      ckb.formatMediumDate(DateTime(2026, 12, 1)),
      'سێشەممە، 1 کانوونی یەکەم',
    );
    expect(
      ckb.formatShortMonthDay(DateTime(2026, 11, 25)),
      '25 تشرینی دووەم',
    );
    expect(ckb.parseCompactDate('٢٠٢٦/١٢/٠١'), DateTime(2026, 12, 1));
    expect(ckb.parseCompactDate('01/12/2026'), DateTime(2026, 12, 1));
    expect(ckb.parseCompactDate('2026/02/30'), isNull);

    final kmr = await delegate.load(const Locale('kmr'));
    expect(kmr.datePickerHelpText, 'هەلبژارتنا رێککەفتی');
    expect(kmr.dateRangePickerHelpText, 'هەلبژارتنا ماوەی');
    expect(kmr.saveButtonLabel, 'تۆمارکرن');
    expect(kmr.formatMonthYear(DateTime(2026, 12, 1)), 'کانوونا ئێکەم 2026');
  });

  test('Widget & Cupertino delegates provide RTL direction and Kurdish labels', () async {
    final widgets = await const CkbWidgetLocalizations().load(const Locale('ckb'));
    expect(widgets.textDirection, TextDirection.rtl);

    final cupCkb = await const CkbCupertinoLocalizations().load(const Locale('ckb'));
    expect(cupCkb.todayLabel, 'ئەمڕۆ');
    expect(cupCkb.datePickerMonth(12), 'کانوونی یەکەم');
    expect(
      cupCkb.datePickerDayOfMonth(1, DateTime.tuesday),
      'سێشەممە 1',
    );
  });

  testWidgets('showDatePicker & showDateRangePicker render Kurdish with zero shadows', (
    tester,
  ) async {
    expect(AppTheme.light.datePickerTheme.elevation, 0);
    expect(AppTheme.light.datePickerTheme.shadowColor, Colors.transparent);
    expect(AppTheme.light.timePickerTheme.elevation, 0);
    expect(AppTheme.dark.datePickerTheme.elevation, 0);
    expect(AppTheme.dark.timePickerTheme.elevation, 0);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('ckb'),
        supportedLocales: const [
          Locale('ckb'),
          Locale('kmr'),
          Locale('ar'),
          Locale('en'),
        ],
        localizationsDelegates: const [
          CkbMaterialLocalizations(),
          CkbWidgetLocalizations(),
          CkbCupertinoLocalizations(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () {
                    showDatePicker(
                      context: context,
                      initialDate: DateTime(2026, 12, 1),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2027),
                    );
                  },
                  child: const Text('open_date'),
                ),
                TextButton(
                  onPressed: () {
                    showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2027),
                      initialDateRange: DateTimeRange(
                        start: DateTime(2026, 11, 25),
                        end: DateTime(2026, 12, 1),
                      ),
                    );
                  },
                  child: const Text('open_range'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Test single date picker
    await tester.tap(find.text('open_date'));
    await tester.pumpAndSettle();
    expect(find.text('هەڵبژاردنی بەروار'), findsOneWidget);
    expect(find.text('سێشەممە، 1 کانوونی یەکەم'), findsOneWidget);
    expect(find.text('باشە'), findsOneWidget);
    expect(find.text('اختيار التاريخ'), findsNothing);
    expect(find.text('حسناً'), findsNothing);

    await tester.tap(find.text('باشە'));
    await tester.pumpAndSettle();

    // Test date range picker
    await tester.tap(find.text('open_range'));
    await tester.pumpAndSettle();
    expect(find.text('هەڵبژاردنی ماوە'), findsOneWidget);
    expect(find.text('پاشەکەوتکردن'), findsOneWidget);
    expect(find.text('اختيار النطاق'), findsNothing);
    expect(find.text('الحفظ'), findsNothing);
  });
}
