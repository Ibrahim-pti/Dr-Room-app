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
    if (l.startsWith('kmr') || l == 'ku') return 'kmr';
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

  /// Parses an ISO timestamp and returns a localized short date (`1 کانوونی یەکەم 2026`).
  static String formatIsoShortDate(
    dynamic raw, {
    String localeCode = 'ckb',
  }) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s)?.toLocal();
    if (dt == null) return s;
    return formatShortDate(dt, localeCode: localeCode);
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
