import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/api_client.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import 'admin_app_bar.dart';
import 'admin_ui.dart';
import 'services/admin_report_pdf_service.dart';
import 'widgets/admin_pdf_actions.dart';

class AdminTicketsScreen extends StatefulWidget {
  final int? initialTicketId;
  final String? initialTicketNumber;

  const AdminTicketsScreen({
    super.key,
    this.initialTicketId,
    this.initialTicketNumber,
  });

  @override
  State<AdminTicketsScreen> createState() => _AdminTicketsScreenState();
}

class _AdminTicketsScreenState extends State<AdminTicketsScreen> {
  List<dynamic> _tickets = [];
  bool _isLoading = true;
  String? _error;
  String _selectedStatus = '';
  bool _didAutoOpenInitial = false;

  static const _statusFilters = [
    (value: '', label: 'هەمووی'),
    (value: 'open', label: 'کراوە'),
    (value: 'in_progress', label: 'بەدواداچوون'),
    (value: 'resolved', label: 'چارەسەرکراو'),
    (value: 'closed', label: 'داخراو'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final query = _selectedStatus.isNotEmpty ? '?status=$_selectedStatus' : '';
      final res = await ApiClient.get('/admin/tickets$query');
      if (!mounted) return;

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        final data = body['data'];
        setState(() {
          _tickets = data is Map ? (data['data'] ?? []) : (data ?? []);
          _isLoading = false;
        });
        _tryAutoOpenInitialTicket();
      } else {
        setState(() {
          _error = AdminUi.readError(res);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _isLoading = false; });
    }
  }

