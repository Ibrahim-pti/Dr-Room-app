import 'time_format_utils.dart';

/// Shared locale-aware date, weekday, month, and 12-hour date-time formatting
/// across Sorani Kurdish (`ckb`), Badini Kurdish (`kmr`), Arabic (`ar`), and English (`en`).
///
/// The `intl` package ships without Kurdish (`ckb`/`kmr`) date symbols, so any
/// human-readable month/weekday/date formatting should use these helpers
/// instead of raw `DateFormat('MMM dd, yyyy')`.
class DateFormatUtils {
  const DateFormatUtils._();

  static const List<String> _monthsCkb = [
    'کانوونی دووەم',
    'شوبات',
    'ئازار',
    'نیسان',
    'ئایار',
    'حوزەیران',
    'تەمووز',
    'ئاب',
    'ئەیلوول',
    'تشرینی یەکەم',
    'تشرینی دووەم',
    'کانوونی یەکەم',
  ];

  static const List<String> _monthsKmr = [
    'کانوونا دووەم',
    'شوبات',
    'ئازار',
    'نیسان',
    'ئایار',
    'حوزەیران',
    'تەمووز',
    'ئاب',
    'ئەیلوول',
    'تشرینا ئێکەم',
    'تشرینا دووەم',
    'کانوونا ئێکەم',
  ];

  static const List<String> _monthsAr = [
    'كانون الثاني',
    'شباط',
    'آذار',
    'نيسان',
    'أيار',
    'حزيران',
    'تموز',
    'آب',
    'أيلول',
    'تشرين الأول',
    'تشرين الثاني',
    'كانون الأول',
  ];

  static const List<String> _monthsEnShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _monthsEnFull = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// Weekday names indexed by `DateTime.weekday` (`1 = Monday` .. `7 = Sunday`).
  static const List<String> _weekdaysCkb = [
    'دووشەممە',
    'سێشەممە',
    'چوارشەممە',
    'پێنجشەممە',
    'هەینی',
    'شەممە',
    'یەکشەممە',
  ];

  static const List<String> _weekdaysKmr = [
    'دووشەم',
    'سێشەم',
    'چوارشەم',
    'پێنجشەم',
    'ئەینی',
    'شەم',
    'ئێکشەم',
  ];

  static const List<String> _weekdaysAr = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _weekdaysEnFull = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _weekdaysEnShort = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  /// Narrow weekdays indexed `0 = Sunday .. 6 = Saturday` for Material `CalendarDatePicker`.
  static const List<String> _narrowWeekdaysKu = [
    'ی', // Sun
    'د', // Mon
    'س', // Tue
    'چ', // Wed
    'پ', // Thu
    'ه', // Fri
    'ش', // Sat
  ];

  static const List<String> _narrowWeekdaysKmr = [
    'ئـ', // Sun
    'د', // Mon
    'س', // Tue
    'چ', // Wed
    'پ', // Thu
    'ئە', // Fri
    'ش', // Sat
  ];

  static String _norm(String localeCode) {
    final l = localeCode.toLowerCase().trim();
    if (l.startsWith('kmr')) return 'kmr';
    if (l.startsWith('ku') || l.startsWith('ckb')) return 'ckb';
    if (l.startsWith('ar')) return 'ar';
    if (l.startsWith('en')) return 'en';
    return 'ckb';
  }

