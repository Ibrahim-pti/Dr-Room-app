import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'date_format_utils.dart';

bool _isBadini(String code) => code.toLowerCase() == 'kmr';

String _pick(String code, String ckb, String kmr) => _isBadini(code) ? kmr : ckb;

class CkbMaterialLocalizations
    extends LocalizationsDelegate<MaterialLocalizations> {
  const CkbMaterialLocalizations();

  static final Map<String, Future<MaterialLocalizations>> _cache = {};

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ckb' || locale.languageCode == 'kmr';

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    final code = _isBadini(locale.languageCode) ? 'kmr' : 'ckb';
    return _cache.putIfAbsent(code, () {
      // Ensure intl's bundled date/number symbols are initialized before
      // instantiating 'en' base formats for plural and widget plumbing.
      GlobalMaterialLocalizations.delegate.load(const Locale('en'));
      return SynchronousFuture<MaterialLocalizations>(
        _KurdishMaterialLocalizations(
          kurdishCode: code,
          fullYearFormat: intl.DateFormat.y('en'),
          compactDateFormat: intl.DateFormat('yyyy/MM/dd', 'en'),
          shortDateFormat: intl.DateFormat.yMMMd('en'),
          mediumDateFormat: intl.DateFormat.MMMEd('en'),
          longDateFormat: intl.DateFormat.yMMMMEEEEd('en'),
          yearMonthFormat: intl.DateFormat.yMMMM('en'),
          shortMonthDayFormat: intl.DateFormat.MMMd('en'),
          decimalFormat: intl.NumberFormat.decimalPattern('en'),
          twoDigitZeroPaddedFormat: intl.NumberFormat('00', 'en'),
        ),
      );
    });
  }

  @override
  bool shouldReload(CkbMaterialLocalizations old) => false;
}

class _KurdishMaterialLocalizations extends GlobalMaterialLocalizations {
  const _KurdishMaterialLocalizations({
    required this.kurdishCode,
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  }) : super(localeName: 'en');

  final String kurdishCode;

  String _t(String ckb, String kmr) => _pick(kurdishCode, ckb, kmr);

  // ---------------------------------------------------------------------------
  // Date / Time / Number formatting (always Western ASCII digits + Kurdish names)
  // ---------------------------------------------------------------------------

  @override
  String formatYear(DateTime date) => date.year.toString();

  @override
  String formatCompactDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  String formatShortDate(DateTime date) =>
      '${date.day} ${DateFormatUtils.monthName(date.month, localeCode: kurdishCode)} ${date.year}';

  @override
  String formatMediumDate(DateTime date) =>
      '${DateFormatUtils.weekdayName(date.weekday, localeCode: kurdishCode)}، '
      '${date.day} ${DateFormatUtils.monthName(date.month, localeCode: kurdishCode)}';

  @override
  String formatFullDate(DateTime date) =>
      '${DateFormatUtils.weekdayName(date.weekday, localeCode: kurdishCode)}، '
      '${date.day} ${DateFormatUtils.monthName(date.month, localeCode: kurdishCode)} ${date.year}';

  @override
  String formatMonthYear(DateTime date) =>
      DateFormatUtils.formatMonthYear(date, localeCode: kurdishCode);

  @override
  String formatShortMonthDay(DateTime date) =>
      DateFormatUtils.formatShortMonthDay(date, localeCode: kurdishCode);

