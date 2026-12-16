import 'package:dr_room/core/utils/time_format_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TimeFormatUtils formats 24h times into clean 12-hour strings', () {
    expect(TimeFormatUtils.format12TimeString('00:00'), '12:00 شەو');
    expect(TimeFormatUtils.format12TimeString('08:00'), '8:00 بەیانی');
    expect(TimeFormatUtils.format12TimeString('12:30'), '12:30 د.ن');
    expect(TimeFormatUtils.format12TimeString('14:15'), '2:15 د.ن');
    expect(TimeFormatUtils.format12TimeString('16:00'), '4:00 ئێوارە');
    expect(TimeFormatUtils.format12TimeString('22:00'), '10:00 شەو');

    expect(
      TimeFormatUtils.format12Range('08:00', '22:00'),
      '8:00 بەیانی - 10:00 شەو',
    );
    expect(
      TimeFormatUtils.format12DateTime('2026-11-30 14:30'),
      '2026-11-30 · 2:30 د.ن',
    );
    expect(
      TimeFormatUtils.format12DateTime('26-11-2026 01:31'),
      '2026-11-26 · 1:31 شەو',
    );
    expect(
      TimeFormatUtils.extract12TimeFromDateTime('2026-11-30 16:45'),
      '4:45 ئێوارە',
    );
    expect(
      TimeFormatUtils.formatTimeOfDay12(const TimeOfDay(hour: 22, minute: 5)),
      '10:05 شەو',
    );
    expect(
      TimeFormatUtils.format12Range('08:00', '22:00', localeCode: 'en'),
      '8:00 AM - 10:00 PM',
    );
    expect(
      TimeFormatUtils.format12Range('08:00', '22:00', localeCode: 'ar'),
      '8:00 ص - 10:00 م',
    );
  });
}
