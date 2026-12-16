import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' as intl;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/services/medical_report_pdf_service.dart';

/// Budget & expenses report (net profit, budget cap, category breakdown, and ledger) as an A4 PDF.
class ExpensesPdfService {
  static const _accent = PdfColor.fromInt(0xFFF97316);
  static const _accentLight = PdfColor.fromInt(0xFFFFF7ED);
  static const _green = PdfColor.fromInt(0xFF10B981);
  static const _red = PdfColor.fromInt(0xFFEF4444);
  static const _amber = PdfColor.fromInt(0xFFD97706);
  static const _blue = PdfColor.fromInt(0xFF2563EB);
  static const _slate = PdfColor.fromInt(0xFF0F172A);
  static const _muted = PdfColor.fromInt(0xFF64748B);
  static const _border = PdfColor.fromInt(0xFFE2E8F0);
  static const _bg = PdfColor.fromInt(0xFFF8FAFC);

  static const Map<String, String> categoryLabels = {
    'salaries': 'مووچەی کارمەندان',
    'transport': 'کرێی هاتوچۆ و بەنزین',
    'lab_supplies': 'کەلوپەل و کەرەستەی تاقیگە',
    'marketing': 'مارکێتینگ و ڕیکلام',
    'maintenance': 'چاودێری و چاککردنەوە',
    'rent': 'کرێی شوێن / ئۆفیس',
    'other': 'خەرجی تر',
  };

  /// The bundled Rabar font does not include color emoji glyphs.
  static final _emoji = RegExp(
    r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
    unicode: true,
  );

  static String _clean(dynamic v) =>
      (v ?? '').toString().replaceAll(_emoji, '').replaceAll(RegExp(r'\s+'), ' ').trim();

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  static String _iqd(dynamic v) {
    final d = _num(v);
    final absFormatted = intl.NumberFormat('#,##0').format(d.abs().round());
    return '${d < 0 ? '-' : ''}$absFormatted د.ع';
  }

  static String _categoryLabel(dynamic id) {
    final key = (id ?? '').toString().trim();
    return categoryLabels[key] ?? (key.isEmpty ? 'خەرجی تر' : key);
  }