  @override
  DateTime? parseCompactDate(String? inputString) {
    if (inputString == null) return null;
    final trimmed = DateFormatUtils.normalizeDigits(inputString.trim());
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.replaceAll('-', '/').replaceAll('.', '/');
    final parts = normalized.split('/');
    if (parts.length != 3) return null;
    final p0 = int.tryParse(parts[0]);
    final p1 = int.tryParse(parts[1]);
    final p2 = int.tryParse(parts[2]);
    if (p0 == null || p1 == null || p2 == null) return null;

    int year;
    int month;
    int day;
    if (parts[0].length == 4) {
      year = p0;
      month = p1;
      day = p2;
    } else if (parts[2].length == 4) {
      day = p0;
      month = p1;
      year = p2;
    } else {
      return null;
    }

    if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  @override
  List<String> get narrowWeekdays => DateFormatUtils.narrowWeekdays(kurdishCode);

  @override
  int get firstDayOfWeekIndex => 6; // Saturday (index 6 in Sun=0..Sat=6)

  @override
  String formatDecimal(int number) => number.toString();

  // ---------------------------------------------------------------------------
  // Localized Material strings
  // ---------------------------------------------------------------------------

  @override
  String get aboutListTileTitleRaw =>
      _t(r'دەربارەی "$applicationName"', r'دەربارەی "$applicationName"');

  @override
  String get alertDialogLabel => _t('ئاگادارکردنەوە', 'ئاگەهداری');

  @override
  String get anteMeridiemAbbreviation => _t('پ.ن', 'ب.ن');

  @override
  String get backButtonTooltip => _t('گەڕانەوە', 'زڤڕین');

  @override
  String get bottomSheetLabel => _t('پەڕەی خوارەوە', 'پەڕێ خوارێ');

  @override
  String get calendarModeButtonLabel =>
      _t('گۆڕین بۆ ڕۆژژمێر', 'گوهۆڕین بۆ ڕۆژژمێری');

  @override
  String get cancelButtonLabel => _t('هەڵوەشاندنەوە', 'هەڵوەشاندن');

  @override
  String get clearButtonTooltip => _t('سڕینەوەی دەق', 'ژێبرنا دەقی');

  @override
  String get closeButtonLabel => _t('داخستن', 'گرتن');

  @override
  String get closeButtonTooltip => _t('داخستن', 'گرتن');

  @override
  String get collapsedHint => _t('فراوانکراو', 'بەرفرەهـکری');

  @override
  String get collapsedIconTapHint => _t('فراوانکردن', 'بەرفرەهـکرن');

  @override
  String get continueButtonLabel => _t('بەردەوامبوون', 'بەردەوامبوون');

  @override
  String get copyButtonLabel => _t('کۆپیکردن', 'کۆپیکرن');

  @override
  String get currentDateLabel => _t('ئەمڕۆ', 'ئەڤرۆ');

  @override
  String get cutButtonLabel => _t('بڕین', 'بڕین');

  @override
  String get dateHelpText => 'yyyy/mm/dd';

  @override
  String get dateInputLabel => _t('نووسینی بەروار', 'نڤیسینا رێککەفتی');

  @override
  String get dateOutOfRangeLabel =>
      _t('دەرەوەی مەودای دیاریکراوە.', 'ژ دەرڤەی مەودایە.');

  @override
  String get datePickerHelpText => _t('هەڵبژاردنی بەروار', 'هەلبژارتنا رێککەفتی');

  @override
  String get dateRangeEndDateSemanticLabelRaw =>
      _t(r'بەرواری کۆتایی $fullDate', r'رێککەفتێ دوماهیێ $fullDate');

  @override
  String get dateRangeEndLabel => _t('بەرواری کۆتایی', 'رێککەفتێ دوماهیێ');

  @override
  String get dateRangePickerHelpText =>
      _t('هەڵبژاردنی ماوە', 'هەلبژارتنا ماوەی');

  @override
  String get dateRangeStartDateSemanticLabelRaw =>
      _t(r'بەرواری دەستپێک $fullDate', r'رێککەفتێ دەستپێکێ $fullDate');

  @override
  String get dateRangeStartLabel => _t('بەرواری دەستپێک', 'رێککەفتێ دەستپێکێ');

  @override
  String get dateSeparator => '/';

  @override
  String get deleteButtonTooltip => _t('سڕینەوە', 'ژێبرن');

  @override
  String get dialModeButtonLabel =>
      _t('گۆڕین بۆ هەڵبژێری کاتژمێر', 'گوهۆڕین بۆ هەلبژێرێ دەمژمێرێ');

  @override
  String get dialogLabel => _t('پەنجەرەی دیالۆگ', 'پەنجەرا دیالۆگێ');

  @override
  String get drawerLabel => _t('لیستی گەڕان', 'لیستا گەڕیانێ');

  @override
  String get expandedHint => _t('کۆکراوەتەوە', 'هاتییە کۆمکرن');

  @override
  String get expandedIconTapHint => _t('کۆکردنەوە', 'کۆمکرن');

  @override
  String get expansionTileCollapsedHint =>
      _t('دوو جار کرتە بکە بۆ فراوانکردن', 'دوو جاران کلیک بکە بۆ بەرفرەهـکرنێ');

  @override
  String get expansionTileCollapsedTapHint =>
      _t('فراوانی بکە بۆ بینینی وردەکاری زیاتر', 'بەرفرەهـ بکە بۆ دیتنا هوورکاریێن زێدەتر');

  @override
  String get expansionTileExpandedHint =>
      _t('دوو جار کرتە بکە بۆ کۆکردنەوە', 'دوو جاران کلیک بکە بۆ کۆمکرنێ');

  @override
  String get expansionTileExpandedTapHint => _t('کۆکردنەوە', 'کۆمکرن');

  @override
  String get firstPageTooltip => _t('پەڕەی یەکەم', 'پەڕێ ئێکێ');

  @override
  String get hideAccountsLabel =>
      _t('شاردنەوەی هەژمارەکان', 'ڤەشارتنا هەژماران');

  @override
  String get inputDateModeButtonLabel =>
      _t('گۆڕین بۆ نووسینی بەروار', 'گوهۆڕین بۆ نڤیسینا رێککەفتی');

  @override
  String get inputTimeModeButtonLabel =>
      _t('گۆڕین بۆ نووسینی دەق', 'گوهۆڕین بۆ نڤیسینا دەقی');

  @override
  String get invalidDateFormatLabel =>
      _t('شێوازی بەروار نادروستە.', 'شێوازێ رێککەفتی نەدروستە.');

  @override
  String get invalidDateRangeLabel =>
      _t('ماوەی بەروار نادروستە.', 'ماوەیێ رێککەفتی نەدروستە.');

  @override
  String get invalidTimeLabel =>
      _t('تکایە کاتێکی دروست بنووسە.', 'هیڤیدارین دەمەکێ دروست بنڤیسە.');

  @override
  String get keyboardKeyAlt => 'Alt';

  @override
  String get keyboardKeyAltGraph => 'AltGr';

  @override
  String get keyboardKeyBackspace => 'Backspace';

  @override
  String get keyboardKeyCapsLock => 'Caps Lock';

  @override
  String get keyboardKeyChannelDown => _t('کەناڵی خوارەوە', 'کەنالێ خوارێ');

  @override
  String get keyboardKeyChannelUp => _t('کەناڵی سەرەوە', 'کەنالێ سەری');

  @override
  String get keyboardKeyControl => 'Ctrl';

  @override
  String get keyboardKeyDelete => 'Del';

  @override
  String get keyboardKeyEject => 'Eject';

  @override
  String get keyboardKeyEnd => 'End';

  @override
  String get keyboardKeyEscape => 'Esc';

  @override
  String get keyboardKeyFn => 'Fn';

  @override
  String get keyboardKeyHome => 'Home';

  @override
  String get keyboardKeyInsert => 'Insert';

  @override
  String get keyboardKeyMeta => 'Meta';

  @override
  String get keyboardKeyMetaMacOs => 'Command';

  @override
  String get keyboardKeyMetaWindows => 'Win';

  @override
  String get keyboardKeyNumLock => 'Num Lock';

  @override
  String get keyboardKeyNumpad0 => 'Num 0';

  @override
  String get keyboardKeyNumpad1 => 'Num 1';

  @override
  String get keyboardKeyNumpad2 => 'Num 2';

  @override
  String get keyboardKeyNumpad3 => 'Num 3';

  @override
  String get keyboardKeyNumpad4 => 'Num 4';

  @override
  String get keyboardKeyNumpad5 => 'Num 5';

  @override
  String get keyboardKeyNumpad6 => 'Num 6';

  @override
  String get keyboardKeyNumpad7 => 'Num 7';

  @override
  String get keyboardKeyNumpad8 => 'Num 8';

  @override
  String get keyboardKeyNumpad9 => 'Num 9';

  @override
  String get keyboardKeyNumpadAdd => 'Num +';

  @override
  String get keyboardKeyNumpadComma => 'Num ,';

  @override
  String get keyboardKeyNumpadDecimal => 'Num .';

  @override
  String get keyboardKeyNumpadDivide => 'Num /';

  @override
  String get keyboardKeyNumpadEnter => 'Num Enter';

  @override
  String get keyboardKeyNumpadEqual => 'Num =';

  @override
  String get keyboardKeyNumpadMultiply => 'Num *';

  @override
  String get keyboardKeyNumpadParenLeft => 'Num (';

  @override
  String get keyboardKeyNumpadParenRight => 'Num )';

  @override
  String get keyboardKeyNumpadSubtract => 'Num -';

  @override
  String get keyboardKeyPageDown => 'PgDown';

  @override
  String get keyboardKeyPageUp => 'PgUp';

  @override
  String get keyboardKeyPower => _t('کارپێکردن', 'هەلکرن');

  @override
  String get keyboardKeyPowerOff => _t('کوژاندنەوە', 'ڤەمراندن');

  @override
  String get keyboardKeyPrintScreen => 'Print Screen';

  @override
  String get keyboardKeyScrollLock => 'Scroll Lock';

  @override
  String get keyboardKeySelect => _t('هەڵبژاردن', 'هەلبژارتن');

  @override
  String get keyboardKeyShift => 'Shift';

  @override
  String get keyboardKeySpace => _t('بۆشایی', 'ڤالایی');

  @override
  String get lastPageTooltip => _t('پەڕەی کۆتایی', 'پەڕێ دوماهیێ');

  @override
  String? get licensesPackageDetailTextOne => _t('1 مۆڵەت', '1 مۆلەت');

  @override
  String get licensesPackageDetailTextOther =>
      _t(r'$licenseCount مۆڵەت', r'$licenseCount مۆلەت');

  @override
  String? get licensesPackageDetailTextZero =>
      _t('هیچ مۆڵەتێک نییە', 'چ مۆلەت نینن');

  @override
  String get licensesPageTitle => _t('مۆڵەتەکان', 'مۆلەت');

  @override
  String get lookUpButtonLabel => _t('گەڕان', 'لێگەڕیان');

  @override
  String get menuBarMenuLabel => _t('لیستی سەرەکی', 'لیستا سەرەکی');

  @override
  String get menuDismissLabel => _t('داخستنی لیست', 'گرتنا لیستێ');

  @override
  String get modalBarrierDismissLabel => _t('لابردن', 'لادان');

  @override
  String get moreButtonTooltip => _t('زیاتر', 'زێدەتر');

  @override
  String get nextMonthTooltip => _t('مانگی داهاتوو', 'مەها بهێت');

  @override
  String get nextPageTooltip => _t('پەڕەی داهاتوو', 'پەڕێ بهێت');

  @override
  String get okButtonLabel => _t('باشە', 'باشە');

  @override
  String get openAppDrawerTooltip =>
      _t('کردنەوەی لیستی گەڕان', 'ڤەکرنا لیستا گەڕیانێ');

  @override
  String get pageRowsInfoTitleRaw =>
      _t(r'$firstRow-$lastRow لە کۆی $rowCount', r'$firstRow-$lastRow ژ کۆما $rowCount');

  @override
  String get pageRowsInfoTitleApproximateRaw =>
      _t(r'$firstRow-$lastRow لە نزیکەی $rowCount', r'$firstRow-$lastRow ژ نێزیکی $rowCount');

  @override
  String get pasteButtonLabel => _t('لکاندن', 'لکاندن');

  @override
  String get popupMenuLabel => _t('لیستی سەرهەڵدەر', 'لیستا سەرهەلدەر');

  @override
  String get postMeridiemAbbreviation => _t('د.ن', 'پ.ن');

  @override
  String get previousMonthTooltip => _t('مانگی پێشوو', 'مەها بوری');

  @override
  String get previousPageTooltip => _t('پەڕەی پێشوو', 'پەڕێ بوری');

  @override
  String get refreshIndicatorSemanticLabel => _t('نوێکردنەوە', 'نویکرن');

  @override
  String? get remainingTextFieldCharacterCountOne =>
      _t('1 پیت ماوە', '1 پیت مایە');

  @override
  String get remainingTextFieldCharacterCountOther =>
      _t(r'$remainingCount پیت ماوە', r'$remainingCount پیت ماینە');

  @override
  String? get remainingTextFieldCharacterCountZero =>
      _t('هیچ پیتێک نەماوە', 'چ پیت نەماینە');

  @override
  String get reorderItemDown => _t('گواستنەوە بۆ خوارەوە', 'ڤەگوهۆڕین بۆ خوارێ');

  @override
  String get reorderItemLeft => _t('گواستنەوە بۆ چەپ', 'ڤەگوهۆڕین بۆ چەپێ');

  @override
  String get reorderItemRight => _t('گواستنەوە بۆ ڕاست', 'ڤەگوهۆڕین بۆ راستێ');

  @override
  String get reorderItemToEnd =>
      _t('گواستنەوە بۆ کۆتایی لیست', 'ڤەگوهۆڕین بۆ دوماهییا لیستێ');

  @override
  String get reorderItemToStart =>
      _t('گواستنەوە بۆ سەرەتای لیست', 'ڤەگوهۆڕین بۆ دەستپێکا لیستێ');

  @override
  String get reorderItemUp => _t('گواستنەوە بۆ سەرەوە', 'ڤەگوهۆڕین بۆ سەری');

  @override
  String get rowsPerPageTitle =>
      _t('ڕیزەکان لە هەر پەڕەیەک:', 'رێز د هەر پەڕەکی دا:');

  @override
  String get saveButtonLabel => _t('پاشەکەوتکردن', 'تۆمارکرن');

  @override
  String get scanTextButtonLabel => _t('سکانکردنی دەق', 'سکانکرنا دەقی');

  @override
  String get scrimLabel => _t('پەردە', 'پەردە');

  @override
  String get scrimOnTapHintRaw =>
      _t(r'داخستنی "$modalRouteContentName"', r'گرتنا "$modalRouteContentName"');

  @override
  ScriptCategory get scriptCategory => ScriptCategory.tall;

  @override
  String get searchFieldLabel => _t('گەڕان', 'لێگەڕیان');

  @override
  String get searchWebButtonLabel => _t('گەڕان لە وێب', 'لێگەڕیان ل وێبێ');

  @override
  String get selectAllButtonLabel => _t('هەڵبژاردنی هەموو', 'هەلبژارتنا هەموویان');

  @override
  String get selectYearSemanticsLabel => _t('هەڵبژاردنی ساڵ', 'هەلبژارتنا سالێ');

  @override
  String get selectedDateLabel => _t('بەرواری هەڵبژێردراو', 'رێککەفتێ هەلبژارتی');

  @override
  String? get selectedRowCountTitleOne =>
      _t('1 دانە هەڵبژێردراوە', '1 دانە هاتییە هەلبژارتن');

  @override
  String get selectedRowCountTitleOther =>
      _t(r'$selectedRowCount دانە هەڵبژێردراون', r'$selectedRowCount دانە هاتینە هەلبژارتن');

  @override
  String? get selectedRowCountTitleZero =>
      _t('هیچ دیاری نەکراوە', 'چ نەهاتییە هەلبژارتن');

  @override
  String get shareButtonLabel => _t('هاوبەشکردن', 'پشکداریکرن');

  @override
  String get showAccountsLabel =>
      _t('پیشاندانی هەژمارەکان', 'نیشاندانا هەژماران');

  @override
  String get showMenuTooltip => _t('پیشاندانی لیست', 'نیشاندانا لیستێ');

  @override
  String get signedInLabel =>
      _t('چوونەژوورەوە ئەنجامدراوە', 'چوونەژوور هاتییە ئەنجامدان');

  @override
  String get tabLabelRaw =>
      _t(r'تابی $tabIndex لە $tabCount', r'تابا $tabIndex ژ $tabCount');

  @override
  TimeOfDayFormat get timeOfDayFormatRaw => TimeOfDayFormat.h_colon_mm_space_a;

  @override
  String get timePickerDialHelpText => _t('هەڵبژاردنی کات', 'هەلبژارتنا دەمی');

  @override
  String get timePickerHourLabel => _t('کاتژمێر', 'دەمژمێر');

  @override
  String get timePickerHourModeAnnouncement =>
      _t('هەڵبژاردنی کاتژمێرەکان', 'هەلبژارتنا دەمژمێران');

  @override
  String get timePickerInputHelpText => _t('نووسینی کات', 'نڤیسینا دەمی');

  @override
  String get timePickerMinuteLabel => _t('خولەک', 'خۆلەک');

  @override
  String get timePickerMinuteModeAnnouncement =>
      _t('هەڵبژاردنی خولەکەکان', 'هەلبژارتنا خۆلەکان');

  @override
  String get unspecifiedDate => _t('بەروار', 'رێککەفت');

  @override
  String get unspecifiedDateRange => _t('ماوەی بەروار', 'ماوەیێ رێککەفتی');

  @override
  String get viewLicensesButtonLabel =>
      _t('بینینی مۆڵەتەکان', 'دیتنا مۆلەتان');
}

class CkbWidgetLocalizations
    extends LocalizationsDelegate<WidgetsLocalizations> {
  const CkbWidgetLocalizations();

  static final Map<String, Future<WidgetsLocalizations>> _cache = {};

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ckb' || locale.languageCode == 'kmr';

  @override
  Future<WidgetsLocalizations> load(Locale locale) {
    final code = _isBadini(locale.languageCode) ? 'kmr' : 'ckb';
    return _cache.putIfAbsent(
      code,
      () => SynchronousFuture<WidgetsLocalizations>(
        _KurdishWidgetsLocalizations(code),
      ),
    );
  }

  @override
  bool shouldReload(CkbWidgetLocalizations old) => false;
}

class _KurdishWidgetsLocalizations extends GlobalWidgetsLocalizations {
  const _KurdishWidgetsLocalizations(this.kurdishCode)
    : super(TextDirection.rtl);