  /// Normalizes Arabic-Indic (`٠-٩`) and Persian (`۰-۹`) digits into ASCII `0-9`.
  static String normalizeDigits(String input) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final ai = arabicDigits.indexOf(ch);
      if (ai != -1) {
        buf.write(ai);
        continue;
      }
      final pi = persianDigits.indexOf(ch);
      if (pi != -1) {
        buf.write(pi);
        continue;
      }
      buf.write(ch);
    }
    return buf.toString();
  }

  static String monthName(
    int month, {
    String localeCode = 'ckb',
    bool shortEnglish = false,
  }) {
    final idx = (month - 1).clamp(0, 11);
    switch (_norm(localeCode)) {
      case 'kmr':
        return _monthsKmr[idx];
      case 'ar':
        return _monthsAr[idx];
      case 'en':
        return shortEnglish ? _monthsEnShort[idx] : _monthsEnFull[idx];
      default:
        return _monthsCkb[idx];
    }
  }

  static String weekdayName(
    int weekday, {
    String localeCode = 'ckb',
    bool shortEnglish = false,
  }) {
    final idx = (weekday - 1).clamp(0, 6);
    switch (_norm(localeCode)) {
      case 'kmr':
        return _weekdaysKmr[idx];
      case 'ar':
        return _weekdaysAr[idx];
      case 'en':
        return shortEnglish ? _weekdaysEnShort[idx] : _weekdaysEnFull[idx];
      default:
        return _weekdaysCkb[idx];
    }
  }

  static List<String> narrowWeekdays(String localeCode) {
    return _norm(localeCode) == 'kmr' ? _narrowWeekdaysKmr : _narrowWeekdaysKu;
  }

  /// e.g. `1 کانوونی یەکەم 2026` / `1 کانوونا ئێکەم 2026` / `1 كانون الأول 2026` / `Dec 01, 2026`
  static String formatShortDate(DateTime date, {String localeCode = 'ckb'}) {
    final lang = _norm(localeCode);
    final mName = monthName(date.month, localeCode: lang, shortEnglish: true);
    if (lang == 'en') {
      return '$mName ${date.day.toString().padLeft(2, '0')}, ${date.year}';
    }
    return '${date.day} $mName ${date.year}';
  }

  /// e.g. `سێشەممە، 1 کانوونی یەکەم` / `Tue, Dec 1`
  static String formatMediumDate(DateTime date, {String localeCode = 'ckb'}) {
    final lang = _norm(localeCode);
    final wd = weekdayName(date.weekday, localeCode: lang, shortEnglish: true);
    final mName = monthName(date.month, localeCode: lang, shortEnglish: true);
    if (lang == 'en') {
      return '$wd, $mName ${date.day}';
    }
    return '$wd، ${date.day} $mName';
  }

  /// e.g. `سێشەممە، 1 کانوونی یەکەم 2026`
  static String formatFullDate(DateTime date, {String localeCode = 'ckb'}) {
    final lang = _norm(localeCode);
    final wd = weekdayName(date.weekday, localeCode: lang);
    final mName = monthName(date.month, localeCode: lang);
    if (lang == 'en') {
      return '$wd, $mName ${date.day}, ${date.year}';
    }
    return '$wd، ${date.day} $mName ${date.year}';
  }

  /// e.g. `کانوونی یەکەم 2026`
  static String formatMonthYear(DateTime date, {String localeCode = 'ckb'}) {
    final mName = monthName(date.month, localeCode: localeCode);
    return '$mName ${date.year}';
  }

  /// e.g. `1 کانوونی یەکەم`
  static String formatShortMonthDay(
    DateTime date, {
    String localeCode = 'ckb',
  }) {
    final lang = _norm(localeCode);
    final mName = monthName(date.month, localeCode: lang, shortEnglish: true);
    if (lang == 'en') {
      return '$mName ${date.day}';
    }
    return '${date.day} $mName';
  }

  /// e.g. `2026/12/01 • 8:45 بەیانی`
  static String formatDateTime12(
    DateTime date, {
    String localeCode = 'ckb',
  }) {
    final y = date.year.toString();
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final time = TimeFormatUtils.format12HourMinute(
      date.hour,
      date.minute,
      localeCode: _norm(localeCode),
    );
    return '$y/$m/$d • $time';
  }

  /// Parses `DateTime`, ISO strings, `YYYY-MM-DD [HH:mm]`, `YYYY/MM/DD [HH:mm]`,
  /// or day-first `DD-MM-YYYY [HH:mm]` / `DD/MM/YYYY [HH:mm]`, normalizing digits.
  static DateTime? parseFlexibleDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toLocal();

    final s = normalizeDigits(raw.toString().trim());
    if (s.isEmpty) return null;

    // 1. Reversed day-first: DD-MM-YYYY or DD/MM/YYYY with optional time
    final dmy = RegExp(
      r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})(?:[\sT](\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
    ).firstMatch(s);
    if (dmy != null) {
      var day = int.tryParse(dmy.group(1)!) ?? 0;
      var month = int.tryParse(dmy.group(2)!) ?? 0;
      final year = int.tryParse(dmy.group(3)!) ?? 0;
      if (month > 12 && day >= 1 && day <= 12) {
        final tmp = day;
        day = month;
        month = tmp;
      }
      if (year > 0 && month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        final hour = int.tryParse(dmy.group(4) ?? '0') ?? 0;
        final minute = int.tryParse(dmy.group(5) ?? '0') ?? 0;
        final second = int.tryParse(dmy.group(6) ?? '0') ?? 0;
        return DateTime(year, month, day, hour, minute, second);
      }
    }

    // 2. Wall-clock YYYY-MM-DD or YYYY/MM/DD with optional H:mm[:ss]
    final ymd = RegExp(
      r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[\sT](\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
    ).firstMatch(s);
    if (ymd != null) {
      final year = int.tryParse(ymd.group(1)!) ?? 0;
      final month = int.tryParse(ymd.group(2)!) ?? 0;
      final day = int.tryParse(ymd.group(3)!) ?? 0;
      if (year > 0 && month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        final hour = int.tryParse(ymd.group(4) ?? '0') ?? 0;
        final minute = int.tryParse(ymd.group(5) ?? '0') ?? 0;
        final second = int.tryParse(ymd.group(6) ?? '0') ?? 0;
        return DateTime(year, month, day, hour, minute, second);
      }
    }

    // 3. Full ISO-8601 (with timezone Z / +03:00 etc.)
    return DateTime.tryParse(s)?.toLocal();
  }

  /// Parses any supported date string and returns a translated short date
  /// (`2 کانوونی یەکەم 2026`), preventing RTL BiDi numeric flips.
  static String formatIsoShortDate(
    dynamic raw, {
    String localeCode = 'ckb',
  }) {
    final dt = parseFlexibleDate(raw);
    if (dt == null) return (raw ?? '').toString().trim();
    return formatShortDate(dt, localeCode: localeCode);
  }

  /// Formats any date/datetime string or [DateTime] into a localized 12-hour
  /// label with translated month names (e.g. `2 کانوونی یەکەم 2026 · 4:14 ئێوارە`).
  ///
  /// Because the month is localized text rather than hyphenated digits,
  /// Unicode BiDi cannot flip day/year/time backwards next to Kurdish/Arabic text.
  static String formatLocalizedDateTime12(
    dynamic raw, {
    String localeCode = 'ckb',
    String separator = ' · ',
    bool includeTimeIfPresent = true,
    String fallback = '',
  }) {
    if (raw == null) return fallback;
    final dt = parseFlexibleDate(raw);
    final rawStr = normalizeDigits(raw.toString().trim());
    if (dt == null) return rawStr.isEmpty ? fallback : rawStr;

    final lang = _norm(localeCode);
    final datePart = formatShortDate(dt, localeCode: lang);
    final hasExplicitTime =
        raw is DateTime || RegExp(r'\d{1,2}:\d{2}').hasMatch(rawStr);
    if (!hasExplicitTime || !includeTimeIfPresent) {
      return datePart;
    }

    final timePart = TimeFormatUtils.format12HourMinute(
      dt.hour,
      dt.minute,
      localeCode: lang,
    );
    return '$datePart$separator$timePart';
  }

  /// Formats any date/datetime into localized weekday + date + 12-hour time
  /// (e.g. `چوارشەممە، 2 کانوونی یەکەم 2026 · 4:13 د.ن`).
  static String formatLocalizedDateTimeWithWeekday12(
    dynamic raw, {
    String localeCode = 'ckb',
    String separator = ' · ',
    bool includeTimeIfPresent = true,
    String fallback = '',
  }) {
    if (raw == null) return fallback;
    final dt = parseFlexibleDate(raw);
    final rawStr = normalizeDigits(raw.toString().trim());
    if (dt == null) return rawStr.isEmpty ? fallback : rawStr;

    final lang = _norm(localeCode);
    final base = formatFullDate(dt, localeCode: lang);
    final hasExplicitTime =
        raw is DateTime || RegExp(r'\d{1,2}:\d{2}').hasMatch(rawStr);
    if (!hasExplicitTime || !includeTimeIfPresent) {
      return base;
    }

    final timePart = TimeFormatUtils.format12HourMinute(
      dt.hour,
      dt.minute,
      localeCode: lang,
    );
    return '$base$separator$timePart';
  }

  /// Formats a `YYYY-MM-DD` date into a localized weekday + today/yesterday label.
  static String formatDayLabel(
    String ymd, {
    String localeCode = 'ckb',
    String? todayYmd,
    String? yesterdayYmd,
  }) {
    final dt = DateTime.tryParse(ymd);
    if (dt == null) return ymd;
    final lang = _norm(localeCode);
    final base = '${weekdayName(dt.weekday, localeCode: lang)} · $ymd';
    if (todayYmd != null && ymd == todayYmd) {
      final t = switch (lang) {
        'kmr' => 'ئەڤرۆ',
        'ar' => 'اليوم',
        'en' => 'Today',
        _ => 'ئەمڕۆ',
      };
      return '$base ($t)';
    }
    if (yesterdayYmd != null && ymd == yesterdayYmd) {
      final y = switch (lang) {
        'kmr' => 'دووهی',
        'ar' => 'أمس',
        'en' => 'Yesterday',
        _ => 'دوێنێ',
      };
      return '$base ($y)';
    }
    return base;
  }
}
