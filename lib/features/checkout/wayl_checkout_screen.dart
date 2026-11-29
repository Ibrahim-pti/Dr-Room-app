import 'dart:async';

import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/services/wayl_payment_service.dart';

class WaylCheckoutScreen extends StatefulWidget {
  final double amount;
  final String title;
  final String description;
  final String paymentMethod;
  final List<Map<String, dynamic>>? items;
  final String? customerPhone;

  const WaylCheckoutScreen({
    super.key,
    required this.amount,
    required this.title,
    required this.description,
    required this.paymentMethod,
    this.items,
    this.customerPhone,
  });

  static Future<WaylPaymentResult?> startPayment(
    BuildContext context, {
    required double amount,
    required String title,
    required String description,
    required String paymentMethod,
    List<Map<String, dynamic>>? items,
    String? customerPhone,
  }) {
    return Navigator.push<WaylPaymentResult>(
      context,
      MaterialPageRoute(
        builder: (context) => WaylCheckoutScreen(
          amount: amount,
          title: title,
          description: description,
          paymentMethod: paymentMethod,
          items: items,
          customerPhone: customerPhone,
        ),
      ),
    );
  }

  @override
  State<WaylCheckoutScreen> createState() => _WaylCheckoutScreenState();
}

class _WaylCheckoutScreenState extends State<WaylCheckoutScreen> {
  final WaylPaymentService _service = WaylPaymentService.instance;

  late final WebViewController _controller;
  late final NavigationDelegate _navigationDelegate;
  String? _referenceId;
  String? _checkoutUrl;
  bool _isInitializing = true;
  bool _isLoadingPage = true;
  bool _isCheckingStatus = false;
  bool _hasCompleted = false;
  bool _isCancelDialogOpen = false;
  String? _errorMessage;
  Timer? _statusPollingTimer;

  String get _gatewayDisplayName =>
      WaylPaymentService.displayTitleForMethod(widget.paymentMethod);

  @override
  void initState() {
    super.initState();
    _navigationDelegate = NavigationDelegate(
      onPageStarted: (String url) {
        if (mounted) setState(() => _isLoadingPage = true);
        _handleUrlInterception(url);
      },
      onPageFinished: (String url) {
        if (mounted) setState(() => _isLoadingPage = false);
        _handleUrlInterception(url);
      },
      onNavigationRequest: (NavigationRequest request) {
        final url = request.url;
        if (url.startsWith('about:') || url.startsWith('javascript:')) {
          return NavigationDecision.navigate;
        }

        if (!url.startsWith('http://') && !url.startsWith('https://')) {
          _launchExternalUrl(url);
          return NavigationDecision.prevent;
        }

        if (_handleUrlInterception(url)) {
          return NavigationDecision.prevent;
        }

        return NavigationDecision.navigate;
      },
    );

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(_navigationDelegate);

    _createSession();
  }

  @override
  void dispose() {
    _statusPollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _createSession() async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    try {
      final session = await _service.createLink(
        amount: widget.amount,
        title: widget.title,
        description: widget.description,
        paymentMethod: widget.paymentMethod,
        items: widget.items,
        customerPhone: widget.customerPhone,
      );

      _referenceId = session.referenceId;
      _checkoutUrl = session.paymentUrl;

      await _controller.loadRequest(Uri.parse(_checkoutUrl!));

      if (mounted) {
        setState(() => _isInitializing = false);
      }
      _startStatusPolling();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _launchExternalUrl(String url) async {
    try {
      if (url.startsWith('intent://')) {
        final schemeMatch = RegExp(r'scheme=([^;]+)').firstMatch(url);
        final fallbackMatch = RegExp(r'S\.browser_fallback_url=([^;]+)').firstMatch(url);
        if (schemeMatch != null) {
          final scheme = schemeMatch.group(1)!;
          final body = url.substring('intent://'.length).split('#Intent').first;
          final converted = Uri.tryParse('$scheme://$body');
          if (converted != null && await canLaunchUrl(converted)) {
            await launchUrl(converted, mode: LaunchMode.externalApplication);
            return;
          }
        }
        if (fallbackMatch != null) {
          final fallback = Uri.tryParse(Uri.decodeComponent(fallbackMatch.group(1)!));
          if (fallback != null) {
            await launchUrl(fallback, mode: LaunchMode.externalApplication);
            return;
          }
        }
      }

      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Failed to launch external wallet URL: $e');
    }
  }

  bool _handleUrlInterception(String url) {
    if (_hasCompleted) return true;

    final lower = url.toLowerCase();
    if (lower.contains(WaylPaymentService.callbackPath) ||
        lower.contains('status=paid') ||
        lower.contains('status=complete') ||
        lower.contains('status=success')) {
      final extracted = WaylPaymentService.extractReferenceFromUrl(url);
      if (extracted != null && (_referenceId == null || _referenceId!.isEmpty)) {
        _referenceId = extracted;
      }
      _checkStatusImmediately();
      return false;
    }

    return false;
  }

  void _startStatusPolling() {
    _statusPollingTimer?.cancel();
    _statusPollingTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (_hasCompleted || _referenceId == null) {
        timer.cancel();
        return;
      }
      _checkStatusImmediately();
    });
  }

