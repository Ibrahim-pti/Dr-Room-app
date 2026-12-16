import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' as intl;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/services/medical_report_pdf_service.dart';
import '../../../core/utils/date_format_utils.dart';
import '../../../core/utils/time_format_utils.dart';

/// Metric box rendered near the top of an admin PDF report.
class AdminPdfKpi {
  final String label;
  final String value;
  final String caption;
  final PdfColor? color;

  const AdminPdfKpi({
    required this.label,
    required this.value,
    this.caption = '',
    this.color,
  });
}

/// Column definition for a tabular section inside an admin PDF report.
class AdminPdfColumn {
  final String header;
  final double flex;
  final pw.TextAlign align;

  const AdminPdfColumn({
    required this.header,
    this.flex = 1.0,
    this.align = pw.TextAlign.center,
  });
}

/// Single styled cell inside an [AdminPdfSection] table row.
class AdminPdfCell {
  final String text;
  final bool bold;
  final PdfColor? color;
  final pw.TextAlign? align;

  const AdminPdfCell(
    this.text, {
    this.bold = false,
    this.color,
    this.align,
  });
}

/// Key-value detail item rendered in a two-column profile summary grid.
class AdminPdfInfoItem {
  final String label;
  final String value;

  const AdminPdfInfoItem({
    required this.label,
    required this.value,
  });
}

/// Tabular section rendered inside an [AdminReportPayload].
class AdminPdfSection {
  final String? title;
  final List<AdminPdfColumn> columns;
  final List<List<AdminPdfCell>> rows;
  final String emptyMessage;

  const AdminPdfSection({
    this.title,
    required this.columns,
    required this.rows,
    this.emptyMessage = 'هیچ تۆمارێک بۆ پیشاندان نییە',
  });
}

/// Complete structured payload for generating a branded Dr. Room Admin PDF.
class AdminReportPayload {
  final String reportTitle;
  final String? reportSubtitle;
  final String fileNamePrefix;
  final PdfColor accentColor;
  final String badgeLabel;
  final List<String> filterNotes;
  final List<AdminPdfKpi> kpis;
  final String? infoSectionTitle;
  final List<AdminPdfInfoItem> infoItems;
  final List<AdminPdfSection> sections;
  final Map<String, dynamic> branding;
  final DateTime? generatedAt;
  final String localeCode;

  const AdminReportPayload({
    required this.reportTitle,
    this.reportSubtitle,
    required this.fileNamePrefix,
    this.accentColor = AdminReportPdfService.blue,
    this.badgeLabel = 'ڕاپۆرتی سیستەم',
    this.filterNotes = const [],
    this.kpis = const [],
    this.infoSectionTitle,
    this.infoItems = const [],
    this.sections = const [],
    this.branding = const {},
    this.generatedAt,
    this.localeCode = 'ckb',
  });

  AdminReportPayload copyWith({
    Map<String, dynamic>? branding,
  }) {
    return AdminReportPayload(
      reportTitle: reportTitle,
      reportSubtitle: reportSubtitle,
      fileNamePrefix: fileNamePrefix,
      accentColor: accentColor,
      badgeLabel: badgeLabel,
      filterNotes: filterNotes,
      kpis: kpis,
      infoSectionTitle: infoSectionTitle,
      infoItems: infoItems,
      sections: sections,
      branding: branding ?? this.branding,
      generatedAt: generatedAt,
      localeCode: localeCode,
    );
  }
}

/// Shared RTL A4 PDF generator for all Dr. Room Admin operational directories,
/// listings, and individual entity reports.
class AdminReportPdfService {
  const AdminReportPdfService._();

  static const PdfColor blue = PdfColor.fromInt(0xFF2563EB);
  static const PdfColor emerald = PdfColor.fromInt(0xFF10B981);
  static const PdfColor pink = PdfColor.fromInt(0xFFEC4899);
  static const PdfColor violet = PdfColor.fromInt(0xFF7C3AED);
  static const PdfColor teal = PdfColor.fromInt(0xFF0D9488);
  static const PdfColor indigo = PdfColor.fromInt(0xFF4F46E5);
  static const PdfColor amber = PdfColor.fromInt(0xFFD97706);
  static const PdfColor red = PdfColor.fromInt(0xFFEF4444);
  static const PdfColor slate = PdfColor.fromInt(0xFF475569);

  static const PdfColor _text = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _muted = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _border = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _bg = PdfColor.fromInt(0xFFF8FAFC);

