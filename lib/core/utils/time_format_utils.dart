import 'package:flutter/material.dart';

/// Shared 12-hour time formatting utilities for staff schedules, slots, and appointments.
class TimeFormatUtils {
  const TimeFormatUtils._();

  static String _periodLabel(int hour24, String localeCode) {
    final lang = localeCode.toLowerCase();
    if (lang == 'en') {
      return hour24 < 12 ? 'AM' : 'PM';
    }
    if (lang == 'ar') {
      return hour24 < 12 ? 'ص' : 'م';
    }
    if (lang == 'kmr') {
      if (hour24 >= 5 && hour24 < 12) return 'سپێدێ';
      if (hour24 >= 12 && hour24 < 16) return 'د.ن';
      if (hour24 >= 16 && hour24 < 19) return 'ئێڤاری';
      return 'شەڤ';
    }
    // Sorani Kurdish (ckb) default
    if (hour24 >= 5 && hour24 < 12) return 'بەیانی';
    if (hour24 >= 12 && hour24 < 16) return 'د.ن';
    if (hour24 >= 16 && hour24 < 19) return 'ئێوارە';
    return 'شەو';
  }

  /// Format hour (0..23) and minute (0..59) into a clean 12-hour string.
  static String format12HourMinute(
    int hour24,
    int minute, {
    String localeCode = 'ckb',
  }) {
    final h24 = hour24.clamp(0, 23);
    final min = minute.clamp(0, 59);
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final mm = min.toString().padLeft(2, '0');
    return '$h12:$mm ${_periodLabel(h24, localeCode)}';
  }

  /// Format a [TimeOfDay] into 12-hour format.
  static String formatTimeOfDay12(
    TimeOfDay time, {
    String localeCode = 'ckb',
  }) {
    return format12HourMinute(time.hour, time.minute, localeCode: localeCode);
  }

  /// Format a raw `"HH:mm"` or `"HH:mm:ss"` string into 12-hour format.
  static String format12TimeString(
    String? raw, {
    String localeCode = 'ckb',
    String fallback = '',
  }) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return fallback;
    final parts = s.split(':');
    if (parts.length < 2) return s;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), ''));
    if (h == null || m == null) return s;
    return format12HourMinute(h, m, localeCode: localeCode);
  }

  /// Format a start and end `"HH:mm"` range into 12-hour format.
  static String format12Range(
    String? startRaw,
    String? endRaw, {
    String localeCode = 'ckb',
  }) {
    final start = format12TimeString(startRaw, localeCode: localeCode);
    final end = format12TimeString(endRaw, localeCode: localeCode);
    if (start.isEmpty && end.isEmpty) return '';
    if (end.isEmpty) return start;
    if (start.isEmpty) return end;
    return '$start - $end';
  }

  /// Format `"YYYY-MM-DD HH:mm"`, `"DD-MM-YYYY HH:mm"`, or ISO timestamps into
  /// `"YYYY-MM-DD · h:mm period"`.
  static String format12DateTime(
    String? raw, {
    String localeCode = 'ckb',
  }) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    final ymdMatch = RegExp(
      r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})[\sT](\d{1,2}:\d{2})',
    ).firstMatch(s);
    if (ymdMatch != null) {
      final datePart =
          '${ymdMatch.group(1)}-${ymdMatch.group(2)!.padLeft(2, '0')}-${ymdMatch.group(3)!.padLeft(2, '0')}';
      final timePart = format12TimeString(ymdMatch.group(4), localeCode: localeCode);
      return '$datePart · $timePart';
    }
    final dmyMatch = RegExp(
      r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})[\sT](\d{1,2}:\d{2})',
    ).firstMatch(s);
    if (dmyMatch != null) {
      final datePart =
          '${dmyMatch.group(3)}-${dmyMatch.group(2)!.padLeft(2, '0')}-${dmyMatch.group(1)!.padLeft(2, '0')}';
      final timePart = format12TimeString(dmyMatch.group(4), localeCode: localeCode);
      return '$datePart · $timePart';
    }
    final dt = DateTime.tryParse(s)?.toLocal();
    if (dt != null) {
      final datePart =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      final timePart = format12HourMinute(dt.hour, dt.minute, localeCode: localeCode);
      return '$datePart · $timePart';
    }
    return s;
  }

  /// Extract only the 12-hour time part from `"YYYY-MM-DD HH:mm"`.
  static String extract12TimeFromDateTime(
    String? raw, {
    String localeCode = 'ckb',
  }) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    final match = RegExp(r'(\d{2}:\d{2})').firstMatch(s);
    if (match != null) {
      return format12TimeString(match.group(1), localeCode: localeCode);
    }
    return s;
  }
}