  final String kurdishCode;

  String _t(String ckb, String kmr) => _pick(kurdishCode, ckb, kmr);

  @override
  String get copyButtonLabel => _t('کۆپیکردن', 'کۆپیکرن');

  @override
  String get cutButtonLabel => _t('بڕین', 'بڕین');

  @override
  String get lookUpButtonLabel => _t('گەڕان', 'لێگەڕیان');

  @override
  String get noResultsFound => _t('هیچ ئەنجامێک نەدۆزرایەوە', 'چ ئەنجام نەهاتنە دیتن');

  @override
  String get pasteButtonLabel => _t('لکاندن', 'لکاندن');

  @override
  String get radioButtonUnselectedLabel => _t('هەڵنەبژێردراوە', 'نەهاتییە هەلبژارتن');

  @override
  String get reorderItemDown => _t('گواستنەوە بۆ خوارەوە', 'ڤەگوهۆڕین بۆ خوارێ');

  @override
  String get reorderItemLeft => _t('گواستنەوە بۆ چەپ', 'ڤەگوهۆڕین بۆ چەپێ');

  @override
  String get reorderItemRight => _t('گواستنەوە بۆ ڕاست', 'ڤەگوهۆڕین بۆ راستێ');

  @override
  String get reorderItemToEnd =>
      _t('گواستنەوە بۆ کۆتایی لیست', 'ڤەگوهۆڕین بۆ دوماهییا لیستێ');