  static final _emoji = RegExp(
    r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
    unicode: true,
  );

  /// Strips emoji glyphs (unsupported by bundled TTFs) and collapses whitespace.
  static String clean(dynamic value, {String fallback = '—'}) {
    final s = (value ?? '')
        .toString()
        .replaceAll(_emoji, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s.isEmpty ? fallback : s;
  }

  /// Formats any date/datetime string or [DateTime] in strict 12-hour format.
  static String formatDateTime12(
    dynamic raw, {
    String localeCode = 'ckb',
    String fallback = '—',
  }) {
    if (raw is DateTime) {
      return DateFormatUtils.formatDateTime12(raw, localeCode: localeCode);
    }
    final s = DateFormatUtils.normalizeDigits((raw ?? '').toString().trim());
    if (s.isEmpty) return fallback;
    final normalized = s.replaceFirstMapped(
      RegExp(r'^(\d{4}-\d{2}-\d{2})[\sT](\d):(\d{2})'),
      (m) => '${m.group(1)} 0${m.group(2)}:${m.group(3)}',
    );
    if (RegExp(r'\d{2}:\d{2}').hasMatch(normalized)) {
      return clean(
        TimeFormatUtils.format12DateTime(normalized, localeCode: localeCode),
        fallback: fallback,
      );
    }
    return clean(
      DateFormatUtils.formatIsoShortDate(normalized, localeCode: localeCode),
      fallback: fallback,
    );
  }

  /// Formats IQD currency amounts cleanly with Western separators.
  static String formatIqd(dynamic raw, {String fallback = '0 د.ع'}) {
    final v = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
    if (v <= 0) return fallback;
    return '${intl.NumberFormat('#,##0', 'en_US').format(v.round())} د.ع';
  }

  static String _fileName(AdminReportPayload payload) {
    final now = payload.generatedAt ?? DateTime.now();
    final stamp = intl.DateFormat('yyyyMMdd_HHmm', 'en_US').format(now);
    final safePrefix = payload.fileNamePrefix
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'DrRoom_${safePrefix}_$stamp.pdf';
  }

  /// Generates the PDF [pw.Document] with bundled Rabar fonts & optional branding.
  static Future<pw.Document> generate(
    AdminReportPayload payload, {
    List<int>? regularFontBytes,
    List<int>? boldFontBytes,
    List<int>? logoBytes,
    bool fetchRemoteLogo = true,
  }) async {
    final regData = regularFontBytes != null
        ? pw.Font.ttf(regularFontBytes.letByteData())
        : pw.Font.ttf(await rootBundle.load('fonts/Rabar-Regular.ttf'));
    final boldData = boldFontBytes != null
        ? pw.Font.ttf(boldFontBytes.letByteData())
        : pw.Font.ttf(await rootBundle.load('fonts/Rabar-Bold.ttf'));

    pw.MemoryImage? logo;
    if (logoBytes != null) {
      logo = pw.MemoryImage(logoBytes.toUint8List());
    } else {
      try {
        final local = await rootBundle.load('assets/images/app_icon.png');
        logo = pw.MemoryImage(local.buffer.asUint8List());
      } catch (_) {}
      final remoteUrl = payload.branding['logo_url']?.toString();
      if (fetchRemoteLogo && remoteUrl != null && remoteUrl.trim().isNotEmpty) {
        final remote = await MedicalReportPdfService.downloadImageBytes(
          remoteUrl,
        );
        if (remote != null) {
          try {
            logo = pw.MemoryImage(remote);
          } catch (_) {}
        }
      }
    }

    String brand(String key, String fallback) {
      final v = (payload.branding[key] ?? '').toString().trim();
      return v.isEmpty ? fallback : clean(v, fallback: fallback);
    }

    final brandTitle = brand('header_title', 'دکتۆر ڕۆم - Dr. Room');
    final footerText = brand(
      'footer_text',
      'پەسەندکراوە لەلایەن بەشی بەڕێوەبردنی Dr. Room',
    );
    final generatedAt12 = formatDateTime12(
      payload.generatedAt ?? DateTime.now(),
      localeCode: payload.localeCode,
    );

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        theme: pw.ThemeData.withFont(base: regData, bold: boldData),
        textDirection: pw.TextDirection.rtl,
        footer: (context) => pw.Column(
          children: [
            pw.Divider(color: _border, thickness: 0.7),
            pw.SizedBox(height: 4),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  footerText,
                  style: const pw.TextStyle(fontSize: 8, color: _muted),
                ),
                pw.Text(
                  'لاپەڕە ${context.pageNumber} لە ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 8, color: _muted),
                ),
              ],
            ),
          ],
        ),
        build: (_) {
          final widgets = <pw.Widget>[];

          // Branded Top Header Box
          widgets.add(
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: _bg,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                border: pw.Border.all(color: _border),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  if (logo != null) ...[
                    pw.ClipRRect(
                      horizontalRadius: 8,
                      verticalRadius: 8,
                      child: pw.Image(
                        logo,
                        width: 44,
                        height: 44,
                        fit: pw.BoxFit.cover,
                      ),
                    ),
                    pw.SizedBox(width: 12),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          brandTitle,
                          style: pw.TextStyle(
                            font: boldData,
                            fontSize: 13.5,
                            color: payload.accentColor,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          clean(payload.reportTitle),
                          style: pw.TextStyle(
                            font: boldData,
                            fontSize: 12,
                            color: _text,
                          ),
                        ),
                        if ((payload.reportSubtitle ?? '').trim().isNotEmpty) ...[
                          pw.SizedBox(height: 1),
                          pw.Text(
                            clean(payload.reportSubtitle),
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: _muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: pw.BoxDecoration(
                          color: payload.accentColor,
                          borderRadius: const pw.BorderRadius.all(
                            pw.Radius.circular(6),
                          ),
                        ),
                        child: pw.Text(
                          clean(payload.badgeLabel),
                          style: pw.TextStyle(
                            font: boldData,
                            fontSize: 9,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        generatedAt12,
                        style: const pw.TextStyle(fontSize: 8, color: _muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );

          final cleanFilters = payload.filterNotes
              .map((n) => clean(n, fallback: ''))
              .where((n) => n.isNotEmpty)
              .toList();
          if (cleanFilters.isNotEmpty) {
            widgets.add(pw.SizedBox(height: 6));
            widgets.add(
              pw.Text(
                cleanFilters.join('   •   '),
                style: const pw.TextStyle(fontSize: 8.5, color: _muted),
              ),
            );
          }

          // KPIs (in rows of up to 4 cards)
          if (payload.kpis.isNotEmpty) {
            for (var i = 0; i < payload.kpis.length; i += 4) {
              final chunk = payload.kpis.sublist(
                i,
                (i + 4 > payload.kpis.length) ? payload.kpis.length : i + 4,
              );
              widgets.add(pw.SizedBox(height: i == 0 ? 14 : 8));
              widgets.add(
                pw.Row(
                  children: [
                    for (var j = 0; j < chunk.length; j++) ...[
                      if (j > 0) pw.SizedBox(width: 8),
                      _buildKpiBox(
                        chunk[j],
                        defaultColor: payload.accentColor,
                        boldFont: boldData,
                      ),
                    ],
                  ],
                ),
              );
            }
          }

          // Metadata 2-Column Profile Card (optional)
          if (payload.infoItems.isNotEmpty) {
            widgets.add(pw.SizedBox(height: 14));
            if ((payload.infoSectionTitle ?? '').trim().isNotEmpty) {
              widgets.add(
                pw.Text(
                  clean(payload.infoSectionTitle),
                  style: pw.TextStyle(
                    font: boldData,
                    fontSize: 10.5,
                    color: _text,
                  ),
                ),
              );
              widgets.add(pw.SizedBox(height: 6));
            }
            widgets.add(_buildInfoGrid(payload.infoItems, boldFont: boldData));
          }

          // Tabular Sections
          for (final section in payload.sections) {
            widgets.add(pw.SizedBox(height: 16));
            if ((section.title ?? '').trim().isNotEmpty) {
              widgets.add(
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: const pw.BoxDecoration(
                    color: _bg,
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        clean(section.title),
                        style: pw.TextStyle(
                          font: boldData,
                          fontSize: 10.5,
                          color: _text,
                        ),
                      ),
                      pw.Text(
                        '${section.rows.length} تۆمار',
                        style: const pw.TextStyle(fontSize: 8.5, color: _muted),
                      ),
                    ],
                  ),
                ),
              );
              widgets.add(pw.SizedBox(height: 6));
            }

            if (section.rows.isEmpty) {
              widgets.add(
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(vertical: 22),
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(8),
                    ),
                    border: pw.Border.all(color: _border),
                  ),
                  child: pw.Text(
                    clean(section.emptyMessage),
                    style: const pw.TextStyle(fontSize: 10, color: _muted),
                  ),
                ),
              );
            } else {
              final columnWidths = <int, pw.TableColumnWidth>{
                for (var c = 0; c < section.columns.length; c++)
                  c: pw.FlexColumnWidth(section.columns[c].flex),
              };
              widgets.add(
                pw.Table(
                  border: pw.TableBorder.all(color: _border, width: 0.6),
                  columnWidths: columnWidths,
                  children: [
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(color: _bg),
                      children: [
                        for (final col in section.columns)
                          _cell(
                            clean(col.header),
                            bold: boldData,
                            color: _muted,
                            align: col.align,
                          ),
                      ],
                    ),
                    for (var r = 0; r < section.rows.length; r++)
                      pw.TableRow(
                        decoration: pw.BoxDecoration(
                          color: r.isOdd ? _bg : PdfColors.white,
                        ),
                        children: [
                          for (var c = 0; c < section.columns.length; c++)
                            _buildRowCell(
                              c < section.rows[r].length
                                  ? section.rows[r][c]
                                  : const AdminPdfCell('—'),
                              defaultAlign: section.columns[c].align,
                              boldFont: boldData,
                            ),
                        ],
                      ),
                  ],
                ),
              );
            }
          }

          return widgets;
        },
      ),
    );

    return pdf;
  }

  static pw.Widget _buildKpiBox(
    AdminPdfKpi kpi, {
    required PdfColor defaultColor,
    required pw.Font boldFont,
  }) {
    final c = kpi.color ?? defaultColor;
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(9),
        decoration: pw.BoxDecoration(
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(9)),
          border: pw.Border.all(color: _border),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              clean(kpi.label),
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              clean(kpi.value),
              style: pw.TextStyle(font: boldFont, fontSize: 13, color: c),
            ),
            if (kpi.caption.trim().isNotEmpty) ...[
              pw.SizedBox(height: 1),
              pw.Text(
                clean(kpi.caption),
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildInfoGrid(
    List<AdminPdfInfoItem> items, {
    required pw.Font boldFont,
  }) {
    final rows = <pw.TableRow>[];
    for (var i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: (i ~/ 2).isOdd ? _bg : PdfColors.white,
          ),
          children: [
            _infoPairCell(left, boldFont: boldFont),
            right != null
                ? _infoPairCell(right, boldFont: boldFont)
                : pw.SizedBox(),
          ],
        ),
      );
    }
    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.6),
      columnWidths: const {
        0: pw.FlexColumnWidth(1),
        1: pw.FlexColumnWidth(1),
      },
      children: rows,
    );
  }

  static pw.Widget _infoPairCell(
    AdminPdfInfoItem item, {
    required pw.Font boldFont,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            clean(item.label),
            style: const pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            clean(item.value),
            style: pw.TextStyle(font: boldFont, fontSize: 9, color: _text),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildRowCell(
    AdminPdfCell cell, {
    required pw.TextAlign defaultAlign,
    required pw.Font boldFont,
  }) {
    return _cell(
      clean(cell.text),
      bold: cell.bold ? boldFont : null,
      color: cell.color ?? _text,
      align: cell.align ?? defaultAlign,
    );
  }

  static pw.Widget _cell(
    String text, {
    pw.Font? bold,
    PdfColor color = _text,
    pw.TextAlign align = pw.TextAlign.center,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(font: bold, fontSize: 8.5, color: color),
      ),
    );
  }

  /// Native preview dialog with Print & Save-to-Files support.
  static Future<void> preview(AdminReportPayload payload) async {
    final doc = await generate(payload);
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: _fileName(payload),
      onLayout: (_) async => bytes,
    );
  }

  /// Native system share sheet (Save to Files, WhatsApp, AirDrop, Email, ...).
  static Future<void> share(AdminReportPayload payload) async {
    final doc = await generate(payload);
    final bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: _fileName(payload),
    );
  }
}

extension _ByteConversion on List<int> {
  ByteData letByteData() {
    final list = this is Uint8List
        ? this as Uint8List
        : Uint8List.fromList(this);
    return list.buffer.asByteData(list.offsetInBytes, list.lengthInBytes);
  }

  Uint8List toUint8List() =>
      this is Uint8List ? this as Uint8List : Uint8List.fromList(this);
}