  void _tryAutoOpenInitialTicket() {
    if (_didAutoOpenInitial) return;
    final targetId = widget.initialTicketId;
    final targetNum = widget.initialTicketNumber?.trim().toUpperCase();
    if (targetId == null && (targetNum == null || targetNum.isEmpty)) return;

    _didAutoOpenInitial = true;
    dynamic matched;
    for (final t in _tickets) {
      if (t is! Map) continue;
      final tid = int.tryParse('${t['id']}');
      final tnum = '${t['ticket_number'] ?? ''}'.trim().toUpperCase();
      if ((targetId != null && tid == targetId) ||
          (targetNum != null && targetNum.isNotEmpty && tnum == targetNum)) {
        matched = t;
        break;
      }
    }

    final openId = int.tryParse('${matched?['id'] ?? targetId ?? ''}');
    if (openId != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openTicketDetail({'id': openId});
      });
    }
  }

  Color _statusColor(String status) {
    return switch (status) {
      'open' => const Color(0xFFEF4444),
      'in_progress' => const Color(0xFFF59E0B),
      'resolved' => const Color(0xFF10B981),
      'closed' => const Color(0xFF64748B),
      _ => const Color(0xFF64748B),
    };
  }

  String _statusLabel(String status) {
    return switch (status) {
      'open' => 'کراوە',
      'in_progress' => 'لە ژێر کاردایە',
      'resolved' => 'چارەسەرکراوە',
      'closed' => 'داخراوە',
      _ => status,
    };
  }

  Future<void> _openTicketDetail(dynamic ticket) async {
    final ticketId = ticket['id'];
    await showAppModalBottomSheet(
      context: context,
      builder: (context) => _TicketDetailSheet(ticketId: ticketId, onUpdated: _load),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AdminAppBar(
        title: 'سکاڵا و پشتیوانی',
        subtitle: '${_tickets.length} تیکێت',
        icon: Iconsax.message_question,
        iconColor: const Color(0xFFEC4899),
        iconBackgroundColor: const Color(0xFFEC4899).withValues(alpha: 0.1),
        showBackButton: true,
        actions: [
          AdminPdfActions(
            enabled: !_isLoading,
            accentColor: const Color(0xFFEC4899),
            buildPayload: _buildTicketsPdfPayload,
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter pills
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _statusFilters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final f = _statusFilters[i];
                final isSelected = _selectedStatus == f.value;
                return ChoiceChip(
                  label: Text(f.label, style: const TextStyle(fontFamily: 'Rabar', fontSize: 13)),
                  selected: isSelected,
                  selectedColor: const Color(0xFFEC4899),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFF64748B),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (val) {
                    setState(() => _selectedStatus = f.value);
                    _load();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Iconsax.info_circle, size: 48, color: Colors.amber),
                              const SizedBox(height: 12),
                              Text(_error!, style: AdminUi.subtitle, textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text('دووبارە هەوڵبدەرەوە', style: TextStyle(fontFamily: 'Rabar')),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _tickets.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Iconsax.message_tick, size: 54, color: Color(0xFF94A3B8)),
                                const SizedBox(height: 12),
                                Text('هیچ تیکێتێک لەم بەشەدا نییە', style: AdminUi.title),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _tickets.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final t = _tickets[index];
                                final status = t['status'] ?? 'open';
                                final user = t['user'] ?? {};

                                return InkWell(
                                  onTap: () => _openTicketDetail(t),
                                  borderRadius: BorderRadius.circular(18),
                                  child: Container(
                                    decoration: AdminUi.cardDecoration,
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              t['ticket_number'] ?? '#TKT',
                                              style: const TextStyle(
                                                fontFamily: 'Rabar',
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFFEC4899),
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: _statusColor(status).withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                _statusLabel(status),
                                                style: TextStyle(
                                                  fontFamily: 'Rabar',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: _statusColor(status),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          t['subject'] ?? 'بێ ناونیشان',
                                          style: AdminUi.title,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          t['description'] ?? '',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: AdminUi.subtitle,
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            const Icon(Iconsax.user, size: 14, color: Color(0xFF94A3B8)),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                user['name'] ?? 'نەخۆش',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AdminUi.subtitle.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            const Icon(Iconsax.clock, size: 14, color: Color(0xFF94A3B8)),
                                            const SizedBox(width: 4),
                                            Builder(
                                              builder: (_) {
                                                final dt = DateTime.tryParse('${t['created_at'] ?? ''}');
                                                return Text(
                                                  dt != null ? DateFormat('yyyy/MM/dd HH:mm').format(dt) : '',
                                                  style: AdminUi.subtitle.copyWith(fontSize: 11),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ).animate().fadeIn(duration: 200.ms);
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  AdminReportPayload _buildTicketsPdfPayload() {
    final openCnt = _tickets.where((t) => t['status'] == 'open').length;
    final inProgCnt = _tickets.where((t) => t['status'] == 'in_progress').length;
    final resolvedCnt = _tickets.where((t) => t['status'] == 'resolved' || t['status'] == 'closed').length;
    final lang = Localizations.localeOf(context).languageCode;

    return AdminReportPayload(
      reportTitle: 'ڕاپۆرتی سکاڵا و پشتیوانی نەخۆشان',
      reportSubtitle: 'تۆماری تیکێتەکانی پشتیوانی و دۆخی چارەسەر',
      fileNamePrefix: 'SupportTickets',
      accentColor: AdminReportPdfService.pink,
      badgeLabel: 'پشتیوانی',
      localeCode: lang,
      filterNotes: [
        if (_selectedStatus.isNotEmpty) 'دۆخی هەڵبژێردراو: ${_statusLabel(_selectedStatus)}',
      ],
      kpis: [
        AdminPdfKpi(label: 'کۆی تیکێت', value: '${_tickets.length}', color: AdminReportPdfService.pink),
        AdminPdfKpi(label: 'کراوە', value: '$openCnt', color: AdminReportPdfService.red),
        AdminPdfKpi(label: 'لە کاردایە', value: '$inProgCnt', color: AdminReportPdfService.amber),
        AdminPdfKpi(label: 'چارەسەرکراو / داخراو', value: '$resolvedCnt', color: AdminReportPdfService.emerald),
      ],
      sections: [
        AdminPdfSection(
          title: 'لیستی سکاڵا و تیکێتەکان',
          emptyMessage: 'هیچ تیکێتێک نەدۆزرایەوە',
          columns: const [
            AdminPdfColumn(header: 'ژمارە', flex: 1.0),
            AdminPdfColumn(header: 'بابەت', flex: 2.2),
            AdminPdfColumn(header: 'نەخۆش / بەکارهێنەر', flex: 1.6),
            AdminPdfColumn(header: 'کات (١٢ سەعاتی)', flex: 1.4),
            AdminPdfColumn(header: 'دۆخ', flex: 1.1),
          ],
          rows: _tickets.map((t) {
            final st = (t['status'] ?? 'open').toString();
            final u = t['user'] is Map ? t['user'] as Map : const {};
            final stColor = st == 'open'
                ? AdminReportPdfService.red
                : (st == 'in_progress'
                    ? AdminReportPdfService.amber
                    : (st == 'resolved'
                        ? AdminReportPdfService.emerald
                        : AdminReportPdfService.slate));
            return [
              AdminPdfCell(AdminReportPdfService.clean(t['ticket_number'] ?? '#${t['id'] ?? ''}'), bold: true),
              AdminPdfCell(AdminReportPdfService.clean(t['subject'])),
              AdminPdfCell(AdminReportPdfService.clean(u['name'] ?? 'نەخۆش')),
              AdminPdfCell(AdminReportPdfService.formatDateTime12(t['created_at'], localeCode: lang)),
              AdminPdfCell(_statusLabel(st), bold: true, color: stColor),
            ];
          }).toList(),
        ),
      ],
    );
  }
}

class _TicketDetailSheet extends StatefulWidget {
  final int ticketId;
  final VoidCallback onUpdated;

  const _TicketDetailSheet({required this.ticketId, required this.onUpdated});

  @override
  State<_TicketDetailSheet> createState() => _TicketDetailSheetState();
}

class _TicketDetailSheetState extends State<_TicketDetailSheet> {
  dynamic _ticket;
  bool _isLoading = true;
  final _replyCtrl = TextEditingController();
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final res = await ApiClient.get('/admin/tickets/${widget.ticketId}');
      if (!mounted) return;
      if (res.statusCode == 200) {
        setState(() {
          _ticket = jsonDecode(res.body)['data'];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AdminUi.toast(context, '$e', isError: true);
      }
    }
  }

  Future<void> _sendReply() async {
    final text = _replyCtrl.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      final res = await ApiClient.post('/admin/tickets/${widget.ticketId}/reply', body: {
        'message': text,
        'status': 'in_progress',
      });
      if (!mounted) return;
      if (res.statusCode == 200) {
        _replyCtrl.clear();
        _fetch();
        widget.onUpdated();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _changeStatus(String status) async {
    try {
      final res = await ApiClient.patch('/admin/tickets/${widget.ticketId}/status', body: {
        'status': status,
      });
      if (!mounted) return;
      if (res.statusCode == 200) {
        _fetch();
        widget.onUpdated();
      } else {
        AdminUi.toast(context, AdminUi.readError(res), isError: true);
      }
    } catch (e) {
      if (mounted) AdminUi.toast(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: AppInsets.sheetMaxHeight(context, ratio: 0.85),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        AppInsets.bottomBarClearance(context, extra: 18),
      ),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _ticket?['subject'] ?? 'تیکێت',
                        style: AdminUi.title.copyWith(fontSize: 16),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      onSelected: _changeStatus,
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'in_progress', child: Text('دانان لە ژێر بەدواداچوون')),
                        PopupMenuItem(value: 'resolved', child: Text('نیشانکردن وەک چارەسەرکراو')),
                        PopupMenuItem(value: 'closed', child: Text('داخستنی تیکێت')),
                      ],
                    ),
                  ],
                ),
                Text(
                  'نەخۆش: ${_ticket?['user']?['name']} (${_ticket?['user']?['phone'] ?? ''})',
                  style: AdminUi.subtitle,
                ),
                const Divider(height: 24),

                // Message thread
                Expanded(
                  child: ListView.separated(
                    itemCount: (_ticket?['messages'] as List?)?.length ?? 0,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final m = _ticket['messages'][i];
                      final isAdmin = m['is_admin_reply'] == true || m['is_admin_reply'] == 1;

                      return Align(
                        alignment: isAdmin ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isAdmin ? const Color(0xFFEC4899) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isAdmin ? 'وەڵامی ئەدمین / ستاف' : (_ticket?['user']?['name'] ?? 'نەخۆش'),
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isAdmin ? Colors.white70 : const Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m['message'] ?? '',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontSize: 13,
                                  color: isAdmin
                                      ? Colors.white
                                      : (isDark ? Colors.white : const Color(0xFF0F172A)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _replyCtrl,
                        decoration: InputDecoration(
                          hintText: 'وەڵامەکەت بنووسە...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _isSending ? null : _sendReply,
                      icon: _isSending
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.send),
                      style: IconButton.styleFrom(backgroundColor: const Color(0xFFEC4899)),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