  @override
  String get reorderItemToStart =>
      _t('گواستنەوە بۆ سەرەتای لیست', 'ڤەگوهۆڕین بۆ دەستپێکا لیستێ');

  @override
  String get reorderItemUp => _t('گواستنەوە بۆ سەرەوە', 'ڤەگوهۆڕین بۆ سەری');

  @override
  String get searchResultsFound =>
      _t('ئەنجامەکانی گەڕان دۆزرانەوە', 'ئەنجامێن لێگەڕیانێ هاتنە دیتن');

  @override
  String get searchWebButtonLabel => _t('گەڕان لە وێب', 'لێگەڕیان ل وێبێ');

  @override
  String get selectAllButtonLabel => _t('هەڵبژاردنی هەموو', 'هەلبژارتنا هەموویان');

  @override
  String get shareButtonLabel => _t('هاوبەشکردن', 'پشکداریکرن');
}

class CkbCupertinoLocalizations
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const CkbCupertinoLocalizations();

  static final Map<String, Future<CupertinoLocalizations>> _cache = {};

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ckb' || locale.languageCode == 'kmr';

  @override
  Future<CupertinoLocalizations> load(Locale locale) {
    final code = _isBadini(locale.languageCode) ? 'kmr' : 'ckb';
    return _cache.putIfAbsent(code, () {
      GlobalCupertinoLocalizations.delegate.load(const Locale('en'));
      return SynchronousFuture<CupertinoLocalizations>(
        _KurdishCupertinoLocalizations(
          kurdishCode: code,
          fullYearFormat: intl.DateFormat.y('en'),
          dayFormat: intl.DateFormat.d('en'),
          weekdayFormat: intl.DateFormat.E('en'),
          mediumDateFormat: intl.DateFormat.MMMEd('en'),
          singleDigitHourFormat: intl.DateFormat('HH', 'en'),
          singleDigitMinuteFormat: intl.DateFormat.m('en'),
          doubleDigitMinuteFormat: intl.DateFormat('mm', 'en'),
          singleDigitSecondFormat: intl.DateFormat.s('en'),
          decimalFormat: intl.NumberFormat.decimalPattern('en'),
        ),
      );
    });
  }

