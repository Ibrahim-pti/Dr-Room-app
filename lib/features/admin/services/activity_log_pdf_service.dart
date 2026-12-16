import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' as intl;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/services/medical_report_pdf_service.dart';

/// Activity-log (who changed what, and when) report as an A4 PDF.
///
/// Expects the payload shape of `GET /admin/activity-logs/export`:
/// `{ logs: [...], summary: {total, staff, by_action}, filters: {from, to, action, search},
///    branding: {...}, generated_at, truncated }`.
class ActivityLogPdfService {
  static const _primary = PdfColor.fromInt(0xFF475569);
  static const _primaryLight = PdfColor.fromInt(0xFFF1F5F9);
  static const _green = PdfColor.fromInt(0xFF10B981);
  static const _blue = PdfColor.fromInt(0xFF2563EB);
  static const _red = PdfColor.fromInt(0xFFEF4444);
  static const _amber = PdfColor.fromInt(0xFFD97706);
  static const _text = PdfColor.fromInt(0xFF0F172A);
  static const _muted = PdfColor.fromInt(0xFF64748B);
  static const _border = PdfColor.fromInt(0xFFE2E8F0);
  static const _bg = PdfColor.fromInt(0xFFF8FAFC);

  /// Kurdish label + colour for an `action` value, shared with the screen.
  static (String, PdfColor) actionInfo(String action) => switch (action) {
        'created' => ('زیادکرا', _green),
        'updated' => ('دەستکاریکرا', _blue),
        'deleted' => ('سڕایەوە', _red),
        'hid_review' => ('کۆمێنت شاردرایەوە', _amber),
        'restored_review' => ('کۆمێنت گەڕایەوە', _green),
        'deleted_review' => ('کۆمێنت سڕایەوە', _red),
        _ => (action, _muted),
      };

  /// The built-in PDF font has no emoji glyphs; they would print as empty boxes.
  static final _emoji = RegExp(
    r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
    unicode: true,
  );

  static String _clean(dynamic v) =>
      (v ?? '').toString().replaceAll(_emoji, '').replaceAll(RegExp(r'\s+'), ' ').trim();

  static DateTime? _date(dynamic raw) => DateTime.tryParse('$raw')?.toLocal();

  static String _rangeLabel(Map filters) {
    final from = (filters['from'] ?? '').toString();
    final to = (filters['to'] ?? '').toString();
    if (from.isEmpty && to.isEmpty) return 'هەموو کاتەکان';
    if (from == to) return from.replaceAll('-', '/');
    return '${from.isEmpty ? '...' : from.replaceAll('-', '/')}  -  ${to.isEmpty ? '...' : to.replaceAll('-', '/')}';
  }

  static String _fileName(Map filters) {
    final from = (filters['from'] ?? '').toString();
    final to = (filters['to'] ?? '').toString();
    final stamp = intl.DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final range = (from.isEmpty && to.isEmpty) ? 'all' : '${from}_$to';
    return 'DrRoom_ActivityLog_${range}_$stamp.pdf';
  }

  static Future<pw.Document> generate(Map<String, dynamic> data) async {
    final ttf = pw.Font.ttf(await rootBundle.load('fonts/Rabar-Regular.ttf'));
    final ttfBold = pw.Font.ttf(await rootBundle.load('fonts/Rabar-Bold.ttf'));

    final branding = (data['branding'] as Map?) ?? {};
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
      final v = branding[key]?.toString().trim() ?? '';
      return v.isEmpty ? fallback : v;
    }

    final title = brand('header_title', 'دکتۆر ڕۆم - Dr. Room');
    final footer = brand('footer_text', 'پەسەندکراوە لەلایەن بەشی بەڕێوەبردنی Dr. Room');

    final logs = ((data['logs'] as List?) ?? []).whereType<Map>().toList();
    final summary = (data['summary'] as Map?) ?? {};
    final filters = (data['filters'] as Map?) ?? {};
    final byAction = ((summary['by_action'] as Map?) ?? {}).map((k, v) => MapEntry('$k', (v as num?)?.toInt() ?? 0));
    final total = (summary['total'] as num?)?.toInt() ?? logs.length;
    final staff = (summary['staff'] as num?)?.toInt() ?? 0;
    final truncated = data['truncated'] == true;
    final generatedAt =
        data['generated_at']?.toString() ?? intl.DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    final actionFilter = (filters['action'] ?? '').toString();
    final moderatedReviews = (byAction['hid_review'] ?? 0) +
        (byAction['restored_review'] ?? 0) +
        (byAction['deleted_review'] ?? 0);
    final searchFilter = (filters['search'] ?? '').toString().trim();
    final filterBits = <String>[
      if (actionFilter.isNotEmpty) 'جۆر: ${actionInfo(actionFilter).$1}',
      if (searchFilter.isNotEmpty) 'گەڕان: $searchFilter',
    ];