  static String _dateStr(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) return '-';
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(s);
    if (m != null) return m.group(1)!.replaceAll('-', '/');
    final parsed = DateTime.tryParse(s)?.toLocal();
    if (parsed != null) return intl.DateFormat('yyyy/MM/dd').format(parsed);
    return s;
  }

  static String _periodBadge(Map summary, Map filters) {
    final mode = (summary['period_mode'] ?? filters['period_mode'] ?? '').toString();
    final from = (summary['from'] ?? filters['from'] ?? '').toString().trim();
    final to = (summary['to'] ?? filters['to'] ?? '').toString().trim();

    if (mode == 'all' || summary['period'] == 'all') {
      return 'هەموو کاتەکان';
    }
    if (from.isNotEmpty || to.isNotEmpty) {
      if (from == to || to.isEmpty) {
        return 'بەروار: ${from.replaceAll('-', '/')}';
      }
      if (from.isEmpty) {
        return 'بەروار: ${to.replaceAll('-', '/')}';
      }
      return 'ماوە: ${from.replaceAll('-', '/')} - ${to.replaceAll('-', '/')}';
    }
    final m = (summary['month'] ?? filters['month'] ?? DateTime.now().month).toString().padLeft(2, '0');
    final y = (summary['year'] ?? filters['year'] ?? DateTime.now().year).toString();
    return 'مانگ: $m / $y';
  }

  static String _fileName(Map summary, Map filters) {
    final mode = (summary['period_mode'] ?? filters['period_mode'] ?? '').toString();
    final from = (summary['from'] ?? filters['from'] ?? '').toString().trim();
    final to = (summary['to'] ?? filters['to'] ?? '').toString().trim();

    if (mode == 'all' || summary['period'] == 'all') {
      return 'DrRoom_Expenses_all.pdf';
    }
    if (from.isNotEmpty || to.isNotEmpty) {
      if (from == to || to.isEmpty) return 'DrRoom_Expenses_$from.pdf';
      return 'DrRoom_Expenses_${from}_$to.pdf';
    }
    final m = (summary['month'] ?? filters['month'] ?? DateTime.now().month).toString().padLeft(2, '0');
    final y = (summary['year'] ?? filters['year'] ?? DateTime.now().year).toString();
    return 'DrRoom_Expenses_$y-$m.pdf';
  }

  static Future<pw.Document> generate(Map<String, dynamic> data) async {
    final ttf = pw.Font.ttf(await rootBundle.load('fonts/Rabar-Regular.ttf'));
    final ttfBold = pw.Font.ttf(await rootBundle.load('fonts/Rabar-Bold.ttf'));

    final summary = (data['summary'] as Map?) ?? {};
    final filters = (data['filters'] as Map?) ?? {};
    final branding = (data['branding'] as Map?) ?? {};
    final expenses = ((data['expenses'] as List?) ?? []).whereType<Map>().toList();
    final byCategory = ((summary['by_category'] as List?) ?? []).whereType<Map>().toList();
    final truncated = data['truncated'] == true;

    pw.MemoryImage? logo;
    try {
      final bytes = await rootBundle.load('assets/images/app_icon.png');
      logo = pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {}
    final remoteLogo = await MedicalReportPdfService.downloadImageBytes(branding['logo_url']?.toString());
    if (remoteLogo != null) {
      try {
        logo = pw.MemoryImage(remoteLogo);
      } catch (_) {}
    }

    String brand(String key, String fallback) {
      final v = _clean(branding[key]);
      return v.isEmpty ? fallback : v;
    }

    final title = brand('header_title', 'دکتۆر ڕۆم - Dr. Room');
    final footer = brand('footer_text', 'پەسەندکراوە لەلایەن بەشی دارایی Dr. Room');
    final generatedAt = _clean(data['generated_at']).isNotEmpty
        ? _clean(data['generated_at'])
        : intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    final totalExpenses = _num(summary['total_expenses']);
    final expensesCount = (summary['expenses_count'] as num?)?.toInt() ?? expenses.length;
    final totalCommission = _num(summary['total_commission_revenue']);
    final grossVolume = _num(summary['total_gross_volume']);
    final completedOrders = (summary['completed_orders_count'] as num?)?.toInt() ?? 0;
    final netProfit = _num(summary['net_profit']);

    final monthlyBudget = _num(summary['monthly_budget']);
    final monthExpenses = summary.containsKey('month_expenses')
        ? _num(summary['month_expenses'])
        : totalExpenses;
    final budgetRemaining = monthlyBudget > 0 ? _num(summary['budget_remaining']) : 0.0;
    final budgetPct = monthlyBudget > 0 ? _num(summary['budget_used_percent']) : 0.0;
    final budgetMonthLabel =
        '${(summary['month'] ?? DateTime.now().month).toString().padLeft(2, '0')} / ${summary['year'] ?? DateTime.now().year}';

    final catFilter = (filters['category'] ?? 'all').toString().trim();
    final searchFilter = _clean(filters['search']);
    final filterBits = <String>[
      if (catFilter.isNotEmpty && catFilter != 'all') 'پۆلێن: ${_categoryLabel(catFilter)}',
      if (searchFilter.isNotEmpty) 'گەڕان: $searchFilter',
    ];

    final ledgerSum = expenses.fold<double>(0.0, (acc, row) => acc + _num(row['amount']));

    final activeLocale = intl.Intl.getCurrentLocale().toLowerCase();
    final pdfDir = activeLocale.startsWith('en') ? pw.TextDirection.ltr : pw.TextDirection.rtl;
    final pageStr = activeLocale.startsWith('en')
        ? 'Page'
        : (activeLocale.startsWith('ar') ? 'صفحة' : (activeLocale.startsWith('kmr') ? 'بەرپەڕ' : 'لاپەڕە'));
    final ofStr = activeLocale.startsWith('en')
        ? 'of'
        : (activeLocale.startsWith('ar') ? 'من' : (activeLocale.startsWith('kmr') ? 'ژ' : 'لە'));

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(base: ttf, bold: ttfBold),
        textDirection: pdfDir,
        footer: (context) => pw.Column(
          children: [
            pw.Divider(color: _border),
            pw.SizedBox(height: 4),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(footer, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
                pw.Text('$pageStr ${context.pageNumber} $ofStr ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
              ],
            ),
          ],
        ),
        build: (context) => [
          // Header
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: _bg,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
              border: pw.Border.all(color: _border),
            ),
            child: pw.Row(
              children: [
                if (logo != null)
                  pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.Image(logo, width: 46, height: 46, fit: pw.BoxFit.cover),
                  ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(title, style: pw.TextStyle(font: ttfBold, fontSize: 15, color: _accent)),
                      pw.SizedBox(height: 2),
                      pw.Text('ڕاپۆرتی بودجە و خەرجییەکان',
                          style: const pw.TextStyle(fontSize: 11, color: _slate)),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: const pw.BoxDecoration(
                        color: _accent,
                        borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Text(
                        _periodBadge(summary, filters),
                        style: pw.TextStyle(font: ttfBold, fontSize: 9.5, color: PdfColors.white),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(generatedAt, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
                  ],
                ),
              ],
            ),
          ),
          if (filterBits.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Text(filterBits.join('   •   '), style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ],
          pw.SizedBox(height: 16),

          // Financial KPIs
          pw.Row(
            children: [
              _kpi('قازانجی پوخت', _iqd(netProfit), 'کۆمیشن - خەرجی', netProfit >= 0 ? _green : _red, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('داهاتی کۆمیشن', _iqd(totalCommission), '$completedOrders داواکاری تەواوکراو', _green, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('کۆی خەرجی', _iqd(totalExpenses), '$expensesCount تۆمار', _accent, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('فرۆشی گشتی', _iqd(grossVolume), '$completedOrders داواکاری', _blue, ttfBold),
            ],
          ),

          // Monthly budget section (when defined for this period)
          if (monthlyBudget > 0) ...[
            pw.SizedBox(height: 14),
            _buildBudgetBox(
              budgetMonthLabel: budgetMonthLabel,
              monthlyBudget: monthlyBudget,
              monthExpenses: monthExpenses,
              budgetRemaining: budgetRemaining,
              budgetPct: budgetPct,
              ttfBold: ttfBold,
            ),
          ],

          // Category breakdown table
          if (byCategory.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text('دابەشبوونی خەرجییەکان بەپێی پۆلێن',
                style: pw.TextStyle(font: ttfBold, fontSize: 11.5, color: _slate)),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.7),
              columnWidths: const {
                0: pw.FlexColumnWidth(2.8),
                1: pw.FlexColumnWidth(1.0),
                2: pw.FlexColumnWidth(1.9),
                3: pw.FlexColumnWidth(1.0),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _accentLight),
                  children: ['پۆلێن', 'ژمارە', 'کۆی بڕ', 'ڕێژە']
                      .map((h) => _cell(h, bold: ttfBold))
                      .toList(),
                ),
                ...byCategory.map((c) {
                  final amt = _num(c['total_amount']);
                  final pct = _num(c['percent']);
                  return pw.TableRow(children: [
                    _cell(_categoryLabel(c['category']), align: pw.TextAlign.right),
                    _cell('${c['count'] ?? 0}'),
                    _cell(_iqd(amt), color: _red),
                    _cell('${pct.toStringAsFixed(1)}%'),
                  ]);
                }),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _bg),
                  children: [
                    _cell('کۆی گشتی', bold: ttfBold, align: pw.TextAlign.right),
                    _cell('$expensesCount', bold: ttfBold),
                    _cell(_iqd(totalExpenses), bold: ttfBold, color: _red),
                    _cell(totalExpenses > 0 ? '100%' : '0%', bold: ttfBold),
                  ],
                ),
              ],
            ),
          ],

          pw.SizedBox(height: 18),
          pw.Text('تۆماری وردی خەرجییەکان',
              style: pw.TextStyle(font: ttfBold, fontSize: 11.5, color: _slate)),
          pw.SizedBox(height: 6),

          if (expenses.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 28),
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: _bg,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(color: _border),
              ),
              child: pw.Text('هیچ خەرجییەک بۆ ئەم ماوەیە تۆمار نەکراوە',
                  style: const pw.TextStyle(fontSize: 10.5, color: _muted)),
            )
          else ...[
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.7),
              columnWidths: const {
                0: pw.FlexColumnWidth(1.2),
                1: pw.FlexColumnWidth(2.4),
                2: pw.FlexColumnWidth(1.7),
                3: pw.FlexColumnWidth(1.5),
                4: pw.FlexColumnWidth(2.0),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _accentLight),
                  children: ['بەروار', 'ناونیشان', 'پۆلێن', 'بڕ', 'تێبینی / تۆمارکەر']
                      .map((h) => _cell(h, bold: ttfBold))
                      .toList(),
                ),
                ...expenses.map((e) {
                  final expTitle = _clean(e['title']);
                  final notes = _clean(e['notes']);
                  final creator = e['creator'] is Map ? _clean((e['creator'] as Map)['name']) : '';
                  final metaParts = <String>[
                    if (notes.isNotEmpty) notes,
                    if (creator.isNotEmpty) 'تۆمارکەر: $creator',
                  ];
                  return pw.TableRow(children: [
                    _cell(_dateStr(e['expense_date'])),
                    _cell(expTitle.isEmpty ? '—' : expTitle, align: pw.TextAlign.right),
                    _cell(_categoryLabel(e['category'])),
                    _cell(_iqd(e['amount']), bold: ttfBold, color: _red),
                    _cell(
                      metaParts.isEmpty ? '—' : metaParts.join(' • '),
                      align: pw.TextAlign.right,
                      color: _muted,
                    ),
                  ]);
                }),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _bg),
                  children: [
                    _cell('${expenses.length}', bold: ttfBold),
                    _cell('کۆی گشتی خەرجییە تۆمارکراوەکان', bold: ttfBold, align: pw.TextAlign.right),
                    _cell('-'),
                    _cell(_iqd(ledgerSum), bold: ttfBold, color: _red),
                    _cell(''),
                  ],
                ),
              ],
            ),
            if (truncated) ...[
              pw.SizedBox(height: 8),
              pw.Text(
                'تێبینی: تەنها یەکەم ١٠٠٠ تۆماری خەرجی لەم ڕاپۆرتەدا پیشاندراون.',
                style: const pw.TextStyle(fontSize: 8.5, color: _amber),
              ),
            ],
          ],
        ],
      ),
    );

    return pdf;
  }

  static pw.Widget _buildBudgetBox({
    required String budgetMonthLabel,
    required double monthlyBudget,
    required double monthExpenses,
    required double budgetRemaining,
    required double budgetPct,
    required pw.Font ttfBold,
  }) {
    final barColor = budgetPct >= 100 ? _red : (budgetPct >= 75 ? _amber : _green);
    final fraction = monthlyBudget > 0 ? (monthExpenses / monthlyBudget).clamp(0.0, 1.0) : 0.0;
    final usedFlex = (fraction * 1000).round();
    final restFlex = 1000 - usedFlex;

    return pw.Container(
      padding: const pw.EdgeInsets.all(11),
      decoration: pw.BoxDecoration(
        color: _bg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        border: pw.Border.all(color: _border),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('بودجەی مانگانە ($budgetMonthLabel)',
                  style: pw.TextStyle(font: ttfBold, fontSize: 10.5, color: _slate)),
              pw.Text('سنووری دیاریکراو: ${_iqd(monthlyBudget)}',
                  style: pw.TextStyle(font: ttfBold, fontSize: 9.5, color: _blue)),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.ClipRRect(
            horizontalRadius: 4,
            verticalRadius: 4,
            child: pw.Container(
              height: 7,
              color: _border,
              child: pw.Row(
                children: [
                  if (usedFlex > 0)
                    pw.Expanded(
                      flex: usedFlex,
                      child: pw.Container(color: barColor),
                    ),
                  if (restFlex > 0)
                    pw.Expanded(
                      flex: restFlex,
                      child: pw.Container(color: _border),
                    ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'بەکارهاتووی مانگ: ${_iqd(monthExpenses)} (${budgetPct.toStringAsFixed(1)}%)',
                style: pw.TextStyle(font: ttfBold, fontSize: 9, color: barColor),
              ),
              pw.Text(
                budgetRemaining >= 0
                    ? 'ماوە: ${_iqd(budgetRemaining)}'
                    : 'تێپەڕینی بودجە: ${_iqd(budgetRemaining.abs())}',
                style: pw.TextStyle(
                  font: ttfBold,
                  fontSize: 9,
                  color: budgetRemaining < 0 ? _red : _muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _kpi(String label, String value, String caption, PdfColor color, pw.Font bold) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          border: pw.Border.all(color: _border),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
            pw.SizedBox(height: 3),
            pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 10.5, color: color)),
            pw.SizedBox(height: 2),
            pw.Text(caption, style: const pw.TextStyle(fontSize: 8, color: _muted)),
          ],
        ),
      ),
    );
  }

  static pw.Widget _cell(
    String text, {
    pw.Font? bold,
    PdfColor color = _slate,
    pw.TextAlign align = pw.TextAlign.center,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(font: bold, fontSize: 8.5, color: color),
      ),
    );
  }

  /// Native preview with print / save-to-files.
  static Future<void> preview(Map<String, dynamic> data) async {
    final pdf = await generate(data);
    await Printing.layoutPdf(
      name: _fileName((data['summary'] as Map?) ?? {}, (data['filters'] as Map?) ?? {}),
      onLayout: (_) async => pdf.save(),
    );
  }

  /// System share sheet (Save to Files, WhatsApp, ...).
  static Future<void> share(Map<String, dynamic> data) async {
    final pdf = await generate(data);
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: _fileName((data['summary'] as Map?) ?? {}, (data['filters'] as Map?) ?? {}),
    );
  }
}