  @override
  bool shouldReload(CkbCupertinoLocalizations old) => false;
}

class _KurdishCupertinoLocalizations extends GlobalCupertinoLocalizations {
  const _KurdishCupertinoLocalizations({
    required this.kurdishCode,
    required super.fullYearFormat,
    required super.dayFormat,
    required super.weekdayFormat,
    required super.mediumDateFormat,
    required super.singleDigitHourFormat,
    required super.singleDigitMinuteFormat,
    required super.doubleDigitMinuteFormat,
    required super.singleDigitSecondFormat,
    required super.decimalFormat,
  }) : super(localeName: 'en');

  final String kurdishCode;

  String _t(String ckb, String kmr) => _pick(kurdishCode, ckb, kmr);

  // ---------------------------------------------------------------------------
  // Date / Time / Number formatting
  // ---------------------------------------------------------------------------

  @override
  String datePickerYear(int yearIndex) => yearIndex.toString();

  @override
  String datePickerMonth(int monthIndex) =>
      DateFormatUtils.monthName(monthIndex, localeCode: kurdishCode);

  @override
  String datePickerStandaloneMonth(int monthIndex) =>
      DateFormatUtils.monthName(monthIndex, localeCode: kurdishCode);

  @override
  String datePickerDayOfMonth(int dayIndex, [int? weekDay]) {
    if (weekDay == null) return dayIndex.toString();
    return '${DateFormatUtils.weekdayName(weekDay, localeCode: kurdishCode)} $dayIndex';
  }