  Future<void> _checkStatusImmediately({bool showFeedback = false}) async {
    if (_hasCompleted || _referenceId == null || _isCancelDialogOpen || _isCheckingStatus) {
      return;
    }

    _isCheckingStatus = true;
    try {
      final res = await _service.checkPaymentStatus(_referenceId!);
      if (res.paid) {
        _hasCompleted = true;
        _statusPollingTimer?.cancel();
        if (mounted) {
          Navigator.pop(
            context,
            WaylPaymentResult.success(
              referenceCode: _referenceId!,
              gatewayName: _gatewayDisplayName,
              paymentMethod: res.paymentMethod,
            ),
          );
        }
      } else if (res.failed) {
        _statusPollingTimer?.cancel();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'پارەدانەکە سەرکەوتوو نەبوو یان هەڵوەشایەوە، تکایە دووبارە هەوڵ بدەرەوە.',
                style: TextStyle(fontFamily: 'Rabar'),
              ),
              backgroundColor: Color(0xFFEF4444),
            ),
          );
        }
      } else if (showFeedback && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'هێشتا پارەدانەکە تەواو نەبووە، تکایە لە پەڕەی Wayl بەردەوام بە.',
              style: TextStyle(fontFamily: 'Rabar'),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Wayl status check error: $e');
    } finally {
      _isCheckingStatus = false;
    }
  }

  Future<bool> _onWillPop() async {
    if (_hasCompleted) return true;

    _isCancelDialogOpen = true;
    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'هەڵوەشاندنەوەی پارەدان',
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: 'Rabar', fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: const Text(
          'ئایا دڵنیایت لەوەی دەتەوێت پرۆسەی پارەدانی ئۆنلاین هەڵبوەشێنیتەوە؟',
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: 'Rabar', fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'نەخێر، بەردەوامبە',
              style: TextStyle(fontFamily: 'Rabar', color: Color(0xFF3B82F6)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text(
              'بەڵێ، هەڵیوەشێنەرەوە',
              style: TextStyle(fontFamily: 'Rabar', color: Colors.white),
            ),
          ),
        ],
      ),
    );
    _isCancelDialogOpen = false;

    if (shouldCancel == true) {
      if (_referenceId != null) {
        _service.cancelPayment(_referenceId!);
      }
      if (mounted) {
        Navigator.pop(context, WaylPaymentResult.cancelled());
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _onWillPop();
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: Icon(
              Icons.close_rounded,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
            onPressed: _onWillPop,
          ),
          title: Column(
            children: [
              Text(
                'پارەدانی پارێزراوی Wayl',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              Text(
                '$_gatewayDisplayName • ${WaylPaymentService.formatAmountIqd(widget.amount)} IQD',
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 11.5,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'نوێکردنەوە',
              icon: Icon(
                Iconsax.refresh,
                size: 20,
                color: isDark ? Colors.white : const Color(0xFF3B82F6),
              ),
              onPressed: () {
                if (_checkoutUrl != null) {
                  _controller.reload();
                } else {
                  _createSession();
                }
              },
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: _isLoadingPage && !_isInitializing && _errorMessage == null
                ? const LinearProgressIndicator(
                    minHeight: 3,
                    color: Color(0xFF3B82F6),
                    backgroundColor: Colors.transparent,
                  )
                : const SizedBox(height: 3),
          ),
        ),
        body: _isInitializing
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF3B82F6)),
                    const SizedBox(height: 16),
                    Text(
                      'ئامادەکردنی پەڕەی پارەدانی Wayl...',
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Iconsax.warning_2,
                            color: Color(0xFFEF4444),
                            size: 56,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'نەتوانرا پەڕەی پارەدان بکرێتەوە',
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage!,
                            style: TextStyle(
                              fontFamily: 'Rabar',
                              fontSize: 13,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: _createSession,
                            icon: const Icon(Iconsax.refresh, size: 18, color: Colors.white),
                            label: const Text(
                              'دووبارە هەوڵبدەرەوە',
                              style: TextStyle(fontFamily: 'Rabar', color: Colors.white),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF3B82F6),
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(child: WebViewWidget(controller: _controller)),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          border: Border(
                            top: BorderSide(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: OutlinedButton.icon(
                              onPressed: () => _checkStatusImmediately(showFeedback: true),
                              icon: const Icon(Iconsax.tick_circle, size: 18),
                              label: const Text(
                                'پارەمدا — پشتڕاستکردنەوەی دۆخ',
                                style: TextStyle(
                                  fontFamily: 'Rabar',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF10B981),
                                side: const BorderSide(color: Color(0xFF10B981)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