    // Group rows per local day so the report reads as a daily journal.
    final days = <String, List<Map>>{};
    for (final l in logs) {
      final d = _date(l['created_at']);
      final key = d == null ? '-' : intl.DateFormat('yyyy/MM/dd').format(d);
      days.putIfAbsent(key, () => []).add(l);
    }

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
                      pw.Text(title, style: pw.TextStyle(font: ttfBold, fontSize: 15, color: _primary)),
                      pw.SizedBox(height: 2),
                      pw.Text('ڕاپۆرتی تۆماری چالاکییەکان', style: const pw.TextStyle(fontSize: 11, color: _text)),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: const pw.BoxDecoration(
                        color: _primary,
                        borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Text('ماوە: ${_rangeLabel(filters)}',
                          style: pw.TextStyle(font: ttfBold, fontSize: 9.5, color: PdfColors.white)),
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

          // KPIs
          pw.Row(
            children: [
              _kpi('کۆی چالاکییەکان', '$total', 'تۆمار', _primary, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('ستافی چالاک', '$staff', 'کەس', _blue, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('زیادکرا', '${byAction['created'] ?? 0}', 'جار', _green, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('دەستکاریکرا', '${byAction['updated'] ?? 0}', 'جار', _blue, ttfBold),
              pw.SizedBox(width: 8),
              _kpi('سڕایەوە', '${byAction['deleted'] ?? 0}', 'جار', _red, ttfBold),
              if (moderatedReviews > 0 || actionFilter.endsWith('_review')) ...[
                pw.SizedBox(width: 8),
                _kpi('چاودێری کۆمێنت', '$moderatedReviews', 'جار', _amber, ttfBold),
              ],
            ],
          ),
          pw.SizedBox(height: 18),

          if (logs.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 40),
              alignment: pw.Alignment.center,
              child: pw.Text('هیچ چالاکییەک لەم ماوەیەدا تۆمار نەکراوە',
                  style: const pw.TextStyle(fontSize: 12, color: _muted)),
            )
          else
            for (final entry in days.entries) ...[
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: const pw.BoxDecoration(
                  color: _primaryLight,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(entry.key, style: pw.TextStyle(font: ttfBold, fontSize: 10.5, color: _text)),
                    pw.Text('${entry.value.length} چالاکی',
                        style: const pw.TextStyle(fontSize: 9, color: _muted)),
                  ],
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Table(
                border: pw.TableBorder.all(color: _border, width: 0.6),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.1),
                  1: pw.FlexColumnWidth(1.9),
                  2: pw.FlexColumnWidth(1.7),
                  3: pw.FlexColumnWidth(4),
                },
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: _bg),
                    children: ['کات', 'ستاف', 'کردار', 'بابەت']
                        .map((h) => _cell(h, bold: ttfBold, color: _muted))
                        .toList(),
                  ),
                  ...entry.value.map((l) {
                    final info = actionInfo((l['action'] ?? '').toString());
                    final d = _date(l['created_at']);
                    final role = _clean(l['user_role']);
                    final who = _clean(l['user_name']);
                    return pw.TableRow(children: [
                      _cell(d == null ? '-' : intl.DateFormat('HH:mm').format(d)),
                      _cell(who.isEmpty ? 'سیستەم' : (role.isEmpty ? who : '$who ($role)')),
                      _cell(info.$1, bold: ttfBold, color: info.$2),
                      _cell(_clean(l['subject_label']).isEmpty ? '—' : _clean(l['subject_label']), align: pw.TextAlign.right),
                    ]);
                  }),
                ],
              ),
              pw.SizedBox(height: 12),
            ],

          if (truncated)
            pw.Text(
              'تێبینی: تەنها نوێترین ${logs.length} تۆمار لەم ڕاپۆرتەدا پیشان دراون. بۆ بینینی هەموو تۆمارەکان ماوەکە کورت بکەرەوە.',
              style: const pw.TextStyle(fontSize: 9, color: _amber),
            ),
        ],
      ),
    );
    return pdf;
  }

  static pw.Widget _kpi(String label, String value, String caption, PdfColor color, pw.Font bold) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(9),
        decoration: pw.BoxDecoration(
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
          border: pw.Border.all(color: _border),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
            pw.SizedBox(height: 3),
            pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 14, color: color)),
            pw.SizedBox(height: 1),
            pw.Text(caption, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
          ],
        ),
      ),
    );
  }

  static pw.Widget _cell(String text, {pw.Font? bold, PdfColor color = _text, pw.TextAlign align = pw.TextAlign.center}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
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
      name: _fileName((data['filters'] as Map?) ?? {}),
      onLayout: (_) async => pdf.save(),
    );
  }

  /// System share sheet (Save to Files, WhatsApp, …).
  static Future<void> share(Map<String, dynamic> data) async {
    final pdf = await generate(data);
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: _fileName((data['filters'] as Map?) ?? {}),
    );
  }
}