  @override
  String datePickerMediumDate(DateTime date) =>
      '${DateFormatUtils.weekdayName(date.weekday, localeCode: kurdishCode)}، '
      '${date.day} ${DateFormatUtils.monthName(date.month, localeCode: kurdishCode)}';

  @override
  String datePickerHour(int hour) => hour.toString();

  @override
  String datePickerMinute(int minute) => minute.toString().padLeft(2, '0');

  @override
  String timerPickerHour(int hour) => hour.toString();

  @override
  String timerPickerMinute(int minute) => minute.toString();

  @override
  String timerPickerSecond(int second) => second.toString();

  // ---------------------------------------------------------------------------
  // Localized Cupertino strings
  // ---------------------------------------------------------------------------

  @override
  String get alertDialogLabel => _t('ئاگادارکردنەوە', 'ئاگەهداری');

  @override
  String get anteMeridiemAbbreviation => _t('پ.ن', 'ب.ن');

  @override
  String get backButtonLabel => _t('گەڕانەوە', 'زڤڕین');

  @override
  String get cancelButtonLabel => _t('هەڵوەشاندنەوە', 'هەڵوەشاندن');

  @override
  String get clearButtonLabel => _t('سڕینەوە', 'ژێبرن');

  @override
  String get collapsedHint => _t('فراوانکراو', 'بەرفرەهـکری');

  @override
  String get copyButtonLabel => _t('کۆپیکردن', 'کۆپیکرن');

  @override
  String get cutButtonLabel => _t('بڕین', 'بڕین');

  @override
  String get datePickerDateOrderString => 'dmy';

  @override
  String get datePickerDateTimeOrderString => 'date_time_dayPeriod';

  @override
  String? get datePickerHourSemanticsLabelOne =>
      _t(r'کاتژمێر $hour', r'دەمژمێر $hour');

  @override
  String get datePickerHourSemanticsLabelOther =>
      _t(r'کاتژمێر $hour', r'دەمژمێر $hour');

  @override
  String? get datePickerMinuteSemanticsLabelOne => _t('1 خولەک', '1 خۆلەک');

  @override
  String get datePickerMinuteSemanticsLabelOther =>
      _t(r'$minute خولەک', r'$minute خۆلەک');

  @override
  String get expandedHint => _t('کۆکراوەتەوە', 'هاتییە کۆمکرن');

  @override
  String get expansionTileCollapsedHint =>
      _t('دوو جار کرتە بکە بۆ فراوانکردن', 'دوو جاران کلیک بکە بۆ بەرفرەهـکرنێ');

  @override
  String get expansionTileCollapsedTapHint =>
      _t('فراوانی بکە بۆ بینینی وردەکاری زیاتر', 'بەرفرەهـ بکە بۆ دیتنا هوورکاریێن زێدەتر');

  @override
  String get expansionTileExpandedHint =>
      _t('دوو جار کرتە بکە بۆ کۆکردنەوە', 'دوو جاران کلیک بکە بۆ کۆمکرنێ');

  @override
  String get expansionTileExpandedTapHint => _t('کۆکردنەوە', 'کۆمکرن');

  @override
  String get lookUpButtonLabel => _t('گەڕان', 'لێگەڕیان');

  @override
  String get menuDismissLabel => _t('داخستنی لیست', 'گرتنا لیستێ');

  @override
  String get modalBarrierDismissLabel => _t('لابردن', 'لادان');

  @override
  String get noSpellCheckReplacementsLabel =>
      _t('هیچ جێگرەوەیەک نەدۆزرایەوە', 'چ جێگر نەهاتنە دیتن');

  @override
  String get pasteButtonLabel => _t('لکاندن', 'لکاندن');

  @override
  String get postMeridiemAbbreviation => _t('د.ن', 'پ.ن');

  @override
  String get searchTextFieldPlaceholderLabel => _t('گەڕان', 'لێگەڕیان');

  @override
  String get searchWebButtonLabel => _t('گەڕان لە وێب', 'لێگەڕیان ل وێبێ');

  @override
  String get selectAllButtonLabel => _t('هەڵبژاردنی هەموو', 'هەلبژارتنا هەموویان');

  @override
  String get shareButtonLabel => _t('هاوبەشکردن…', 'پشکداریکرن…');

  @override
  String get tabSemanticsLabelRaw =>
      _t(r'تابی $tabIndex لە $tabCount', r'تابا $tabIndex ژ $tabCount');

  @override
  String? get timerPickerHourLabelOne => _t('کاتژمێر', 'دەمژمێر');

  @override
  String get timerPickerHourLabelOther => _t('کاتژمێر', 'دەمژمێر');

  @override
  String? get timerPickerMinuteLabelOne => _t('خولەک', 'خۆلەک');

  @override
  String get timerPickerMinuteLabelOther => _t('خولەک', 'خۆلەک');

  @override
  String? get timerPickerSecondLabelOne => _t('چرکە', 'چرکە');

  @override
  String get timerPickerSecondLabelOther => _t('چرکە', 'چرکە');

  @override
  String get todayLabel => _t('ئەمڕۆ', 'ئەڤرۆ');
}
